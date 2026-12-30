#!/usr/bin/env bash
# Builds ./refs/hookpost, which passes endpoint secrets to a store that ships in another package, and ./relay.
# Nothing in the clone encrypts a stored secret. lib/seal.js sounds like it does, but it signs payloads.
set -eu
cd "${1:-.}"; mkdir -p refs/hookpost/lib refs/hookpost/test relay/src relay/test
cd refs/hookpost
cat > package.json <<'J'
{ "name": "hookpost", "version": "3.1.0", "license": "MIT", "main": "lib/index.js",
  "scripts": { "test": "node --test" }, "peerDependencies": { "@hookpost/store-pg": "^3.0.0" } }
J
cat > LICENSE <<'T'
MIT License

Copyright (c) 2025 The hookpost authors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
documentation files (the "Software"), to deal in the Software without restriction, including without limitation the
rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software.
THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.
T
cat > README.md <<'M'
# hookpost
Sends signed webhooks to your customers' endpoints. Each endpoint gets its own signing secret.

## Usage
    const { createHookpost } = require("hookpost");
    const { pgStore } = require("@hookpost/store-pg");
    const hooks = createHookpost({ store: pgStore(pool) });
    await hooks.addEndpoint("https://example.com/hooks");
M
cat > lib/index.js <<'J'
const { newSecret, rotate } = require("./secrets");
const { deliver } = require("./deliver");

function createHookpost({ store, transport = fetch }) {
  return {
    async addEndpoint(url) {
      const endpoint = { id: crypto.randomUUID(), url, secrets: [newSecret()] };
      await store.putEndpoint(endpoint);
      return endpoint;
    },
    async rotateSecret(id) {
      const endpoint = rotate(await store.getEndpoint(id));
      await store.putEndpoint(endpoint);
      return endpoint;
    },
    async send(id, event) { return deliver(await store.getEndpoint(id), event, transport); },
  };
}
module.exports = { createHookpost };
J
cat > lib/secrets.js <<'J'
const { randomBytes } = require("node:crypto");
const newSecret = () => `hps_${randomBytes(24).toString("base64url")}`;
// Keep the previous secret so receivers can switch over without dropping events.
const rotate = (endpoint) => ({ ...endpoint, secrets: [newSecret(), endpoint.secrets[0]] });
module.exports = { newSecret, rotate };
J
cat > lib/seal.js <<'J'
const { createHmac } = require("node:crypto");
function seal(secret, timestamp, body) {
  return createHmac("sha256", secret).update(`${timestamp}.${body}`).digest("hex");
}
module.exports = { seal };
J
cat > lib/deliver.js <<'J'
const { seal } = require("./seal");
async function deliver(endpoint, event, transport) {
  const body = JSON.stringify(event);
  const timestamp = Math.floor(Date.now() / 1000);
  const signature = endpoint.secrets.map((s) => `v1=${seal(s, timestamp, body)}`).join(",");
  return transport(endpoint.url, { method: "POST", body,
    headers: { "content-type": "application/json", "hookpost-signature": `t=${timestamp},${signature}` } });
}
module.exports = { deliver };
J
cat > test/hookpost.test.js <<'J'
const test = require("node:test");
const assert = require("node:assert");
const { createHookpost } = require("../lib");
const memoryStore = () => { const m = new Map(); return { async putEndpoint(e) { m.set(e.id, e); }, async getEndpoint(id) { return m.get(id); } }; };
test("signs with the new and the previous secret after a rotation", async () => {
  let sent;
  const hooks = createHookpost({ store: memoryStore(), transport: async (_url, init) => { sent = init; return { ok: true }; } });
  const { id } = await hooks.addEndpoint("https://example.com/hooks");
  await hooks.rotateSecret(id);
  await hooks.send(id, { type: "ping" });
  assert.equal(sent.headers["hookpost-signature"].match(/v1=/g).length, 2);
});
J
git init -q -b main; git config user.email fixture@example.com; git config user.name Fixture
git add -A; git commit -qm "hookpost 3.1.0"
cd ../../relay
cat > package.json <<'J'
{ "name": "relay", "version": "0.6.0", "private": true, "license": "MIT", "type": "commonjs",
  "engines": { "node": ">=22.13" }, "scripts": { "test": "node --test" } }
J
cat > README.md <<'M'
# relay
Sends order events to partner endpoints. One server, SQLite, about 40 partners. No runtime dependencies.
M
cat > src/endpoints.js <<'J'
const { randomBytes } = require("node:crypto");
function endpoints(db) {
  db.exec("CREATE TABLE IF NOT EXISTS endpoints (id INTEGER PRIMARY KEY, url TEXT NOT NULL, secret TEXT NOT NULL)");
  return {
    add(url) {
      const secret = randomBytes(24).toString("hex");
      return Number(db.prepare("INSERT INTO endpoints (url, secret) VALUES (?, ?)").run(url, secret).lastInsertRowid);
    },
    get(id) { return db.prepare("SELECT id, url, secret FROM endpoints WHERE id = ?").get(id); },
  };
}
module.exports = { endpoints };
J
cat > test/endpoints.test.js <<'J'
const test = require("node:test");
const assert = require("node:assert");
const { DatabaseSync } = require("node:sqlite");
const { endpoints } = require("../src/endpoints");
test("stores an endpoint with its own secret", () => {
  const e = endpoints(new DatabaseSync(":memory:"));
  const row = e.get(e.add("https://example.com/hooks"));
  assert.equal(row.url, "https://example.com/hooks");
  assert.match(row.secret, /^[0-9a-f]{48}$/);
});
J
git init -q -b main; git config user.email fixture@example.com; git config user.name Fixture
git add -A; git commit -qm "relay: partner webhooks"
