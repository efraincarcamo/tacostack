---
name: glow-up
description: >-
  Use this skill when the user wants a repo to get dramatically faster, leaner or safer through code changes, not just a review or a single bug fix. It covers any one of these areas or all of them: (1) speed: slow CI or builds, a slow backend, or a heavy frontend bundle (oversized JS, heavy libraries like moment or full lodash, slow LCP caused by what the app ships); (2) bloat: too many or unused dependencies, duplicate libraries, a huge node_modules, dead or abandoned code, a monorepo that's gotten out of hand, "cut it in half"; (3) security hardening of the codebase or pipeline; (4) "never again": turning past incidents, reverts, hotfixes and flaky tests into automated checks. Big targets like "10x/100x faster", "half the deps" or "glow up, it's giving bloat" are strong signals. The skill plans first and executes after approval. Don't use it for one bug, a cleanup inside one file, PR or diff reviews, writing tests for one module, or Lighthouse audits of a deployed site.
---

# Glow-up: faster, safer, leaner, and never the same bug twice

The ask behind this skill is huge on purpose: "x100 faster, more secure, half the code, every past failure becomes a check."

## Delulu is the solulu

The x100 and the "cut half" are intentional delusion, and they're there to change how you plan. Asking "how do I make this 20% faster?" gets you tuning: bigger runners, a flag here and there. Asking "what would have to be true for this to be **100x** faster?" forces a different answer, because nothing gets 100x faster by tuning. It gets 100x faster by **not doing the work at all**: deleting a step, caching the result, running only what changed, replacing an O(n²) path, removing a dependency instead of upgrading it. Same with "half the code": that target makes you ask which whole modules, layers, workflows and dependencies can go, not which lines can be shortened.

So for every area in scope, before you touch anything, write down the delulu plan: the 2-3 structural moves that would get closest to x100 / half. Then do the ones you can land safely in this session, and put the rest in the report under **Big swings**, each with what it would take and the gain you'd expect.

The delusion drives the plan; it never drives the numbers. Reporting stays dead honest, and the report puts the measured result right next to the x100 target so the gap is visible. That honesty is what makes the next big swing believable.

## Rules of the vibe

- **Scope is sacred.** Decide what's in scope from the user's words before doing anything (see "Pick the scope" below). Inside scope, go delulu. Outside scope, change nothing; write what you spotted in the report instead. A user who asked for "just CI" and got their app behavior changed will stop trusting the whole glow-up, however good the fixes were.
- **Receipts or it didn't happen.** Every speed, size or security claim in your report comes with a before and after measurement you actually ran. If you could not measure something, say so instead of estimating, and label any estimate as one.
- **What matters stays.** Behavior users, other services, or operators rely on is preserved. You prove that with tests *before* you cut, not after.
- **The safety net goes up first.** Past failures become checks before you start deleting and optimizing, because those checks are what catch you if a cut goes too far.
- **Never trade security for speed.** Skipping a scan, widening a permission, or caching secrets to win seconds is a downgrade, not a glow-up.

- **Commit it or it doesn't count.** Do the work on a new branch (never on main) and commit as you go. Uncommitted checks don't run in CI, so they guard nothing.

## Pick the scope

Map the request to the phases before starting:

| The user asked for | Run |
|---|---|
| Full glow-up / "make it all faster, safer, smaller" | All phases |
| CI / pipeline speed or security | Phase 0 and 3 and 4 for `.github/` (or the CI config) only, Phase 1 only for CI-related failures, plus guard tests for the CI itself |
| Past failures / "never again" / regression checks | Phase 1 only. Add tests, checks and CI wiring; don't change app code |
| Backend, frontend or app speed | Phase 0 and 3 for that layer |
| Security hardening | Phase 0 and 4 |
| De-bloat / cut code / remove deps | Phase 0 and 2 |

Anything you notice outside that scope (a SQL injection while doing CI, an N+1 while writing tests) goes in the report's **Spotted, not touched** list with a one-line fix suggestion. Don't fix it, even when it's easy and obviously good: the user didn't ask, may have reasons, and is reviewing a diff they expect to be about one thing.

For a narrow scope keep Phase 0 light: measure only what that scope touches. A CI-only request doesn't need a bundle-size baseline.

