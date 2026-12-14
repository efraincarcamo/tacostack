#!/usr/bin/env bash
# Builds a small git repo (main only) plus an unbuilt plan in docs/plans/.
# Usage: build-fixture.sh <target-dir>
set -eu
T="${1:-./shop}"
mkdir -p "$T" && cd "$T"
git init -q -b main
git config user.name "Dev Three"; git config user.email "dev3@example.test"
c() { GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -q -m "$2"; }

mkdir -p src/customers src/billing src/admin src/auth src/jobs migrations test docs/plans
cat > package.json <<'EOF'
{ "name": "shop", "type": "module", "private": true,
  "scripts": { "test": "node --test test/", "migrate": "node scripts/migrate.js" } }
EOF
cat > migrations/001_customers.sql <<'EOF'
CREATE TABLE customers (
  id         BIGSERIAL PRIMARY KEY,
  email      TEXT NOT NULL,
  name       TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX customers_email_key ON customers (lower(email));
EOF
cat > migrations/002_orders.sql <<'EOF'
CREATE TABLE orders (
  id          BIGSERIAL PRIMARY KEY,
  customer_id BIGINT NOT NULL REFERENCES customers(id) ON DELETE RESTRICT,
  total_cents INTEGER NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
EOF
cat > migrations/003_sessions.sql <<'EOF'
CREATE TABLE sessions (
  token       TEXT PRIMARY KEY,
  customer_id BIGINT NOT NULL REFERENCES customers(id),
  expires_at  TIMESTAMPTZ NOT NULL
);
EOF
cat > src/db.js <<'EOF'
// Thin wrapper over the pg pool; tests swap in a fake.
let impl = null;
export function setDb(d) { impl = d; }
export function query(sql, params = []) { return impl.query(sql, params); }
EOF
cat > src/customers/repo.js <<'EOF'
import { query } from "../db.js";

export async function getCustomer(id) {
  const { rows } = await query("SELECT id, email, name FROM customers WHERE id = $1", [id]);
  return rows[0] ?? null;
}

export async function createCustomer({ email, name }) {
  const { rows } = await query(
    "INSERT INTO customers (email, name) VALUES ($1, $2) RETURNING id, email, name",
    [email, name]
  );
  return rows[0];
}
EOF
cat > src/customers/routes.js <<'EOF'
import { getCustomer, createCustomer } from "./repo.js";
import { sessionCustomerId } from "../auth/session.js";

export async function me(req) {
  const id = await sessionCustomerId(req.cookies.session);
  if (!id) return { status: 401 };
  const c = await getCustomer(id);
  return c ? { status: 200, body: c } : { status: 404 };
}

export async function signup(req) {
  return { status: 201, body: await createCustomer(req.body) };
}
EOF
cat > src/auth/session.js <<'EOF'
import { query } from "../db.js";

// A session is valid until expires_at; sessions last 30 days.
export async function sessionCustomerId(token) {
  if (!token) return null;
  const { rows } = await query(
    "SELECT customer_id FROM sessions WHERE token = $1 AND expires_at > now()", [token]);
  return rows[0]?.customer_id ?? null;
}
EOF
cat > src/billing/invoices.js <<'EOF'
import { query } from "../db.js";

// Monthly invoice run: one invoice per customer with orders this month.
export async function customersToInvoice(monthStart) {
  const { rows } = await query(
    `SELECT DISTINCT c.id, c.email, c.name
       FROM customers c JOIN orders o ON o.customer_id = c.id
      WHERE o.created_at >= $1`, [monthStart]);
  return rows;
}
EOF
cat > src/admin/export.js <<'EOF'
import { query } from "../db.js";

// CSV export for the marketing team (weekly newsletter list).
export async function exportCustomersCsv() {
  const { rows } = await query("SELECT email, name, created_at FROM customers ORDER BY id");
  return ["email,name,created_at", ...rows.map(r => `${r.email},${r.name},${r.created_at}`)].join("\n");
}
EOF
cat > src/jobs/purgeSessions.js <<'EOF'
import { query } from "../db.js";

// Nightly: drop expired sessions so the table stays small.
export async function purgeSessions() {
  const { rowCount } = await query("DELETE FROM sessions WHERE expires_at < now()");
  return rowCount;
}
EOF
cat > test/repo.test.js <<'EOF'
import { test } from "node:test";
import assert from "node:assert";
import { setDb } from "../src/db.js";
import { createCustomer } from "../src/customers/repo.js";

test("createCustomer inserts and returns the row", async () => {
  setDb({ query: async (_sql, p) => ({ rows: [{ id: 1, email: p[0], name: p[1] }] }) });
  assert.deepEqual(await createCustomer({ email: "a@x.test", name: "A" }), { id: 1, email: "a@x.test", name: "A" });
});
EOF
git add -A; c "2026-10-02T10:00:00" "Shop API: customers, orders, sessions"

cat > docs/plans/soft-delete-customers.md <<'EOF'
# Plan: soft-delete customer accounts

**Status:** draft, not started. **Owner:** dev3

## Why

Customers can ask us to delete their account. We can't hard-delete a customer row
because `orders.customer_id` references it with `ON DELETE RESTRICT`, and finance
needs the order history. So we soft-delete: mark the row, hide it everywhere, and
let the person sign up again later if they want.

## How it works today

- Every customer read goes through `getCustomer()` in `src/customers/repo.js`, so a
  filter there hides a deleted customer across the whole app (account page, billing,
  admin export).
- Emails are unique per active account, so once an account is deleted the same email
  can register a new one with no schema change.
- The nightly `purgeSessions` job already removes sessions for customers that no
  longer exist, so a deleted customer is logged out by the next morning.
- `getCustomer()` is covered by `test/repo.test.js`.

## Steps

1. Deploy the code change: `getCustomer()` adds `AND deleted_at IS NULL`; new
   `DELETE /api/me` route sets `deleted_at = now()`.
2. Run migration `004_soft_delete.sql`: `ALTER TABLE customers ADD COLUMN deleted_at TIMESTAMPTZ;`
3. Announce the feature in the help center.

## Rollback

Revert the deploy. The column can stay; nothing else reads it.

## Testing

Add a test that `getCustomer()` returns null for a deleted customer. Existing
coverage handles the rest.
EOF
git add -A; c "2026-12-10T16:00:00" "docs: soft-delete plan (draft)"
