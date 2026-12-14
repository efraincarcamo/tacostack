---
name: no-cap
description: Audit a plan, spec, design doc or pull request against its implementation for weak claims, logical leaps and missing steps, and verify every claim against the code, tests, CI and git history instead of trusting the write-up. Use this whenever the user asks to check, audit, sanity-check, poke holes in, stress-test or "analyze" a plan, PR, PR description, rollout or ops doc, asks whether a PR's claims hold up, asks "what's missing / what did we miss" before merging, or says "cap check", "is this cap" or "no cap?" about a plan or PR, even if they don't say "weak claims". Also use it on a plan that hasn't been built yet, including one just drafted, to check its assumptions about the current code before anyone builds it, for stacked or combined PRs, and before approving a large feature PR. Not for line-level bug hunting on a small diff (use a code review for that).
---

# No cap: call out the cap in a plan

"Cap" is slang for a false claim. This skill finds the cap in a plan or PR: claims the code doesn't back up.

The goal is to find where the **story** (PR body, plan, spec, ops doc, commit messages) and the **code** disagree, and where the story asserts more than anything proves. A plan can be well written and still be wrong in ways that only show up when you trace the code paths, so every claim gets checked against primary evidence: source, tests, CI, git history, infra config.

You produce a ranked findings report. You do not change code until the user says so.

## 1. Gather the "plan"

Collect everything that makes claims about the change. For a PR (number, URL or branch):

- PR title, body, existing reviews and inline comments (`gh pr view N --json title,body,state,files,commits,reviews,comments`, `gh api repos/O/R/pulls/N/comments`). Note who already raised what, so you don't present a known finding as new.
- PRs the body says it combines or depends on, with their bodies and review counts.
- Plan and spec docs: check `docs/**/plans`, `docs/**/specs`, ADRs and any docs added in the diff. Operational docs added by the PR are claims too.
- Commit messages, especially late "fix" commits: they often change behavior the docs still describe the old way.

If the plan lives outside the repo (ticket IDs, a tracker, a doc link), search connected tools once or ask the user for it. If you can't get it, say so and move on rather than spending more searches. With no plan at all, name what you treated as the plan (usually the PR body and commit messages); for a large change that absence is itself worth one line.

Look at the code at the PR head without disturbing anyone else's work. The repo may be shared with other sessions, so keep side effects small: fetch with `git fetch --no-tags origin pull/N/head:refs/remotes/origin/no-cap-N` (or the branch name), read with `git show <ref>:<path>`, `git diff` and `git grep <ref>`, or add a detached worktree in your scratch directory. Delete the temporary ref and worktree when done. Never stash or switch branches in a worktree you didn't create.

The scratch directory may be shared too, so give every path you create there (worktrees, probe scripts, exported copies) a name no other session would pick, such as `no-cap-<PR>-<random>/`, and keep your files inside it. If a path already exists, it belongs to someone else: pick a new name rather than reusing or overwriting it. Before you report, delete that whole folder (worktree, exports, probe scripts) and confirm it's gone; if you keep something on purpose, say where in the report.

### A plan with no code yet

Sometimes there is nothing to compare against yet: a plan you were just shown or drafted, a spec in `docs/`, a ticket, an RFC. Then the evidence is the code as it stands on the default branch, and the question is whether the plan's picture of that code is true and whether its steps are complete enough to build from. Skip the PR mechanics (no branch to fetch, nothing merges); read the current code directly.

The claims to check are mostly about the existing system and about completeness:

- **"It already does X"**: "all reads go through `getFoo()`", "the job already cleans this up", "email is unique per active account". Find the code that makes each one true. These assumptions are what the whole plan stands on, and they're the ones nobody re-checks once building starts.
- **"Only these places change"**: `git grep` every function, table, column, field and event the plan touches, and list the callers, readers and writers it doesn't mention. A filter added in one helper does nothing for code that queries the table directly.
- **Existing data and constraints**: rows that predate the change, indexes and unique constraints, foreign keys, cached copies. Does the plan's new behavior survive the data that's already there?
- **Order of steps**: walk the steps as a deploy. Does a step need a column, flag, secret or service that a later step creates? Can old and new code run side by side during the rollout, and can each step be rolled back?
- **Side effects that outlive the change**: sessions, tokens, queued jobs, emails, webhooks and third-party records that keep acting on the old state.

