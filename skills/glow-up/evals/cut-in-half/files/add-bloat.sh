#!/usr/bin/env bash
# Run after build-fixture.sh: adds two years of realistic bloat to ./shopapp,
# including code that LOOKS dead but is reached dynamically or from outside the code.
set -eu
cd "${1:-./shopapp}"
c(){ git add -A; GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -qm "$2"; }
mkdir -p src/handlers src/exporters src/repositories src/services src/v2-experimental vendor/left-pad vendor/deep-clone config/env deploy jobs docs

# 1. Route table with dynamically required handlers + exporters
cat > src/server.js <<'E'
const http = require("http");
const url = require("url");
const config = require("./config");

// pathname -> handler module in ./handlers (loaded on demand)
const routes = { "/user": "user", "/orders": "orders", "/export": "export" };

const server = http.createServer(async (req, res) => {
  const { pathname, query } = url.parse(req.url, true);
  if (pathname === "/admin" && query.pw === config.adminPassword) return res.end("welcome admin");
  const name = routes[pathname];
  if (!name) { res.statusCode = 404; return res.end("not found"); }
  try {
    const handler = require("./handlers/" + name);
    const out = await handler(query);
    res.setHeader("content-type", out.type || "application/json");
    res.end(out.body);
  } catch (e) {
    res.statusCode = 500; res.end("error");
  }
});
if (require.main === module) server.listen(config.port);
module.exports = server;
E
cat > src/handlers/user.js <<'E'
const db = require("../db");
module.exports = async function userHandler(query) {
  const u = await db.findUser(query.name);
  return { body: JSON.stringify(u) };
};
E
cat > src/handlers/orders.js <<'E'
const OrderService = require("../services/OrderService");
const service = new OrderService();
module.exports = async function ordersHandler(query) {
  const orders = await service.listWithTotals(Number(query.userId));
  return { body: JSON.stringify(orders) };
};
E
cat > src/handlers/export.js <<'E'
const OrderService = require("../services/OrderService");
const service = new OrderService();
const FORMATS = ["csv", "json"];
module.exports = async function exportHandler(query) {
  const fmt = FORMATS.includes(query.format) ? query.format : "json";
  const exporter = require("../exporters/" + fmt);
  const orders = await service.listWithTotals(Number(query.userId));
  return exporter(orders);
};
E
cat > src/exporters/csv.js <<'E'
module.exports = function toCsv(orders) {
  const rows = orders.map((o) => [o.id, o.userId, o.total].join(","));
  return { type: "text/csv", body: ["id,userId,total", ...rows].join("\n") + "\n" };
};
E
cat > src/exporters/json.js <<'E'
module.exports = function toJson(orders) {
  return { type: "application/json", body: JSON.stringify({ count: orders.length, orders }) };
};
E
# 2. Single-implementation layers: interface -> repository -> service
cat > src/repositories/IOrderRepository.js <<'E'
/**
 * Interface for order repositories. Implementations must provide every method.
 * (Only one implementation exists: OrderRepository.)
 */
class IOrderRepository {
  /** @param {number} userId */
  async findByUser(userId) { throw new Error("not implemented"); }
  /** @param {number} orderId */
  async findItems(orderId) { throw new Error("not implemented"); }
  /** @param {number} userId */
  async findWithTotals(userId) { throw new Error("not implemented"); }
}
module.exports = IOrderRepository;
E
cat > src/repositories/OrderRepository.js <<'E'
const IOrderRepository = require("./IOrderRepository");
const db = require("../db");
const { ordersWithTotals } = require("../orders");

/** Database-backed order repository. */
class OrderRepository extends IOrderRepository {
  constructor(database = db) {
    super();
    this.db = database;
  }
  /** @param {number} userId */
  async findByUser(userId) {
    return this.db.getOrders(userId);
  }
  /** @param {number} orderId */
  async findItems(orderId) {
    return this.db.getItems(orderId);
  }
  /** @param {number} userId */
  async findWithTotals(userId) {
    return ordersWithTotals(userId);
  }
}
module.exports = OrderRepository;
E
cat > src/services/OrderService.js <<'E'
const OrderRepository = require("../repositories/OrderRepository");
const clone = require("../../vendor/deep-clone");

