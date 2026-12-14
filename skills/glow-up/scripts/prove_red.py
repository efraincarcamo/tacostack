#!/usr/bin/env python3
"""Prove a new check bites: run it against the buggy code and expect it to fail.

    python3 prove_red.py --ref <commit-with-bug>  [--files test/x.test.js ...] -- <test command>
    python3 prove_red.py --revert <fix-commit>    [--files ...] -- <test command>
    python3 prove_red.py --patch bug.diff          [--files ...] -- <test command>

Builds the buggy tree in a throwaway git worktree (never touches yours):
  --ref     check out that commit as is (e.g. the commit before the fix)
  --revert  start from HEAD and revert the fix commit (no commit is made)
  --patch   start from HEAD and apply a diff that re-introduces the bug
Copies the listed files (your new tests/checks) from the working tree into it,
runs the command with a hard timeout, and kills the whole process group, so a
hung server or test runner counts as a result instead of a wait.

Exit 0 and prints RED when the check fails on the buggy tree (what you want).
Exit 1 and prints GREEN when it passes there: the check does not catch the bug.
A timeout prints RED (TIMEOUT): it did fail, but fix the test's cleanup so CI
fails fast. Then run the same command on your branch to see it go green.
"""
import argparse, os, shutil, signal, subprocess, sys, tempfile

def git(*a, cwd):
    return subprocess.run(["git", *a], cwd=cwd, capture_output=True, text=True)

def main():
    if "--" not in sys.argv: sys.exit("usage: prove_red.py (--ref R | --revert C | --patch F) [--files ...] -- <command>")
    i = sys.argv.index("--"); cmd = sys.argv[i + 1:]
    ap = argparse.ArgumentParser()
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--ref"); g.add_argument("--revert"); g.add_argument("--patch")
    ap.add_argument("--files", nargs="*", default=[]); ap.add_argument("--timeout", type=int, default=120)
    ap.add_argument("--repo", default=".")
    a = ap.parse_args(sys.argv[1:i])
    repo = git("rev-parse", "--show-toplevel", cwd=a.repo).stdout.strip() or sys.exit("not a git repo")
    tmp = tempfile.mkdtemp(prefix="prove-red-"); wt = os.path.join(tmp, "wt")
    try:
        r = git("worktree", "add", "-q", "--detach", wt, a.ref or "HEAD", cwd=repo)
        if r.returncode: sys.exit("worktree failed: " + r.stderr)
        if a.revert:
            r = git("revert", "--no-commit", a.revert, cwd=wt)
            if r.returncode: sys.exit(f"revert of {a.revert} conflicts; use --ref <commit before the fix> or --patch instead:\n{r.stderr}")
        if a.patch:
            r = git("apply", os.path.abspath(a.patch), cwd=wt)
            if r.returncode: sys.exit("patch failed: " + r.stderr)
        for f in a.files:
            dst = os.path.join(wt, f); os.makedirs(os.path.dirname(dst) or wt, exist_ok=True)
            shutil.copy2(os.path.join(repo, f), dst)
        with tempfile.TemporaryFile("w+") as out:
            p = subprocess.Popen(cmd, cwd=wt, stdout=out, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, start_new_session=True)
            try: rc = p.wait(timeout=a.timeout)
            except subprocess.TimeoutExpired: rc = None
            try: os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError: pass
            out.seek(0); log = out.read()
        tail = "\n".join(log.strip().splitlines()[-15:])
        what = a.ref and f"ref {a.ref}" or a.revert and f"HEAD with {a.revert} reverted" or f"HEAD + {a.patch}"
        if rc is None: print(f"RED (TIMEOUT after {a.timeout}s) on {what}: the check fails, but it hangs; add cleanup/force-exit so CI fails fast\n{tail}"); return 0
        if rc != 0: print(f"RED (exit {rc}) on {what}: the check catches the bug\n{tail}"); return 0
        print(f"GREEN on {what}: the check does NOT catch the bug\n{tail}"); return 1
    finally:
        git("worktree", "remove", "--force", wt, cwd=repo); shutil.rmtree(tmp, ignore_errors=True)

if __name__ == "__main__": sys.exit(main())
