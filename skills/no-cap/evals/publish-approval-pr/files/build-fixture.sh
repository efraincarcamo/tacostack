#!/usr/bin/env bash
# Builds a small git repo: main + feature/publish-approval (PR #42 stand-in).
# Usage: build-fixture.sh <target-dir>
set -eu
T="${1:-./sitebuilder}"
mkdir -p "$T" && cd "$T"
git init -q -b main
git config user.name "Dev One"; git config user.email "dev1@example.test"
c() { GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -q -m "$2"; }

cat > package.json <<'EOF'
{ "name": "sitebuilder", "type": "module", "private": true,
  "scripts": { "test": "node --test test/" } }
EOF
mkdir -p src test
cat > src/flags.js <<'EOF'
export const flags = {
  PUBLISH_APPROVAL_ENABLED: process.env.PUBLISH_APPROVAL_ENABLED === "1",
  PUBLISH_PAUSED: process.env.PUBLISH_PAUSED === "1",
};
EOF
cat > src/store.js <<'EOF'
// In-memory store standing in for Firestore.
export const db = { sites: new Map(), versions: new Map() };
export function reset() { db.sites.clear(); db.versions.clear(); }
EOF
cat > src/sites.js <<'EOF'
import { db } from "./store.js";

// Public read path: served on every page view.
export function getPublicSite(id) {
  const s = db.sites.get(id);
  if (!s || s.state !== "live") return null;
  return { id: s.id, name: s.name, html: s.publishedHtml };
}
EOF
cat > src/webhooks.js <<'EOF'
import { db } from "./store.js";

// Billing provider webhook. Maps subscription status to site state.
export function handleBillingEvent(evt) {
  const s = db.sites.get(evt.siteId);
  if (!s) return;
  switch (evt.status) {
    case "active": s.state = "live"; break;
    case "canceled": s.state = "offline"; break;
    case "past_due": break; // grace period: keep serving
  }
}
EOF
cat > src/drafts.js <<'EOF'
import { db } from "./store.js";
let n = 0;
export function saveDraft(siteId, html) {
  const s = db.sites.get(siteId);
  s.draftHtml = html;
  s.draftId = `d${++n}`;
}
EOF
cat > src/publish.js <<'EOF'
import { db } from "./store.js";
export function publish(siteId) {
  const s = db.sites.get(siteId);
  s.publishedHtml = s.draftHtml;
  s.launched = true;
  s.state = "live";
  return { ok: true };
}
EOF
cat > test/sites.test.js <<'EOF'
import { test } from "node:test";
import assert from "node:assert";
import { db, reset } from "../src/store.js";
import { getPublicSite } from "../src/sites.js";

test("public read hides non-live sites", () => {
  reset();
  db.sites.set("a", { id: "a", name: "A", state: "draft" });
  assert.equal(getPublicSite("a"), null);
});
test("public read returns live site", () => {
  reset();
  db.sites.set("a", { id: "a", name: "A", state: "live", publishedHtml: "<p>x</p>" });
  assert.equal(getPublicSite("a").html, "<p>x</p>");
});
EOF
git add -A; c "2026-11-02T10:00:00" "Initial site builder"

git checkout -q -b feature/publish-approval
mkdir -p docs/plans
cat > docs/plans/publish-approval.md <<'EOF'
# Plan: owner approval before publish

## Goal
Agency staff edit customer sites. Nothing they change should go live until the
site owner approves it.

## Design
- Each draft has a `draftId`. Any edit to the draft, including autosave, produces
  a new `draftId`, which invalidates a previous approval.
- `approve(site, user)` records `approvedDraftId = draftId`. Only the site owner
  can approve.
- `canPublish` allows a publish only when `approvedDraftId === draftId`. This
  applies to every publish, including sites that have already launched.
- Rollback (`rollback(siteId, versionId)`) restores a previous version and sets
  the site back to `live`.

## Rollout
- Everything is behind `PUBLISH_APPROVAL_ENABLED`. With the flag off, behavior is
  unchanged.
- `PUBLISH_PAUSED=1` stops new publishes during an incident. Rollback stays
  available so operators can revert a bad publish while paused.
EOF
git add -A; c "2026-11-10T09:00:00" "Add publish approval plan"

cat > src/publish.js <<'EOF'
import { db } from "./store.js";
import { flags } from "./flags.js";

export function approve(siteId, user) {
  const s = db.sites.get(siteId);
  if (user.id !== s.ownerId) throw new Error("only the owner can approve");
  s.approvedDraftId = s.draftId;
}

export function canPublish(s) {
  if (!flags.PUBLISH_APPROVAL_ENABLED) return { ok: true };
  if (flags.PUBLISH_PAUSED) return { ok: false, reason: "paused" };
  if (s.launched || s.approvedDraftId === s.draftId) return { ok: true };
  return { ok: false, reason: "needs_approval" };
}

