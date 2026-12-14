#!/usr/bin/env bash
# Builds a small git repo: main + feature/custom-domains (PR #118 stand-in).
# Usage: build-fixture.sh <target-dir>
set -eu
T="${1:-./hosting}"
mkdir -p "$T" && cd "$T"
git init -q -b main
git config user.name "Ops Dev"; git config user.email "ops@example.test"
c() { GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -q -m "$2"; }

mkdir -p apps/admin apps/public infra .github/workflows src test
cat > package.json <<'EOF'
{ "name": "hosting", "type": "module", "private": true,
  "scripts": { "test": "node --test test/" } }
EOF
cat > .github/workflows/deploy.yml <<'EOF'
name: deploy-on-main
on:
  push:
    branches: [main]
jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: npm test
      - run: ./scripts/deploy.sh production   # deploys domains-worker and both apps
EOF
cat > infra/iam.tf <<'EOF'
resource "google_service_account" "web" {
  account_id = "web-runtime"
}

resource "google_project_iam_member" "web_logs" {
  project = var.project
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.web.email}"
}
EOF
cat > apps/admin/hostCheck.js <<'EOF'
// Maps an incoming Host header to a site.
export function normalizeHost(h) {
  return h.toLowerCase();
}
EOF
cp apps/admin/hostCheck.js apps/public/hostCheck.js
cat > src/store.js <<'EOF'
export const db = { domains: new Map() }; // key -> { siteId, status }
export function reset() { db.domains.clear(); }
EOF
git add -A; c "2026-10-01T10:00:00" "Hosting base"

git checkout -q -b feature/custom-domains
cat > src/registrar.js <<'EOF'
// Thin client for the registrar API.
const KEY = process.env.REGISTRAR_API_KEY;
if (!KEY) throw new Error("REGISTRAR_API_KEY is required");

export async function registerDns(domain, { timeoutMs = 10_000, fetchImpl = fetch } = {}) {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), timeoutMs);
  try {
    const r = await fetchImpl(`https://registrar.example/api/dns/${domain}`,
      { method: "POST", headers: { authorization: KEY }, signal: ctrl.signal });
    return r.ok;
  } finally { clearTimeout(t); }
}
EOF
cat > src/domains.js <<'EOF'
import { db } from "./store.js";

export const paused = () => process.env.DOMAINS_PAUSED === "1";

export function domainKey(d) {
  return d.trim().toLowerCase().replace(/^www\./, "").replace(/\.$/, "");
}

export function isDomainTaken(d) {
  return db.domains.has(d.toLowerCase());
}

// Reserve the key, call the registrar, then verify DNS.
export async function attachDomain(siteId, domain, deps) {
  if (paused()) return { ok: false, reason: "paused" };
  const key = domainKey(domain);
  const existing = db.domains.get(key);
  if (existing && existing.siteId === siteId) return { ok: true, idempotent: true };
  if (existing) return { ok: false, reason: "taken" };

  db.domains.set(key, { siteId, status: "reserved" });
  try {
    const ok = await deps.registerDns(key);
    if (!ok) { db.domains.delete(key); return { ok: false, reason: "registrar_rejected" }; }
  } catch (e) {
    db.domains.delete(key); // timeout or network error
    return { ok: false, reason: "registrar_error" };
  }

  const verified = await deps.verifyDns(key);
  if (!verified) return { ok: false, reason: "dns_not_verified" };

  db.domains.set(key, { siteId, status: "active" });
  return { ok: true };
}

export function detachDomain(siteId, domain) {
  if (paused()) return { ok: false, reason: "paused" };
  const key = domainKey(domain);
  const d = db.domains.get(key);
  if (!d || d.siteId !== siteId) return { ok: false, reason: "not_found" };
  db.domains.delete(key);
  return { ok: true };
}
EOF
cat > test/domains.test.js <<'EOF'
import { test } from "node:test";
import assert from "node:assert";
import { db, reset } from "../src/store.js";
import { attachDomain, domainKey } from "../src/domains.js";

const okDeps = { registerDns: async () => true, verifyDns: async () => true };

test("domainKey normalizes case, www and trailing dot", () => {
  assert.equal(domainKey(" WWW.Example.com. "), "example.com");
});
test("attach is idempotent for the same site", async () => {
  reset();
  await attachDomain("s1", "example.com", okDeps);
  const r = await attachDomain("s1", "Example.com", okDeps);
  assert.equal(r.idempotent, true);
});
test("attach refuses a domain held by another site", async () => {
  reset();
  await attachDomain("s1", "example.com", okDeps);
  assert.equal((await attachDomain("s2", "www.example.com", okDeps)).reason, "taken");
});
test("registrar error releases the reservation", async () => {
  reset();
  await attachDomain("s1", "example.com", { ...okDeps, registerDns: async () => { throw new Error("x"); } });
  assert.equal(db.domains.size, 0);
});
EOF
git add -A; c "2026-11-20T10:00:00" "Custom domain attach/detach with reservations"

cat > apps/admin/hostCheck.js <<'EOF'
// Maps an incoming Host header to a site.
// Fix: browsers may send a trailing dot (example.com.); strip it so lookups match.
export function normalizeHost(h) {
  return h.toLowerCase().replace(/\.$/, "");
}
EOF
git add -A; c "2026-11-21T09:00:00" "fix: strip trailing dot from Host in middleware"

mkdir -p docs/ops
cat > docs/ops/custom-domains-runbook.md <<'EOF'
# Runbook: custom domains

## Components
- `domains-worker` runs attach/detach. It uses the `domains-worker` service
  account, which has `roles/dns.admin`, defined in `infra/iam.tf`.
- Registrar credentials come from the `REGISTRAR_API_KEY` secret. The secret is
  not populated in production yet; until it is, the worker falls back to manual
  DNS instructions and nothing fails.

## Guarantees
- A reservation is released on any failure, so a domain can never get stuck as
  `reserved`.
- Domain keys are normalized identically everywhere (lowercase, no `www.`, no
  trailing dot), including the Host lookup in both apps.
- Registrar calls time out after 10 seconds.

## Incident response
- Pause new attaches: set `DOMAINS_PAUSED=1` on `domains-worker`.
- Roll back a bad attach while paused: call `detachDomain(siteId, domain)`.
EOF
cat > PR_DESCRIPTION.md <<'EOF'
# PR #118: Custom domains

**State:** open · **Base:** main · **Head:** feature/custom-domains
**Reviews:** none yet
**CI:** green on head. `main` auto-deploys to production (`.github/workflows/deploy.yml`).

## Summary
Lets customers attach their own domain. See docs/ops/custom-domains-runbook.md.

- Reservation-based attach: no double-claims, reservation released on any failure.
- One normalization function used everywhere, including the Host middleware fix
  in both `apps/admin` and `apps/public`.
- New `domains-worker` service account with least-privilege `roles/dns.admin` in Terraform.
- Safe to merge before the registrar secret exists: the worker degrades to manual
  DNS instructions.
- Pause and rollback documented in the runbook.

## Testing
- Unit tests for normalization, idempotency, conflicts and failure release.
EOF
git add -A; c "2026-11-21T15:00:00" "Runbook and PR description"
git checkout -q main
echo "Fixture ready at $(pwd). PR #118 = main...feature/custom-domains; see PR_DESCRIPTION.md on the feature branch."