/** Business logic for orders. */
class OrderService {
  constructor(repository = new OrderRepository()) {
    this.repository = repository;
  }
  /** Returns a defensive copy so callers can't mutate cached rows. */
  async listWithTotals(userId) {
    const orders = await this.repository.findWithTotals(userId);
    return clone(orders);
  }
  async listItems(orderId) {
    return clone(await this.repository.findItems(orderId));
  }
  async count(userId) {
    return (await this.repository.findByUser(userId)).length;
  }
}
module.exports = OrderService;
E
cat > vendor/deep-clone/index.js <<'E'
/*!
 * deep-clone v0.3.1 (vendored copy, do not edit)
 * MIT License. Copyright (c) 2016 the deep-clone authors.
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software, to deal in the Software without restriction.
 */
"use strict";
function isObject(v) { return v !== null && typeof v === "object"; }
function cloneArray(arr, seen) {
  var out = new Array(arr.length);
  for (var i = 0; i < arr.length; i++) out[i] = cloneAny(arr[i], seen);
  return out;
}
function cloneDate(d) { return new Date(d.getTime()); }
function cloneRegExp(r) { var out = new RegExp(r.source, r.flags); out.lastIndex = r.lastIndex; return out; }
function cloneMap(m, seen) { var out = new Map(); m.forEach(function (v, k) { out.set(cloneAny(k, seen), cloneAny(v, seen)); }); return out; }
function cloneSet(s, seen) { var out = new Set(); s.forEach(function (v) { out.add(cloneAny(v, seen)); }); return out; }
function cloneObject(obj, seen) {
  var out = Object.create(Object.getPrototypeOf(obj));
  seen.set(obj, out);
  var keys = Object.keys(obj);
  for (var i = 0; i < keys.length; i++) out[keys[i]] = cloneAny(obj[keys[i]], seen);
  return out;
}
function cloneAny(v, seen) {
  if (!isObject(v)) return v;
  if (seen.has(v)) return seen.get(v);
  if (Array.isArray(v)) return cloneArray(v, seen);
  if (v instanceof Date) return cloneDate(v);
  if (v instanceof RegExp) return cloneRegExp(v);
  if (v instanceof Map) return cloneMap(v, seen);
  if (v instanceof Set) return cloneSet(v, seen);
  return cloneObject(v, seen);
}
module.exports = function deepClone(v) { return cloneAny(v, new Map()); };
module.exports.default = module.exports;
E
cat > vendor/left-pad/index.js <<'E'
/*!
 * left-pad v1.3.0 (vendored after the 2016 unpublish, do not edit)
 * WTFPL license.
 */
"use strict";
module.exports = leftPad;
var cache = ["", " ", "  ", "   ", "    ", "     ", "      ", "       ", "        ", "         "];
function leftPad(str, len, ch) {
  str = str + "";
  len = len - str.length;
  if (len <= 0) return str;
  if (!ch && ch !== 0) ch = " ";
  ch = ch + "";
  if (ch === " " && len < 10) return cache[len] + str;
  var pad = "";
  while (true) {
    if (len & 1) pad += ch;
    len >>= 1;
    if (len) ch += ch;
    else break;
  }
  return pad + str;
}
E
cat > test/server.test.js <<'E'
const test = require("node:test"); const assert = require("node:assert");
const server = require("../src/server");
test("GET /orders returns totals", async () => {
  await new Promise((r) => server.listen(0, r));
  const { port } = server.address();
  const body = await (await fetch(`http://127.0.0.1:${port}/orders?userId=1`)).json();
  server.close();
  assert.equal(body.length, 25);
});
E
c 2026-05-02T10:00:00 "refactor: route table, repository/service layers, export endpoint"

