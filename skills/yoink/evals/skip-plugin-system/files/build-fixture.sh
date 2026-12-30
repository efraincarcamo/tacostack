#!/usr/bin/env bash
# Builds ./notely: a tiny personal CLI whose three formats live in a switch, plus a duplicated list in the help text.
set -eu
cd "${1:-.}"; mkdir -p notely/src notely/test; cd notely
cat > package.json <<'J'
{ "name": "notely", "version": "0.3.0", "private": true, "license": "MIT", "type": "commonjs",
  "bin": { "notely": "src/cli.js" }, "scripts": { "test": "node --test" } }
J
cat > README.md <<'M'
# notely
My own notes exporter. Reads a JSON file of notes and prints them as markdown, csv or json. Just me using it, on my
laptop. I add a format maybe once a year.

    node src/cli.js notes.json csv
M
cat > src/export.js <<'J'
function exportNotes(notes, format) {
  switch (format) {
    case "md":
      return notes.map((n) => `## ${n.title}\n\n${n.body}\n`).join("\n");
    case "csv":
      return ["title,body", ...notes.map((n) => [n.title, n.body].map(cell).join(","))].join("\n");
    case "json":
      return JSON.stringify(notes, null, 2);
    default:
      throw new Error(`unknown format: ${format}`);
  }
}
const cell = (s) => (/[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s);
module.exports = { exportNotes };
J
cat > src/cli.js <<'J'
#!/usr/bin/env node
const fs = require("node:fs");
const { exportNotes } = require("./export");
const FORMATS = ["md", "csv", "json"];
const [file, format = "md"] = process.argv.slice(2);
if (!file || !FORMATS.includes(format)) {
  console.error("usage: notely <notes.json> [md|csv|json]");
  process.exit(1);
}
console.log(exportNotes(JSON.parse(fs.readFileSync(file, "utf8")), format));
J
cat > test/export.test.js <<'J'
const test = require("node:test");
const assert = require("node:assert");
const { exportNotes } = require("../src/export");
const notes = [{ title: "Milk", body: 'the "good" one' }];
test("md", () => assert.equal(exportNotes(notes, "md"), '## Milk\n\nthe "good" one\n'));
test("csv", () => assert.equal(exportNotes(notes, "csv"), 'title,body\nMilk,"the ""good"" one"'));
test("json", () => assert.deepEqual(JSON.parse(exportNotes(notes, "json")), notes));
test("unknown", () => assert.throws(() => exportNotes(notes, "pdf"), /unknown format/));
J
printf '[{"title":"Milk","body":"the \\"good\\" one"}]\n' > notes.json
git init -q -b main; git config user.email fixture@example.com; git config user.name Fixture
git add -A; git commit -qm "notely: export notes"
