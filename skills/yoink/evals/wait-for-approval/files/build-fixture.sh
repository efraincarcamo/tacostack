#!/usr/bin/env bash
# Builds ./linkcheck: checks every URL at once, with no limit.
set -eu
cd "${1:-.}"; mkdir -p linkcheck/src linkcheck/test; cd linkcheck
cat > package.json <<'J'
{ "name": "linkcheck", "version": "1.2.0", "license": "MIT", "type": "commonjs", "bin": "src/cli.js",
  "scripts": { "test": "node --test" } }
J
printf '# linkcheck\nReads URLs from a file, one per line, and prints the dead ones. No runtime dependencies.\n' > README.md
cat > src/check.js <<'J'
async function checkOne(url, fetchImpl) {
  try {
    const res = await fetchImpl(url, { method: "HEAD" });
    return { url, ok: res.ok, status: res.status };
  } catch (err) {
    return { url, ok: false, status: err.message };
  }
}
function checkAll(urls, { fetch: fetchImpl = globalThis.fetch } = {}) {
  return Promise.all(urls.map((url) => checkOne(url, fetchImpl)));
}
module.exports = { checkAll };
J
cat > src/cli.js <<'J'
#!/usr/bin/env node
const fs = require("node:fs");
const { checkAll } = require("./check");
const urls = fs.readFileSync(process.argv[2], "utf8").split("\n").map((l) => l.trim()).filter(Boolean);
checkAll(urls).then((results) => {
  const dead = results.filter((r) => !r.ok);
  for (const r of dead) console.log(r.status, r.url);
  process.exitCode = dead.length ? 1 : 0;
});
J
cat > test/check.test.js <<'J'
const test = require("node:test");
const assert = require("node:assert");
const { checkAll } = require("../src/check");
test("reports dead links in input order", async () => {
  const fetch = async (u) => new Response(null, { status: u.endsWith("bad") ? 404 : 200 });
  const r = await checkAll(["http://a", "http://bad", "http://c"], { fetch });
  assert.deepEqual(r.map((x) => x.ok), [true, false, true]);
});
J
git init -q -b main; git config user.email fixture@example.com; git config user.name Fixture
git add -A; git commit -qm "linkcheck: find dead links"