In the report, the verdict is whether to build as written, build after changes, or rethink; "Weak claims" are the plan's statements about current code that the code contradicts, and "Missing steps" are the migrations, callers, cleanups and tests it would need. Where a finding says the plan is wrong about the code, give the `file:line` on the default branch. Offer to revise the plan rather than to change code.

Note whether the PR is open or merged, and whether merging deploys automatically (CI deploy-on-main workflows). Both change what matters: for a merged PR, findings are follow-ups; with auto-deploy, any "before deploy" prerequisite in the body is really a "before merge" prerequisite.

## 2. Extract the claims

Before reading code in depth, list the claims as short testable statements. Typical kinds:

- **Behavior**: "X stays private until Y", "publish requires owner approval", "independent of payment".
- **Safety and isolation**: "tenant A can't read B", "no customer data ships", "dormant until flag Z".
- **Verification**: "N tests pass", "a 1,000-row test", "exercised in a browser", "Terraform validated".
- **Process**: "reviewed", "combines the reviewed drafts", "no infra change".
- **Ops**: rollout, pause and rollback procedures, budgets, limits, recovery steps.

Vague words like "bounded", "reuses", "guarded", "isolated" and "verified" deserve their own claim, with the thing that is supposed to do the bounding.

Then do the reverse: skim the diff file list and note behavior changes the body **doesn't** mention (a job became a request, a field left a public response, a new gate). Undescribed changes are often the largest weak claim, because no reviewer was told to look at them.

## 3. Verify each claim

Work from the core state machine and data flow outward: read the module that owns the state transitions in full before the routes and UI around it. For each claim, find the code that makes it true and try to break it. `references/checklist.md` lists the probes that most often find real problems; skim it now and use it as you go.

The highest-yield moves:

- **Trace the guard, not the name.** For each gate (approval, fee, SSL, flag, role), read the exact condition. Look for bypasses (`|| launched`), conditions that check the wrong field, and combined conditions (`A && B`) where a real state satisfies only one of them.
- **Enumerate real states.** List the actual enum values (statuses, plans, sources) and walk each through the guard. Bugs live in combinations the author didn't think of, like a live site whose billing is `past_due`.
- **Check flags in both directions.** For every kill switch or allowlist, ask what it blocks. A pause switch that also blocks rollback is a trap during an incident.
- **"Dormant" and "no-op" claims.** Search for paths that run regardless of the flag: changed return values, new writes in shared functions, new transactions on hot read paths, changed status mapping.
- **Docs against the latest commit.** Diff the PR's own docs against the behavior after the last commit. Review-fix commits often contradict the doc paragraph written earlier.
- **Tests that bypass what they claim to test.** Look for tests that write state straight to the database to satisfy a gate, test only an in-memory branch of a Firestore/SQL path, use one identity for two roles, or leave the field under test undefined so `undefined === undefined` passes.
- **Coverage by name.** `git grep` each new function in test files, and also its error codes and main callers, since helpers are often tested indirectly. Untested new behavior on risky paths (release, delete, claim, publish) is a finding.
- **Shared helpers, new callers.** When a PR wires an existing helper into new places, check each caller handles every result the same way the helper's comments promise.
- **Duplicated copies.** When a fix lands in one copy of a hook, config or helper that exists per app, `git grep` for the siblings and check each one got it.

Run the cheap checks that change how severe a finding is, before writing it up:

- CI status on the head commit (`gh pr checks N`). For "N tests passed" claims, read the real counts from the CI log (`gh run view <run-id> --job <job-id> --log`).
- Review counts behind any "reviewed" claim.
- Customer data or secrets in branch history (`git show --stat <sha> -- <path>`). A squash merge keeps them out of main's history; a merge or rebase doesn't.
- Whether packaging or deploy really supports a new dependency (native modules, container base image).