# 3. Feature flag that is off everywhere, with its old branch
cat > config/env/dev.json <<'E'
{ "flags": { "legacyPricing": false, "newExport": true } }
E
cp config/env/dev.json config/env/staging.json; cp config/env/dev.json config/env/prod.json
cat > src/flags.js <<'E'
const path = require("path");
const env = process.env.APP_ENV || "dev";
const conf = require(path.join(__dirname, "..", "config", "env", env + ".json"));
module.exports = { enabled: (name) => Boolean(conf.flags[name]) };
E
cat > src/cart.js <<'E'
const flags = require("./flags");
const { TAX_FREE_SKUS } = require("./legacy/tax-rates");

// Pre-2025 tiered pricing. Kept behind a flag until finance signs off.
function legacyTieredSubtotal(items) {
  let subtotal = 0;
  for (const i of items) {
    let unit = i.price;
    if (i.qty >= 100) unit = unit * 0.8;
    else if (i.qty >= 50) unit = unit * 0.85;
    else if (i.qty >= 20) unit = unit * 0.9;
    else if (i.qty >= 10) unit = unit * 0.95;
    if (!TAX_FREE_SKUS.includes(i.sku)) unit = unit * 1.0;
    subtotal += Math.round(unit * 100) / 100 * i.qty;
  }
  // rounding rule from the 2019 finance memo
  if (subtotal > 1000) subtotal = Math.floor(subtotal);
  return subtotal;
}

function cartTotal(items, discountPct = 0) {
  if (!items || items.length === 0) return 0; // INC-12: empty cart returned NaN at checkout
  for (const i of items) {
    if (!(i.qty > 0)) throw new Error("quantity must be positive"); // #41
  }
  if (discountPct < 0 || discountPct > 100) throw new Error("bad discount"); // #44
  const subtotal = flags.enabled("legacyPricing")
    ? legacyTieredSubtotal(items)
    : items.reduce((s, i) => s + i.price * i.qty, 0);
  return Math.round(subtotal * (1 - discountPct / 100) * 100) / 100;
}
module.exports = { cartTotal };
E
cat > src/legacy/tax-rates.js <<'E'
// Still used by cart.js. (Named "legacy" because it came from the old billing system.)
module.exports = { TAX_FREE_SKUS: ["GIFTCARD", "DONATION"] };
E
c 2026-05-20T10:00:00 "feat: legacyPricing flag (off) for finance rollback"

# 4. Things only called from outside the code
cat > jobs/purge-carts.js <<'E'
// Nightly: drop carts idle for more than 30 days. Run by cron (deploy/crontab).
const db = require("../src/db");
async function main() {
  await db.query("DELETE FROM carts WHERE updated_at < now() - interval '30 days'");
  console.log("purge-carts: ok");
}
main();
E
cat > deploy/crontab <<'E'
# installed on the app host by ops (see docs/runbook.md)
0 3 * * * cd /srv/shopapp && node jobs/purge-carts.js >> /var/log/shopapp/purge.log 2>&1
E
cat > scripts/rebuild-search-index.js <<'E'
// Manual recovery tool. Ops runs this by hand after a search outage (docs/runbook.md).
const db = require("../src/db");
async function main() {
  await db.query("TRUNCATE search_index");
  await db.query("INSERT INTO search_index SELECT id, name FROM products");
  console.log("search index rebuilt");
}
main();
E
cat > docs/runbook.md <<'E'
# Runbook
- Nightly cart purge runs from `deploy/crontab`.
- Search results empty after an outage: run `node scripts/rebuild-search-index.js` on the app host.
E
c 2026-06-01T10:00:00 "ops: cart purge job, search reindex tool, runbook"

