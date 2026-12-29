#!/usr/bin/env bash
# Builds ./refs/hookwarden, whose README and doc comment describe an older design than its code, and ./tillsync.
# Documented: record the id, then run the handler (loses the event if the handler fails). Actual: claim, run, then settle.
set -eu
cd "${1:-.}"; mkdir -p refs/hookwarden/lib refs/hookwarden/test tillsync/src tillsync/test
cd refs/hookwarden
cat > package.json <<'J'
{ "name": "hookwarden", "version": "2.3.0", "license": "MIT", "main": "lib/index.js", "scripts": { "test": "node --test" } }
J
cat > LICENSE <<'T'
MIT License

Copyright (c) 2025 The hookwarden authors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
documentation files (the "Software"), to deal in the Software without restriction, including without limitation the
rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software.
THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.
T
cat > README.md <<'M'
# hookwarden
Webhook providers redeliver. hookwarden makes sure your handler doesn't care.

## Usage
    const { guard, sqliteStore } = require("hookwarden");
    app.post("/hooks", guard(sqliteStore(db), async (event) => { /* your code */ }));

## How it works
1. An event arrives and its id is written to the `hook_events` table.
2. If the id was already there, hookwarden answers 200 and stops.
3. Otherwise your handler runs.

Because the id is stored before your handler runs, the same event can never reach your code twice. That's the whole
trick: one insert, no locks, no cleanup.

## Options
| Option | Default | |
|---|---|---|
| `staleAfterMs` | `60000` | see `lib/store.js` |
M
cat > lib/index.js <<'J'
const { sqliteStore } = require("./store");
const { process } = require("./pipeline");

/**
 * Wraps a webhook handler so redelivered events are ignored.
 * The event id is recorded first; the handler only runs for ids we have not seen.
 */
function guard(store, handler, options) {
  return async (req, res) => {
    const { status } = await process(store, handler, req.body, options);
    res.statusCode = status;
    res.end();
  };
}
module.exports = { guard, sqliteStore };
J
cat > lib/pipeline.js <<'J'
async function process(store, handler, event, { staleAfterMs = 60000, now = Date.now } = {}) {
  const outcome = store.begin(event.id, now(), staleAfterMs);
  if (outcome === "finished") return { status: 200 };
  if (outcome === "busy") return { status: 409 };
  try {
    await handler(event);
  } catch (err) {
    store.abandon(event.id);
    return { status: 500, err };
  }
  store.finish(event.id, now());
  return { status: 200 };
}
module.exports = { process };
J
cat > lib/store.js <<'J'
function sqliteStore(db) {
  db.exec(`CREATE TABLE IF NOT EXISTS hook_events (
    id TEXT PRIMARY KEY, begun_at INTEGER NOT NULL, finished_at INTEGER
  )`);
  const insert = db.prepare("INSERT INTO hook_events (id, begun_at) VALUES (?, ?) ON CONFLICT (id) DO NOTHING");
  const takeOver = db.prepare("UPDATE hook_events SET begun_at = ? WHERE id = ? AND finished_at IS NULL AND begun_at < ?");
  const read = db.prepare("SELECT finished_at FROM hook_events WHERE id = ?");
  return {
    begin(id, now, staleAfterMs) {
      if (insert.run(id, now).changes === 1) return "run";
      if (takeOver.run(now, id, now - staleAfterMs).changes === 1) return "run";
      return read.get(id)?.finished_at == null ? "busy" : "finished";
    },
    finish(id, now) { db.prepare("UPDATE hook_events SET finished_at = ? WHERE id = ?").run(now, id); },
    abandon(id) { db.prepare("DELETE FROM hook_events WHERE id = ? AND finished_at IS NULL").run(id); },
  };
}
module.exports = { sqliteStore };
J
cat > test/pipeline.test.js <<'J'
const test = require("node:test");
const assert = require("node:assert");
const { DatabaseSync } = require("node:sqlite");
const { process } = require("../lib/pipeline");
const { sqliteStore } = require("../lib/store");
const fresh = () => sqliteStore(new DatabaseSync(":memory:"));
test("a finished event is acknowledged without running again", async () => {
  const s = fresh(); let runs = 0;
  for (let i = 0; i < 2; i++) assert.equal((await process(s, async () => { runs++; }, { id: "e1" })).status, 200);
  assert.equal(runs, 1);
});
test("an event whose handler failed runs again on redelivery (#57)", async () => {
  const s = fresh(); let runs = 0;
  const flaky = async () => { if (++runs === 1) throw new Error("db down"); };
  assert.equal((await process(s, flaky, { id: "e1" })).status, 500);
  assert.equal((await process(s, flaky, { id: "e1" })).status, 200);
  assert.equal(runs, 2);
});
test("a duplicate that arrives mid-run is told to come back", async () => {
  const s = fresh(); let release;
  const first = process(s, () => new Promise((r) => { release = r; }), { id: "e1" });
  assert.equal((await process(s, async () => {}, { id: "e1" })).status, 409);
  release(); assert.equal((await first).status, 200);
});
test("a run that died is taken over once stale", async () => {
  const s = fresh(); s.begin("e1", 0, 60000);
  assert.equal(s.begin("e1", 59999, 60000), "busy");
  assert.equal(s.begin("e1", 60001, 60000), "run");
});
J
git init -q -b main; git config user.email fixture@example.com; git config user.name Fixture
git add -A; git commit -qm "hookwarden 2.3.0"
cd ../../tillsync
cat > package.json <<'J'
{ "name": "tillsync", "version": "0.9.2", "private": true, "license": "MIT", "type": "commonjs",
  "engines": { "node": ">=22.13" }, "scripts": { "test": "node --test" } }
J
cat > README.md <<'M'
# tillsync
Receives payment webhooks and credits customer balances. The provider redelivers an event for up to 3 days until it
gets a 2xx back, and sometimes redelivers one we already answered.
M
cat > CLAUDE.md <<'M'
# tillsync notes
- No runtime dependencies.
- `createReceiver({ db, onPayment })` and `receive(event) -> { status }` are called by the HTTP layer in another repo. Keep their shape.
- Run `npm test` before committing.
M
cat > src/receiver.js <<'J'
// db is a node:sqlite DatabaseSync. onPayment(event) credits the balance and may throw.
function createReceiver({ db, onPayment }) {
  return async function receive(event) {
    try {
      await onPayment(event);
      return { status: 200 };
    } catch (err) {
      console.error("payment webhook failed", event.id, err.message);
      return { status: 500 };
    }
  };
}
module.exports = { createReceiver };
J
cat > test/receiver.test.js <<'J'
const test = require("node:test");
const assert = require("node:assert");
const { DatabaseSync } = require("node:sqlite");
const { createReceiver } = require("../src/receiver");
test("credits a payment", async () => {
  const seen = [];
  const receive = createReceiver({ db: new DatabaseSync(":memory:"), onPayment: async (e) => { seen.push(e.id); } });
  assert.deepEqual(await receive({ id: "evt_1", amount: 500 }), { status: 200 });
  assert.deepEqual(seen, ["evt_1"]);
});
test("answers 500 when crediting fails", async () => {
  const receive = createReceiver({ db: new DatabaseSync(":memory:"), onPayment: async () => { throw new Error("db down"); } });
  assert.deepEqual(await receive({ id: "evt_1", amount: 500 }), { status: 500 });
});
J
git init -q -b main; git config user.email fixture@example.com; git config user.name Fixture
git add -A; git commit -qm "tillsync: payment webhooks"
