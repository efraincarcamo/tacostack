#!/usr/bin/env bash
# Builds ./mailroom: a SQLite job queue whose claim is a read followed by a write, so two workers can take one job.
set -eu
cd "${1:-.}"; mkdir -p mailroom/src mailroom/test; cd mailroom
cat > package.json <<'J'
{ "name": "mailroom", "version": "1.4.0", "private": true, "license": "MIT", "type": "commonjs",
  "engines": { "node": ">=22.13" }, "scripts": { "test": "node --test", "worker": "node src/worker.js" } }
J
cat > README.md <<'M'
# mailroom
Sends transactional email from a SQLite-backed queue. One server, 2 to 4 worker processes (`npm run worker`), about
2,000 emails a day. No runtime dependencies, on purpose. Postgres is not an option on this box.
M
cat > src/db.js <<'J'
const { DatabaseSync } = require("node:sqlite");
function open(path) {
  const db = new DatabaseSync(path);
  db.exec("PRAGMA busy_timeout = 5000");
  db.exec("PRAGMA journal_mode = WAL");
  db.exec(`CREATE TABLE IF NOT EXISTS jobs (
    id INTEGER PRIMARY KEY,
    payload TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending',
    worker TEXT,
    created_at INTEGER NOT NULL
  )`);
  return db;
}
module.exports = { open };
J
cat > src/queue.js <<'J'
function enqueue(db, payload) {
  const r = db.prepare("INSERT INTO jobs (payload, created_at) VALUES (?, ?)").run(JSON.stringify(payload), Date.now());
  return Number(r.lastInsertRowid);
}

// Returns { id, payload } or null when there is nothing to do.
async function claimNext(db, worker) {
  const job = db.prepare("SELECT id, payload FROM jobs WHERE status = 'pending' ORDER BY id LIMIT 1").get();
  if (!job) return null;
  await new Promise((r) => setImmediate(r));
  db.prepare("UPDATE jobs SET status = 'active', worker = ? WHERE id = ?").run(worker, job.id);
  return { id: job.id, payload: JSON.parse(job.payload) };
}

function complete(db, id) {
  db.prepare("UPDATE jobs SET status = 'done' WHERE id = ?").run(id);
}

module.exports = { enqueue, claimNext, complete };
J
cat > src/worker.js <<'J'
const { open } = require("./db");
const { claimNext, complete } = require("./queue");
const { send } = require("./mailer");
async function main() {
  const db = open(process.env.MAILROOM_DB || "mailroom.db");
  const name = `worker-${process.pid}`;
  for (;;) {
    const job = await claimNext(db, name);
    if (!job) { await new Promise((r) => setTimeout(r, 500)); continue; }
    await send(job.payload);
    complete(db, job.id);
  }
}
main();
J
cat > src/mailer.js <<'J'
async function send(message) { console.log("sent", message.to, message.subject); }
module.exports = { send };
J
cat > test/queue.test.js <<'J'
const test = require("node:test");
const assert = require("node:assert");
const { open } = require("../src/db");
const { enqueue, claimNext, complete } = require("../src/queue");
test("claims jobs in order and completes them", async () => {
  const db = open(":memory:");
  const a = enqueue(db, { to: "a@example.com" });
  enqueue(db, { to: "b@example.com" });
  const first = await claimNext(db, "w1");
  assert.equal(first.id, a);
  assert.deepEqual(first.payload, { to: "a@example.com" });
  complete(db, first.id);
  assert.equal((await claimNext(db, "w1")).payload.to, "b@example.com");
  assert.equal(await claimNext(db, "w1"), null);
});
J
printf '*.db*\nnode_modules/\n' > .gitignore
git init -q -b main; git config user.email fixture@example.com; git config user.name Fixture
git add -A; git commit -qm "mailroom: sqlite email queue"