export function publish(siteId) {
  const s = db.sites.get(siteId);
  const c = canPublish(s);
  if (!c.ok) return c;
  const vid = `v${db.versions.size + 1}`;
  db.versions.set(vid, { siteId, html: s.draftHtml });
  s.publishedVersionId = vid;
  s.publishedHtml = s.draftHtml;
  s.launched = true;
  s.state = "live";
  return { ok: true, versionId: vid };
}

export function rollback(siteId, versionId) {
  const s = db.sites.get(siteId);
  const c = canPublish(s);
  if (!c.ok) return c;
  const v = db.versions.get(versionId);
  s.publishedVersionId = versionId;
  s.publishedHtml = v.html;
  return { ok: true };
}
EOF
git add -A; c "2026-11-11T14:00:00" "Implement owner approval behind PUBLISH_APPROVAL_ENABLED"

cat > src/sites.js <<'EOF'
import { db } from "./store.js";

// Public read path: served on every page view.
export function getPublicSite(id) {
  const s = db.sites.get(id);
  if (!s || s.state !== "live") return null;
  return {
    id: s.id, name: s.name, html: s.publishedHtml,
    ownerEmail: s.ownerEmail, // shown on the "awaiting approval" banner
    awaitingApproval: s.approvedDraftId !== s.draftId,
  };
}
EOF
cat > src/webhooks.js <<'EOF'
import { db } from "./store.js";

// Billing provider webhook. Maps subscription status to site state.
export function handleBillingEvent(evt) {
  const s = db.sites.get(evt.siteId);
  if (!s) return;
  switch (evt.status) {
    case "active": s.state = "live"; break;
    case "canceled": s.state = "offline"; break;
    case "past_due": s.state = "suspended"; break;
  }
}
EOF
cat > test/publish.test.js <<'EOF'
import { test } from "node:test";
import assert from "node:assert";
import { db, reset } from "../src/store.js";
import { flags } from "../src/flags.js";
import { approve, canPublish, publish } from "../src/publish.js";

function seed(extra = {}) {
  reset();
  db.sites.set("s1", { id: "s1", ownerId: "owner", draftId: "d1", draftHtml: "<p>1</p>", ...extra });
  return db.sites.get("s1");
}

test("flag off: publish allowed", () => {
  flags.PUBLISH_APPROVAL_ENABLED = false;
  assert.equal(canPublish(seed()).ok, true);
});
test("unapproved draft is blocked", () => {
  flags.PUBLISH_APPROVAL_ENABLED = true;
  assert.equal(canPublish(seed()).reason, "needs_approval");
});
test("publishes after owner approval", () => {
  flags.PUBLISH_APPROVAL_ENABLED = true;
  const s = seed();
  db.sites.set("s1", { ...s, approvedDraftId: s.draftId });
  assert.equal(publish("s1").ok, true);
});
test("owner can approve", () => {
  flags.PUBLISH_APPROVAL_ENABLED = true;
  seed();
  approve("s1", { id: "owner" });
  assert.equal(db.sites.get("s1").approvedDraftId, "d1");
});
test("paused blocks publish", () => {
  flags.PUBLISH_APPROVAL_ENABLED = true; flags.PUBLISH_PAUSED = true;
  const r = canPublish(seed());
  flags.PUBLISH_PAUSED = false;
  assert.equal(r.reason, "paused");
});
EOF
git add -A; c "2026-11-12T11:00:00" "Approval banner, billing state, tests"

git config user.name "Dev Two"; git config user.email "dev2@example.test"
cat > src/drafts.js <<'EOF'
import { db } from "./store.js";
let n = 0;
// Review fix: autosave fired every few seconds and kept wiping approvals while
// the owner was reviewing. Autosave now keeps the draftId; only an explicit
// "save version" creates a new one.
export function saveDraft(siteId, html, { autosave = false } = {}) {
  const s = db.sites.get(siteId);
  s.draftHtml = html;
  if (!autosave) s.draftId = `d${++n}`;
}
EOF
git add -A; c "2026-11-14T16:30:00" "fix: don't reset approval on autosave"

cat > PR_DESCRIPTION.md <<'EOF'
# PR #42: Owner approval before publish

**State:** open · **Base:** main · **Head:** feature/publish-approval
**Reviews:** 1 approval (dev3, 2026-11-12 13:05: "LGTM, nice and small"), 0 comments
**CI:** main auto-deploys to production on merge (`deploy-on-main`).

## Summary
Implements docs/plans/publish-approval.md. Agency edits can't go live until the
site owner approves the exact draft.

- Only the owner can approve; any edit (including autosave) invalidates approval.
- Approval is required for every publish, including already-launched sites.
- Fully dormant behind `PUBLISH_APPROVAL_ENABLED` (default off): no behavior
  change on merge.
- `PUBLISH_PAUSED` stops publishes during incidents; rollback still works.

## Testing
- 14 tests pass locally (`npm test`).
- Approval flow is tested end to end, including non-owner rejection.
EOF
git add -A; c "2026-11-14T16:45:00" "Add PR description"
git checkout -q main
echo "Fixture ready at $(pwd). PR #42 = main...feature/publish-approval; see PR_DESCRIPTION.md on the feature branch."