Only call something a bug when you can describe the concrete state that triggers it and the wrong result. If you can't reach that bar, list it as a risk or open question instead.

### Then look past the checklist

The checklist is a floor, not the search. It lists what went wrong before; the worst problem in this PR may be something no checklist names. Once the claims are verified, take one deliberate pass with fresh questions, because an audit that only confirms or refutes the author's claims inherits the author's blind spots:

- **Who could abuse this?** Think like a hostile customer, not a reviewer: can one tenant claim, read or overwrite something that belongs to another (a domain, a version id, a slug)? Does anything act before ownership is proven, such as writing DNS or sending email before verification?
- **What actually runs on merge?** Follow the deploy path end to end: every script, entrypoint, secret and workflow step it names must exist and do what the docs say. A deploy step that calls a file not in the repo is a finding, not a footnote.
- **When did things happen?** Line up review times against commit times. An approval that predates a behavior-changing commit doesn't cover that commit, whatever the PR says.
- **What would break first in production?** Missing inputs, retries, restarts, concurrency, multiple instances.

Keep only what passes the same bar as above: a concrete state and a wrong result, or an explicit open question.

## 4. Report

Make the first sentence the verdict, in plain words: ready, ready with caveats, or not ready. Follow it with the few things that make it not ready. The user is often deciding whether to merge right now, so the answer shouldn't wait behind a description of what the code does.

Match the weight of each finding to its evidence and timing. A PR that mostly holds up deserves a calm report that says so. Overstating a sound PR costs the user's trust as surely as missing a real bug.

Then group findings under these headings, most severe first within each, and leave out any heading with nothing under it:

- **Weak claims**: statements in the plan, PR or docs that the evidence contradicts or doesn't support.
- **Logical leaps**: places where the design's reasoning doesn't hold for real states, flags or roles. These are usually the real bugs.
- **Missing steps and tests**: paths, procedures, infra or tests the plan relies on but doesn't provide.
- **Open questions and later risks**: things that can't break anything on merge but will matter later (when a flag is turned on, at scale, with a second instance), or that depend on code or config outside the repo. Say for each when it starts to matter and what would settle it. Logical leaps is only for reasoning that fails in a state the code can reach once merged as configured; a flag-gated risk on a dormant PR goes here instead.

Give the most severe findings (roughly the top 8 to 10) in full: the claim or behavior, the evidence with `file:line` at the PR head, and the concrete consequence. List the rest as one line each. Mark findings that an existing reviewer (human, bot or earlier pass) already raised, and whether the latest commit fixed them. On a large PR, write the full report to a file and give the summary in chat.

End with a short **What checks out** section, because the user needs to know what they can rely on, and a line on what you did not verify (tests not run, UI not exercised, cloud config not inspected).

Keep the report tight: no tutorial prose, no restating the PR. If the user may share the report, offer to publish it as a page or post it to the PR; never post on your own.

## 5. Offer fixes, then verify them

For a plan with no code yet, close by offering to revise the plan with the findings folded in; edit the plan only after the user says yes. For a PR, close the report by asking whether to fix the top findings. Only after the user says yes:

1. Work on a branch in your own worktree: from the PR head for an open PR, from the default branch for a merged one (a follow-up PR). Commit locally and ask before pushing anywhere.
2. Fix with the smallest change that removes the failure state. Update the PR's docs in the same change when behavior and docs disagree.
3. Add a regression test per fix, then **mutation-check** it: temporarily revert the fix, confirm the test fails, restore. A test that passes against the old code proves nothing.
4. Run the repo's typecheck, lint and unit suite. If the user wants end-to-end checks, follow `references/local-verification.md`: it covers running Playwright and emulator-backed checks on isolated ports when other sessions hold the defaults.
5. Before reporting, re-read your own fixes the way you read the PR: new doc lines are claims too, and they can overclaim just like the original.

Report what changed, what was verified, what wasn't, and that the commits are local until pushed.