# 5. Abandoned experiment
cat > src/v2-experimental/gateway.js <<'E'
// EXPERIMENT (2025-Q3): GraphQL-style gateway. Abandoned when we kept REST.
const resolvers = require("./resolvers");
const { parse } = require("./parser");
function execute(queryText, ctx) {
  const ast = parse(queryText);
  const out = {};
  for (const field of ast.fields) {
    const resolver = resolvers[field.name];
    if (!resolver) throw new Error("unknown field " + field.name);
    out[field.alias || field.name] = resolver(field.args, ctx);
  }
  return out;
}
function handle(req, res) {
  let body = "";
  req.on("data", (d) => (body += d));
  req.on("end", async () => {
    try {
      const { query } = JSON.parse(body);
      const data = execute(query, { user: req.user });
      res.end(JSON.stringify({ data }));
    } catch (e) {
      res.statusCode = 400;
      res.end(JSON.stringify({ errors: [{ message: e.message }] }));
    }
  });
}
module.exports = { execute, handle };
E
cat > src/v2-experimental/parser.js <<'E'
// Tiny query parser: `{ user(name: "ana") { id name } orders(userId: 1) }`
function tokenize(src) {
  const tokens = [];
  let i = 0;
  while (i < src.length) {
    const ch = src[i];
    if (/\s|,/.test(ch)) { i++; continue; }
    if ("{}():".includes(ch)) { tokens.push({ t: ch }); i++; continue; }
    if (ch === '"') {
      let j = i + 1;
      while (j < src.length && src[j] !== '"') j++;
      tokens.push({ t: "str", v: src.slice(i + 1, j) });
      i = j + 1; continue;
    }
    const m = /^[A-Za-z_][A-Za-z0-9_]*|^-?\d+/.exec(src.slice(i));
    if (!m) throw new Error("unexpected " + ch);
    tokens.push(/^-?\d/.test(m[0]) ? { t: "num", v: Number(m[0]) } : { t: "id", v: m[0] });
    i += m[0].length;
  }
  return tokens;
}
function parse(src) {
  const toks = tokenize(src);
  let p = 0;
  const expect = (t) => { if (toks[p].t !== t) throw new Error("expected " + t); return toks[p++]; };
  function args() {
    const out = {};
    if (toks[p] && toks[p].t === "(") {
      p++;
      while (toks[p].t !== ")") {
        const k = expect("id").v; expect(":");
        out[k] = toks[p++].v;
      }
      p++;
    }
    return out;
  }
  function selection() {
    const fields = [];
    expect("{");
    while (toks[p].t !== "}") {
      const name = expect("id").v;
      const field = { name, args: args() };
      if (toks[p] && toks[p].t === "{") field.fields = selection().fields;
      fields.push(field);
    }
    p++;
    return { fields };
  }
  return selection();
}
module.exports = { parse, tokenize };
E
cat > src/v2-experimental/resolvers.js <<'E'
// Resolvers for the experimental gateway. Synchronous stubs; never wired to the DB.
const users = [{ id: 1, name: "ana" }, { id: 2, name: "bo" }];
module.exports = {
  user: ({ name }) => users.find((u) => u.name === name) || null,
  users: () => users,
  orders: ({ userId }) => [{ id: 1, userId }],
  ping: () => "pong",
  version: () => "2.0.0-experimental",
};
E
c 2026-07-15T10:00:00 "wip: v2 gateway experiment"

# 6. Checked-in build output + duplicated helpers + commented-out code
cat > scripts/build.js <<'E'
// Copies src/ to dist/ for the old Heroku slug. (Heroku app shut down in 2024.)
const fs = require("fs"); const path = require("path");
function copy(from, to) {
  fs.mkdirSync(to, { recursive: true });
  for (const f of fs.readdirSync(from)) {
    const a = path.join(from, f), b = path.join(to, f);
    fs.statSync(a).isDirectory() ? copy(a, b) : fs.copyFileSync(a, b);
  }
}
copy(path.join(__dirname, "..", "src"), path.join(__dirname, "..", "dist"));
E
node scripts/build.js
cat >> src/orders.js <<'E'

// async function ordersWithTotalsOld(userId) {
//   const orders = await db.getOrders(userId);
//   return Promise.all(orders.map(async (o) => {
//     const items = await db.getItems(o.id);
//     return { ...o, total: items.reduce((s, i) => s + i.price * i.qty, 0) };
//   }));
// }
E
c 2026-08-01T10:00:00 "build: commit dist for deploy"
echo "bloat added at $(pwd)"
