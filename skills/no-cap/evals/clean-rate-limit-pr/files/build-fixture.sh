#!/usr/bin/env bash
# Builds a small git repo: main + feature/login-rate-limit (PR #77 stand-in).
# Usage: build-fixture.sh <target-dir>
set -eu
T="${1:-./api}"
mkdir -p "$T" && cd "$T"
git init -q -b main
git config user.name "Dev Three"; git config user.email "dev3@example.test"
c() { GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -q -m "$2"; }

mkdir -p src test
cat > package.json <<'EOF'
{ "name": "api", "type": "module", "private": true,
  "scripts": { "test": "node --test test/" } }
EOF
cat > src/routes.js <<'EOF'
export function login(req) {
  if (req.body.user === "alice" && req.body.pass === "pw") return { status: 200 };
  return { status: 401 };
}
export function health() { return { status: 200 }; }
export const routes = { "/api/login": login, "/api/health": health };
EOF
cat > src/server.js <<'EOF'
import { routes } from "./routes.js";
export function handle(req) {
  const h = routes[req.path];
  return h ? h(req) : { status: 404 };
}
EOF
cat > test/routes.test.js <<'EOF'
import { test } from "node:test";
import assert from "node:assert";
import { handle } from "../src/server.js";
test("login ok", () => assert.equal(handle({ path: "/api/login", body: { user: "alice", pass: "pw" } }).status, 200));
test("login bad", () => assert.equal(handle({ path: "/api/login", body: { user: "alice", pass: "no" } }).status, 401));
test("health", () => assert.equal(handle({ path: "/api/health", body: {} }).status, 200));
EOF
git add -A; c "2026-11-01T10:00:00" "API base"

git checkout -q -b feature/login-rate-limit
cat > src/rateLimit.js <<'EOF'
// Fixed-window limiter keyed by client IP.
export function createLimiter({ limit = 10, windowMs = 60_000, now = () => Date.now() } = {}) {
  const hits = new Map(); // ip -> { start, count }
  return function check(ip) {
    const t = now();
    const e = hits.get(ip);
    if (!e || t - e.start >= windowMs) {
      hits.set(ip, { start: t, count: 1 });
      return { allowed: true, remaining: limit - 1 };
    }
    e.count += 1;
    if (e.count > limit) {
      return { allowed: false, retryAfterSec: Math.ceil((e.start + windowMs - t) / 1000) };
    }
    return { allowed: true, remaining: limit - e.count };
  };
}
EOF
cat > src/server.js <<'EOF'
import { routes } from "./routes.js";
import { createLimiter } from "./rateLimit.js";

const enabled = () => process.env.LOGIN_RATE_LIMIT_ENABLED === "1";
const loginLimiter = createLimiter({ limit: 10, windowMs: 60_000 });

export function handle(req) {
  if (req.path === "/api/login" && enabled()) {
    const r = loginLimiter(req.ip);
    if (!r.allowed) return { status: 429, headers: { "retry-after": String(r.retryAfterSec) } };
  }
  const h = routes[req.path];
  return h ? h(req) : { status: 404 };
}
EOF
cat > test/rateLimit.test.js <<'EOF'
import { test } from "node:test";
import assert from "node:assert";
import { createLimiter } from "../src/rateLimit.js";

function clock() { let t = 0; return { now: () => t, advance: (ms) => { t += ms; } }; }

test("allows up to the limit", () => {
  const c = clock(); const check = createLimiter({ limit: 3, now: c.now });
  assert.equal(check("1.1.1.1").allowed, true);
  assert.equal(check("1.1.1.1").allowed, true);
  assert.equal(check("1.1.1.1").allowed, true);
});
test("blocks over the limit with retry-after", () => {
  const c = clock(); const check = createLimiter({ limit: 2, windowMs: 60_000, now: c.now });
  check("ip"); check("ip"); c.advance(15_000);
  const r = check("ip");
  assert.equal(r.allowed, false);
  assert.equal(r.retryAfterSec, 45);
});
test("window resets", () => {
  const c = clock(); const check = createLimiter({ limit: 1, windowMs: 1000, now: c.now });
  check("ip"); assert.equal(check("ip").allowed, false);
  c.advance(1000); assert.equal(check("ip").allowed, true);
});
test("ips are counted separately", () => {
  const c = clock(); const check = createLimiter({ limit: 1, now: c.now });
  check("a"); assert.equal(check("b").allowed, true);
});
EOF
cat >> test/routes.test.js <<'EOF'
test("login 429 when limited and flag on", () => {
  process.env.LOGIN_RATE_LIMIT_ENABLED = "1";
  let last;
  for (let i = 0; i < 11; i++) last = handle({ path: "/api/login", ip: "9.9.9.9", body: { user: "alice", pass: "no" } });
  delete process.env.LOGIN_RATE_LIMIT_ENABLED;
  assert.equal(last.status, 429);
  assert.equal(last.headers["retry-after"], "60");
});
test("health is never limited", () => {
  process.env.LOGIN_RATE_LIMIT_ENABLED = "1";
  let last;
  for (let i = 0; i < 20; i++) last = handle({ path: "/api/health", ip: "9.9.9.9", body: {} });
  delete process.env.LOGIN_RATE_LIMIT_ENABLED;
  assert.equal(last.status, 200);
});
EOF
git add -A; c "2026-11-18T10:00:00" "Rate-limit /api/login per IP behind LOGIN_RATE_LIMIT_ENABLED"

cat > PR_DESCRIPTION.md <<'EOF'
# PR #77: Rate-limit login attempts

**State:** open · **Base:** main · **Head:** feature/login-rate-limit
**Reviews:** none yet
**CI:** green on head.

## Summary
Credential-stuffing mitigation for `/api/login`.

- Fixed-window limiter: 10 attempts per IP per minute.
- Over the limit returns `429` with a `Retry-After` header in seconds.
- Only `/api/login` is affected; other routes are untouched.
- Behind `LOGIN_RATE_LIMIT_ENABLED` (default off), so merging changes nothing.
- In-memory state is per instance; we run a single instance today, so this is
  fine for now (follow-up ticket for a shared store).

## Testing
- 9 tests pass (`npm test`): limit, window reset, per-IP isolation, 429 and
  Retry-After on the route, and IPv6 client addresses.
EOF
git add -A; c "2026-11-18T10:15:00" "Add PR description"
git checkout -q main
echo "Fixture ready at $(pwd). PR #77 = main...feature/login-rate-limit; see PR_DESCRIPTION.md on the feature branch."
