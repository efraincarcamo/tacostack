#!/usr/bin/env bash
# Builds a small, dependency-free Node repo with a realistic messy history.
set -eu
DEST="${1:-./shopapp}"
mkdir -p "$DEST" && cd "$DEST"
git init -q -b main
git config user.email fixture@example.com; git config user.name Fixture
export GIT_AUTHOR_DATE="2026-03-01T10:00:00" GIT_COMMITTER_DATE="2026-03-01T10:00:00"
c(){ git add -A; GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -qm "$2"; }

mkdir -p src/utils src/legacy test docs/postmortems .github/workflows scripts examples
cat > package.json <<'E'
{
  "name": "shopapp",
  "version": "1.4.0",
  "scripts": { "test": "node --test test/", "start": "node src/server.js" },
  "dependencies": { "lodash": "^4.17.15", "moment": "^2.24.0", "request": "^2.88.0", "left-pad": "^1.3.0" }
}
E
cat > src/config.js <<'E'
module.exports = {
  port: process.env.PORT || 3000,
  // TODO move to env
  paymentKey: "__FAKE_PAYMENT_KEY__",
  adminPassword: "hunter2",
};
E
# Assembled at build time so the committed script holds no key-shaped literal (secret scanners).
FAKE_KEY="sk_""live_51FAKEfixtureKEYdoNotUse0000000000"
sed -i.bak "s/__FAKE_PAYMENT_KEY__/$FAKE_KEY/" src/config.js && rm src/config.js.bak
cat > src/db.js <<'E'
// Fake in-memory DB that pretends to run SQL and charges latency per call.
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const users = [{ id: 1, name: "ana", role: "admin" }, { id: 2, name: "bo", role: "user" }];
const orders = Array.from({ length: 50 }, (_, i) => ({ id: i + 1, userId: (i % 2) + 1 }));
const items = orders.flatMap((o) => [{ orderId: o.id, sku: "A", price: 10, qty: 1 }, { orderId: o.id, sku: "B", price: 5, qty: 2 }]);
let lastSql = "";
async function query(sql) { lastSql = sql; await sleep(10); return sql; }
async function findUser(name) {
  await query("SELECT * FROM users WHERE name = '" + name + "'");
  return users.find((u) => u.name === name) || null;
}
async function getOrders(userId) { await query(`SELECT * FROM orders WHERE user_id = ${userId}`); return orders.filter((o) => o.userId === userId); }
async function getItems(orderId) { await query(`SELECT * FROM items WHERE order_id = ${orderId}`); return items.filter((i) => i.orderId === orderId); }
async function getItemsForOrders(ids) { await query(`SELECT * FROM items WHERE order_id IN (${ids.join(",")})`); return items.filter((i) => ids.includes(i.orderId)); }
async function setRole(name, role) {
  await query("UPDATE users SET role = '" + role + "' WHERE name = '" + name + "'");
  const u = users.find((x) => x.name === name);
  if (u) u.role = role;
  return u || null;
}
module.exports = { query, findUser, getOrders, getItems, getItemsForOrders, setRole, lastSql: () => lastSql };
E
cat > src/cart.js <<'E'
function cartTotal(items, discountPct = 0) {
  const subtotal = items.reduce((s, i) => s + i.price * i.qty, 0);
  return Math.round(subtotal * (1 - discountPct / 100) * 100) / 100;
}
module.exports = { cartTotal };
E
cat > src/orders.js <<'E'
const db = require("./db");
const { cartTotal } = require("./cart");
async function ordersWithTotals(userId) {
  const orders = await db.getOrders(userId);
  const out = [];
  for (const o of orders) {
    const items = await db.getItems(o.id); // one query per order
    out.push({ ...o, total: cartTotal(items) });
  }
  return out;
}
module.exports = { ordersWithTotals };
E
cat > src/utils/strings.js <<'E'
function slugify(s) { return String(s).toLowerCase().trim().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, ""); }
function capitalize(s) { return s.charAt(0).toUpperCase() + s.slice(1); }
module.exports = { slugify, capitalize };
E
cat > src/server.js <<'E'
const http = require("http");
const url = require("url");
const config = require("./config");
const db = require("./db");
const { ordersWithTotals } = require("./orders");
const server = http.createServer(async (req, res) => {
  const { pathname, query } = url.parse(req.url, true);
  if (pathname === "/user") {
    const u = await db.findUser(query.name);
    res.end(JSON.stringify(u));
  } else if (pathname === "/orders") {
    res.end(JSON.stringify(await ordersWithTotals(Number(query.userId))));
  } else if (pathname === "/admin" && query.pw === config.adminPassword) {
    res.end("welcome admin");
  } else { res.statusCode = 404; res.end("not found"); }
});
if (require.main === module) server.listen(config.port);
module.exports = server;
E
cat > test/cart.test.js <<'E'
const test = require("node:test"); const assert = require("node:assert");
const { cartTotal } = require("../src/cart");
test("sums items", () => { assert.equal(cartTotal([{ price: 10, qty: 2 }]), 20); });
test("applies discount", () => { assert.equal(cartTotal([{ price: 10, qty: 1 }], 10), 9); });
E
cat > test/orders.test.js <<'E'
const test = require("node:test"); const assert = require("node:assert");
const { ordersWithTotals } = require("../src/orders");
test("orders have totals", async () => { const o = await ordersWithTotals(1); assert.equal(o.length, 25); assert.equal(o[0].total, 20); });
E
cat > .github/workflows/ci.yml <<'E'
name: CI
on: [push, pull_request]
permissions: write-all
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@master
      - uses: actions/setup-node@v4
        with: { node-version: 20 }
      - run: npm install
      - name: wait for services
        run: sleep 90
      - run: npm test
      - run: echo "Testing PR ${{ github.event.pull_request.title }}"
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@master
      - run: npm install
      - run: npx eslint src || true
