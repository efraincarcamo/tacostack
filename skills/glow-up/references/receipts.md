# Receipts: mining past failures and turning them into checks

## Where failures hide

| Source | How to pull it |
|---|---|
| Reverts | `git log --oneline -i --grep='revert'`, then `git show` the reverted commit |
| Hotfixes / fixes | `git log -i -E --grep='hotfix|fix(es|ed)?|regression|rollback|oops|broke|incident|sev[0-9]'` |
| Fix-after-merge pairs | commits touching the same files within 48h of a merge to main |
| Bug issues | `gh issue list --state closed --label bug --limit 200 --json number,title,body,closedAt` |
| Incidents / postmortems | `docs/**/{incidents,postmortems,rca}*`, ADRs, runbooks; ask the user for external tracker links |
| CI failures | `gh run list --status failure --limit 200 --json name,headBranch,conclusion,databaseId`; re-runs of the same SHA signal flakes |
| Quarantined / skipped tests | `grep -rnE '\.skip\(|xit\(|@pytest.mark.skip|@Disabled|t\.Skip\(' ` |
| Code comments | `grep -rnE '(TODO|FIXME|HACK|XXX).*(bug|#[0-9]+|incident|broke)'` |
| Dependabot / security alerts | `gh api repos/{owner}/{repo}/dependabot/alerts` (if permitted) |

Read the fix diff, not just the message: the root cause is in what changed.

## Root cause → cheapest effective check

| Root cause class | Check that would have caught it |
|---|---|
| Logic bug in a function | Regression unit test with the exact failing input |
| Broken integration / contract | Contract or API snapshot test; schema validation on both sides |
| Bad config / env var | Config schema validated at startup and in CI; required-var check |
| Dependency upgrade broke things | Lockfile enforced (`--frozen-lockfile`/`npm ci`), smoke test on upgrade PRs, pin range |
| Unsafe migration | Migration linter (e.g. squawk, strong_migrations), backward-compat test, "no DROP without flag" grep |
| Race / concurrency | Deterministic test with forced interleaving, or a lock/idempotency assertion |
| Data-shape surprise | Property-based / fuzz test, stricter types, DB constraint |
| Secret committed | Secret scanner in pre-commit + CI (gitleaks / trufflehog) |
| Perf regression | Benchmark with threshold, bundle-size budget, query-count assertion |
| Deploy / infra mistake | IaC plan check in CI (tflint, checkov), required review on infra paths |
| Repeated typo-class mistake | Lint rule or a CI `grep` guard that fails with a message pointing to the incident |
| Flaky test | Fix the nondeterminism (time, order, network); don't just retry. Add a flake detector if many |

Prefer: fast > slow, static > runtime, CI on every PR > nightly. Each check's failure message should name the incident so the next person knows why it exists, e.g. `// guard: INC-142 double-charge on retry`.

## Proving a check bites

1. Build the buggy tree without touching your branch: `scripts/prove_red.py` makes a throwaway worktree from `--ref <commit before the fix>`, `--revert <fix commit>` (HEAD minus the fix; falls back with a hint when the revert conflicts) or `--patch bug.diff` (a hand-made faithful version of the bug), copies in your new check files, and runs your test command with a timeout.
2. It must print RED, and the failure must be for the right reason (read the tail it prints, not just the exit code).
3. Run the same command on your branch: it must pass.
4. Record `verified red→green` and the exact prove_red command in the ledger, so a reviewer can rerun it. If you couldn't reproduce, write `unverified` and why.

Prove several checks in one go by looping over a small table of (ref, files, command); there's no need to hand-manage worktrees.

## Ledger format

```
| # | Source | What broke | Root cause | Guard added | Verified |
|---|--------|-----------|------------|-------------|----------|
| 1 | abc123 revert | checkout 500 on empty cart | logic | test_checkout_empty_cart | red→green |
```
