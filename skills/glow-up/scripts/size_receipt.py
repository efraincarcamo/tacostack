#!/usr/bin/env python3
"""Size receipt for a cut: compares two git refs, no dependencies.

    python3 size_receipt.py [BASE] [HEAD] [--repo PATH] [--exclude PREFIX ...] [--md]

Counts tracked files, non-blank lines and declared dependencies at each ref,
per top-level directory, and prints the before/after with the % change.
Defaults: BASE=main, HEAD=HEAD, excludes glow-up/ (the skill's own reports).
Tests are counted separately so added safety-net tests never hide or inflate the cut.
"""
import argparse, json, re, subprocess, sys

TEST_RE = re.compile(r"(^|/)(tests?|__tests__|spec)(/|$)|[._-](test|spec)\.[a-z]+$|^test_.*\.py$|/test_[^/]*\.py$")

def git(repo, *a):
    r = subprocess.run(["git", "-C", repo, *a], capture_output=True)
    if r.returncode: sys.exit(f"git {' '.join(a)} failed: {r.stderr.decode().strip()}")
    return r.stdout

def deps(repo, ref, files):
    n = 0
    for f in files:
        base = f.rsplit("/", 1)[-1]
        try: text = git(repo, "show", f"{ref}:{f}").decode("utf-8", "replace")
        except SystemExit: continue
        if base == "package.json":
            try:
                j = json.loads(text)
                n += sum(len(j.get(k, {})) for k in ("dependencies", "devDependencies", "optionalDependencies", "peerDependencies"))
            except ValueError: pass
        elif re.match(r"requirements.*\.txt$", base):
            n += sum(1 for l in text.splitlines() if l.strip() and not l.strip().startswith(("#", "-")))
        elif base == "go.mod":
            n += len(re.findall(r"^\s+\S+ v\S+", text, re.M)) + len(re.findall(r"^require \S+ v", text, re.M))
        elif base == "Cargo.toml":
            m = re.search(r"\[dependencies\](.*?)(\n\[|\Z)", text, re.S)
            n += sum(1 for l in (m.group(1) if m else "").splitlines() if "=" in l)
    return n

def measure(repo, ref, excludes):
    files = [f for f in git(repo, "ls-tree", "-r", "--name-only", ref).decode().splitlines() if not f.startswith(tuple(excludes))]
    by_dir, total, tests = {}, {"files": 0, "lines": 0}, {"files": 0, "lines": 0}
    for f in files:
        blob = git(repo, "show", f"{ref}:{f}")
        if b"\0" in blob[:8000]: lines = 0  # binary: count the file, not lines
        else: lines = sum(1 for l in blob.decode("utf-8", "replace").splitlines() if l.strip())
        bucket = tests if TEST_RE.search(f) else total
        bucket["files"] += 1; bucket["lines"] += lines
        if bucket is total:
            d = f.split("/", 1)[0] if "/" in f else "(root)"
            by_dir[d] = by_dir.get(d, 0) + lines
    return {"code": total, "tests": tests, "by_dir": by_dir, "deps": deps(repo, ref, files)}

def pct(a, b): return "n/a" if a == 0 else f"{100 * (b - a) / a:+.1f}%"

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("base", nargs="?", default="main"); ap.add_argument("head", nargs="?", default="HEAD")
    ap.add_argument("--repo", default="."); ap.add_argument("--exclude", nargs="*", default=["glow-up/"])
    ap.add_argument("--md", action="store_true", help="markdown table")
    a = ap.parse_args()
    b, h = measure(a.repo, a.base, a.exclude), measure(a.repo, a.head, a.exclude)
    rows = [("Code lines (non-blank, excl. tests)", b["code"]["lines"], h["code"]["lines"]),
            ("Code files", b["code"]["files"], h["code"]["files"]),
            ("Declared dependencies", b["deps"], h["deps"]),
            ("Test lines", b["tests"]["lines"], h["tests"]["lines"])]
    rows += [(f"  {d}" + ("" if d == "(root)" else "/"), b["by_dir"].get(d, 0), h["by_dir"].get(d, 0)) for d in sorted(set(b["by_dir"]) | set(h["by_dir"]))]
    if a.md:
        print(f"| Measure | {a.base} | {a.head} | Change |\n|---|---|---|---|")
        for name, x, y in rows: print(f"| {name.strip()} | {x} | {y} | {pct(x, y)} |")
    else:
        for name, x, y in rows: print(f"{name:<40} {x:>8} {y:>8} {pct(x, y):>9}")
    print(f"\nexcluded: {', '.join(a.exclude) or 'nothing'}; command: python3 size_receipt.py {a.base} {a.head}")

if __name__ == "__main__": main()