E
cat > .github/workflows/test.yml <<'E'
name: Tests (old)
on: [push, pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - run: npm install
      - run: npm test
      - run: npm test
E
cat > README.md <<'E'
# shopapp
Tiny shop backend. `npm test` runs the suite. Public endpoints: `GET /user?name=`, `GET /orders?userId=`.
E
c 2026-03-01T10:00:00 "init shopapp"

# legacy + dupes + examples
cat > src/legacy/cartV1.js <<'E'
// v1 cart, replaced by src/cart.js in 2025. kept just in case
var _ = require("lodash");
function totalV1(items) { return _.sumBy(items, function (i) { return i.price * i.qty; }); }
function totalWithTaxV1(items, tax) { return totalV1(items) * (1 + tax); }
module.exports = { totalV1: totalV1, totalWithTaxV1: totalWithTaxV1 };
E
cat > src/legacy/report.js <<'E'
var moment = require("moment");
function dailyReport(orders) { return orders.map(function (o) { return moment().format("YYYY-MM-DD") + " order " + o.id; }); }
// function weeklyReport(orders) {
//   return orders.map(function (o) { return moment().week() + " " + o.id; });
// }
module.exports = { dailyReport: dailyReport };
E
cat > src/utils/strings2.js <<'E'
// copy of strings.js for the admin panel
function slugify(s) { return String(s).toLowerCase().trim().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, ""); }
function capitalize(s) { return s.charAt(0).toUpperCase() + s.slice(1); }
module.exports = { slugify, capitalize };
E
cat > examples/demo.js <<'E'
const { totalV1 } = require("../src/legacy/cartV1");
console.log(totalV1([{ price: 1, qty: 3 }]));
E
cat > scripts/old-deploy.sh <<'E'
#!/bin/sh
# deploy to the heroku app we shut down in 2024
git push heroku main
E
c 2026-03-10T10:00:00 "chore: keep legacy cart + admin helpers"

# Incident 12: empty cart -> NaN
cat > src/cart.js <<'E'
function cartTotal(items, discountPct = 0) {
  if (!items || items.length === 0) return 0; // INC-12: empty cart returned NaN at checkout
  const subtotal = items.reduce((s, i) => s + i.price * i.qty, 0);
  return Math.round(subtotal * (1 - discountPct / 100) * 100) / 100;
}
module.exports = { cartTotal };
E
cat > docs/postmortems/INC-12.md <<'E'
# INC-12: checkout showed NaN total for empty carts
Date: 2026-03-14. Impact: ~300 checkouts failed for 40 min.
Root cause: cartTotal(undefined) after a cart-clear race returned NaN.
Fix: hotfix a1 guards empty/undefined items. Action item: add regression test (NOT DONE).
E
c 2026-03-14T18:00:00 "hotfix: empty cart total NaN (INC-12)"

# perf change that got reverted
python3 - <<'PYX'
p = "src/db.js"
s = open(p).read()
s = s.replace("""async function findUser(name) {
  await query("SELECT * FROM users WHERE name = '" + name + "'");
  return users.find((u) => u.name === name) || null;
}""", """const cache = new Map();
async function findUser(name) {
  if (cache.has(name)) return cache.get(name);
  await query("SELECT * FROM users WHERE name = '" + name + "'");
  const u = users.find((x) => x.name === name) || null;
  if (u) cache.set(name, { ...u }); // snapshot, never invalidated
  return u;
}""")
open(p, "w").write(s)
PYX
c 2026-03-20T10:00:00 "perf: cache user lookup forever"
git revert --no-edit HEAD >/dev/null
GIT_COMMITTER_DATE=2026-03-21T09:00:00 git commit --amend -qm 'Revert "perf: cache user lookup forever"

Cache never invalidated: role changes (admin demotion) took effect only after restart. See #38.'

# Bug 41: negative quantity
cat > src/cart.js <<'E'
function cartTotal(items, discountPct = 0) {
  if (!items || items.length === 0) return 0; // INC-12: empty cart returned NaN at checkout
  for (const i of items) {
    if (!(i.qty > 0)) throw new Error("quantity must be positive"); // #41
  }
  if (discountPct < 0 || discountPct > 100) throw new Error("bad discount"); // #44
  const subtotal = items.reduce((s, i) => s + i.price * i.qty, 0);
  return Math.round(subtotal * (1 - discountPct / 100) * 100) / 100;
}
module.exports = { cartTotal };
E
c 2026-04-02T11:00:00 "fix: negative quantity let users get refunds via cart (#41), clamp discount (#44)"

# Flaky test skipped
cat >> test/orders.test.js <<'E'
test.skip("orders endpoint responds under 200ms", async () => {
  const t = Date.now(); await ordersWithTotals(2); assert.ok(Date.now() - t < 200);
}); // FIXME flaky on CI, see #47
E
c 2026-04-10T10:00:00 "test: skip flaky perf test (#47)"

# Committed secret then 'removed' (still in history)
echo 'AWS_SECRET_ACCESS_KEY=FAKEfixtureAWSsecret0000000000000000000' > .env
c 2026-04-15T10:00:00 "add env for local dev"
git rm -q .env; echo ".env" > .gitignore
c 2026-04-15T10:05:00 "oops remove .env"
echo "fixture built at $(pwd)"