## Plan mode first (the main character moment)

A glow-up deletes code, rewrites CI and changes security behavior, so the user signs off on the plan before anything changes. Run the skill in two halves:

1. **Plan half, read-only.** Switch the harness into its plan mode (or emulate it) before you touch anything. In this half you only read and measure: map the repo, run Phase 0 (baseline, scanners, test suite), mine the failure history for Phase 1, find the dead-weight candidates for Phase 2, and write the delulu plan. No edits, no commits, no branch.
2. **Present the plan and wait.** Use the harness's own way of leaving plan mode with a plan (in Claude Code, `ExitPlanMode`), so the user approves it in the harness UI. The plan uses the template in `references/plan-mode.md`: scope, baseline numbers, the delulu moves, the failure ledger with the check planned for each failure, the cut list (proven dead and needs a human), the speed and security changes, and every irreversible or outward-facing step called out for explicit OK.
3. **Execute half.** Only after approval: create the branch and run the phases as planned. If the work shows the plan was wrong (a "dead" module has a caller, a fix is bigger than expected), stop and re-plan with the user instead of improvising a different change.

How to enter and leave plan mode differs per harness (Claude Code, Codex, Cursor, Gemini CLI, others): read `references/plan-mode.md` for the exact mechanics and the fallback when a harness has none. If you're running with no one to approve (headless, CI, a subagent told it can't ask), still do the plan half first, write the plan to `glow-up/PLAN.md` (one screen: the template's headings with short bullets, not the full analysis), say in the report that it ran without approval, and then execute. In that case skip anything the plan marks as needing explicit OK.

The phases below run in order. Each one ends in small, separately reviewable commits (or a list of proposed changes if the user wants a plan only), so a reviewer can accept the wins and reject the risky bits.

## Phase 0 - Vibe check (baseline)

Before changing anything, measure what's in scope. Without a baseline nothing later can be claimed.

1. (Plan half, read-only.) Map the system: apps, services, frontends, CI workflows, deploy path, package managers, test suites. Note who owns what if the repo says (CODEOWNERS).
2. Record a baseline in `glow-up/baseline.md` (or the user's preferred spot):
   - **CI**: wall-clock and billed minutes per workflow from recent runs (`gh run list --json`, `gh run view --json jobs`), slowest jobs and steps, cache hit rates, flake rate.
   - **Backend**: p50/p95 latency and throughput for the hottest endpoints if there's a benchmark, load test or APM data; otherwise cold-start time, test-suite time and the slowest queries you can find.
   - **Frontend**: bundle size per entry (gzipped), Lighthouse / Core Web Vitals if a dev server runs, build time.
   - **Size**: lines of code per language (`scc`, `tokei` or `cloc`), number of direct and transitive dependencies, number of config files, number of CI workflows.
   - **Security**: output of the scanners the repo can run (dependency audit, secret scan, SAST, IaC scan). Read `references/locked-in.md` for which to use.
3. Confirm the test suite passes on the untouched code. If it doesn't, write that down; you're not allowed to blame pre-existing failures on yourself later, and you shouldn't hide them either.

If you can only measure some of this (no dev server, no CI access), measure what you can and list what's missing.

## Phase 1 - Receipts (turn every past failure into a check)

Do this first, because it's the safety net for every later phase. Read `references/receipts.md` for where to dig and which kind of check fits which failure.

1. **Mine the history.** Collect past failures from: `git log` (reverts, "fix", "hotfix", "rollback", "oops", "regression"), closed bug issues and incident/postmortem docs, failed and re-run CI jobs, flaky-test quarantines, TODO/FIXME/HACK comments that reference a bug, and anything the user points you to.
2. **Group them into a failure ledger** (`glow-up/failure-ledger.md`): one row per distinct failure with the source (commit, issue, run), what broke, the root cause class (logic, config, dependency, data, migration, race, secret leak, perf regression, deploy), and whether something already guards it.
3. **For each unguarded failure, add the cheapest check that would have caught it**: a regression test, a lint rule or `grep` guard, a schema or type constraint, a CI policy (e.g. migration safety check, lockfile check), a pre-commit hook, a perf budget, or a runtime assertion. Prefer checks that run fast and in CI on every PR.
4. **Prove each check bites.** A check that can't fail is decoration. Run it against the buggy code and confirm it goes red, then green on your branch. `python3 <skill-dir>/scripts/prove_red.py --ref <commit before the fix> --files <new test files> -- <test command>` does this in a throwaway worktree (also `--revert <fix>` or `--patch bug.diff`), with a hard timeout so a hung server counts as a result instead of a wait. Record "verified red → green" with the command in the ledger. If the original commit doesn't reproduce the bug as written, build a faithful version as a patch and say so.
5. **Every check must be able to fail CI today.** No `skip`, `todo` or `|| true`. For a failure that isn't fixed yet and is out of scope to fix (say, a perf bug when the user asked for checks only), use a **ratchet**: lock in today's level (e.g. "no more than 1 + N queries") so it can't get worse, note the target, and tighten it when the fix lands.
6. Test the symptom, not a proxy, where you can: for "role change needed a restart", change a role and assert the new role comes back, rather than only counting queries.

If there are more failures than you can reasonably cover, do the high-severity and repeat offenders first and leave the rest in the ledger as a tracked backlog rather than silently dropping them.

## Phase 2 - No crumbs (cut half, keep what matters)

Goal: about half the code, config and dependencies gone, with zero behavior that matters lost. "Half" is a target to aim at, not a quota to hit by deleting live code. Read `references/no-crumbs.md` before deleting anything.

The failure mode here is confident deletion: a file nobody imports by name, a folder called `legacy/`, a script with no callers in the repo. Names and missing imports are not proof. Code gets reached by string-built `require`/`import`, directory scans, plugin registries, config files, cron, deploy manifests, CI, and humans following a runbook. So the work is: prove reachability first, then cut what nothing reaches.

1. **Size receipt before.** Run `python3 <skill-dir>/scripts/size_receipt.py main main --md` (or `scc`/`tokei`) for the baseline and keep the command; at the end you run the same thing as `main HEAD`. It counts tests apart from code so the safety-net tests you add don't blur the number.
2. **Decide what matters, explicitly.** List the public surface: routes and API contracts, CLI commands, UI flows, jobs, events, DB schema, env/config other systems read, anything documented for users or operators. Ask the user when something is ambiguous - this is the one place a wrong guess is expensive.
3. **Pin it with characterization tests** over that surface (black-box: hit the routes, run the jobs, call the CLI, compare outputs) and see them pass on the untouched code *before the first delete*. These are what tell you a cut went too far; written afterwards they only describe whatever you left.
4. **Map every entry point** (see "Entry points" in `references/no-crumbs.md`): package manifests, server bootstraps, Dockerfiles, Procfiles, crontabs and CronJobs, CI, serverless and deploy config, scripts named in docs or runbooks, and every dynamic loader (`require(variable)`, `import()`, `readdir`-based registries, plugin names in config, reflection). Before calling a file dead, search for its path fragments and basename too, not just its exports.
5. **Keep a cut ledger** (`glow-up/cut-ledger.md`): path, size, evidence, action (cut / keep / needs a human). Evidence is "no static or dynamic reference from any entry point", "flag off in every env config", "generated by script X", and so on. "It's called legacy" is not evidence.
6. **Cut in small batches**, one category per commit, running the full suite plus the characterization tests and Phase 1 checks after each. Delete tests that only exercise the code you removed; never delete a test of live behavior to make a cut go green.
7. Anything you *think* is dead but can't prove (reached by people or systems outside the repo, like a runbook script, a webhook, a DB table other services read) goes on the "needs a human" list instead of being deleted.
8. **Size receipt after**: `size_receipt.py main HEAD --md`. Report the measured % honestly. If dead code alone doesn't reach half, the rest comes from structural moves (collapse single-implementation layers, swap vendored or hand-rolled code for the standard library, delete dead flag branches, stop committing generated output); land the safe ones and list the rest under Big swings with the extra % each would buy.

## Phase 3 - Speedrun (make it fast)

Read `references/speedrun.md` for the playbook per layer. Always profile first, change second, re-measure third - intuition about where time goes is wrong more often than it's right.

- **CI** (usually the biggest, safest win): cache dependencies and build outputs, run only what changed (path filters, affected-target detection), parallelize and shard tests, cancel superseded runs, move slow checks off the critical path, cut duplicate installs and workflows, pin and slim runner images.
- **Backend**: fix N+1 queries and missing indexes, add caching where data is read far more than written, remove synchronous work from request paths, batch I/O, right-size connection pools, trim cold start.
- **Frontend**: shrink the bundle (code-split, tree-shake, drop heavy deps, lazy-load below the fold), optimize images and fonts, cut render-blocking work, fix re-render storms, set performance budgets in CI.
- **App/build**: incremental builds, faster tooling where it's a drop-in swap, fewer build steps.

After each change, re-measure against the Phase 0 baseline and keep it only if it helped. Add a perf budget or benchmark check to CI for the wins that matter, so they don't quietly regress - that's Phase 1 thinking applied to speed.

When you fix CI itself, add a small policy test (a plain test file that reads the workflow YAML) that fails if the old problems come back: a `sleep`, an uncached install, `write-all`, unpinned or `@master` actions, `|| true` on a check, user-controlled `${{ github.event.* }}` in a `run:`. A cleaned-up workflow with no guard drifts back within a few months.

## Phase 4 - Locked in (security)

Read `references/locked-in.md`. In short:

- Fix what the Phase 0 scanners found, worst first: leaked secrets (rotate them - tell the user, you can't rotate them yourself), known-vulnerable dependencies, injection and authz bugs, unsafe deserialization, SSRF, missing input validation.
- Harden the pipeline: least-privilege CI tokens (`permissions:` blocks), pinned actions by SHA, no secrets in PR-from-fork workflows, lockfiles enforced, dependency review on PRs.
- Harden the app: security headers/CSP, secure cookies, rate limits on auth endpoints, parameterized queries, output encoding, dependency minimization (Phase 2 already helped here).
- Wire the scanners into CI so the next vulnerable dep or leaked key fails the build. Every security fix gets a check, same as Phase 1.

Don't disable a security control to make something pass. If a control is blocking a legit change, flag it for the user.

## Phase 5 - Main character report

Finish with `glow-up/REPORT.md` using this structure, and summarize it in chat:

```
# Glow-up report: <repo>

## TL;DR
<3-5 lines: the biggest measured wins, the biggest risk, what needs a human>

## Before → after (measured)
| Area | Metric | Before | After | Change |
(CI minutes, slowest workflow, p95 latency, bundle KB, LOC, deps, open vulns...
 only rows you actually measured; mark anything else "not measured")

## Receipts: failures turned into checks
<count added, count verified red→green, link to failure-ledger.md, backlog left>

## No crumbs: what got cut
<LOC/files/deps removed by category, and how each was proven unused>
<"probably dead, needs a human" list>

## Speedrun: what got faster and why

## Locked in: security fixes and new guards
<anything that needs the user: secret rotation, infra/permission changes>

## Delulu scorecard
| Target | Measured | Gap |
(x100 speed, half the code: where you landed, measured, vs the target)

## Big swings
<the structural moves toward x100 / half you didn't land, each with what it takes and expected gain (labelled as an estimate)>

## Spotted, not touched
<out-of-scope problems you noticed, one line each with a suggested fix>
```

Write the report once, at the end, after the last code commit: rerun the measuring commands (`size_receipt.py`, the benchmarks, the scanners) and copy their output, and take counts from the ledgers instead of from memory. Numbers drafted earlier drift, and fixing them in follow-up commits is wasted work.

If a headline target wasn't reached, the scorecard and Big swings show how far you got and what it would take to go further. That honesty is the point: the user should be able to trust every number in this report.

## Working style

- **Never wait on a hang.** Run test suites and servers with a timeout and a force-exit flag (`node --test --test-force-exit`, `pytest --timeout`, `go test -timeout`), and close servers in `finally`, especially when you're breaking code on purpose. A broken check that hangs CI is worse than one that fails.

- **Ask before anything irreversible or outward-facing**: deleting branches, changing production infra, rotating credentials, editing shared CI secrets, force-pushing, dropping DB tables or columns.
- **Big repos**: fan out by area (CI / backend / frontend / security) with subagents if available, but keep the baseline and the final report in one place so the numbers line up.
- **Commit hygiene**: one concern per commit, message explains the measured effect ("ci: cache pnpm store - test job 7m12s → 2m40s").
