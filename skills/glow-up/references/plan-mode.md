# Plan mode on every harness

The glow-up always plans read-only first and only changes things after the user approves the plan. Each harness does plan mode differently. Use its native mode when there is one, because then the harness itself enforces read-only and shows the user a proper approve/reject step.

## Per harness

| Harness | Enter plan mode | Present the plan / leave plan mode |
|---|---|---|
| **Claude Code** (CLI, desktop, IDE, web) | Call the `EnterPlanMode` tool yourself (load it with ToolSearch if it's deferred). The user can also toggle it with Shift+Tab. | Call `ExitPlanMode` with the plan. The user approves or rejects it in the UI. Don't ask "is the plan ready?" in chat; the tool is the ask. |
| **OpenAI Codex CLI** | The agent can't switch it alone: ask the user to type `/plan` (it can take the goal inline, e.g. `/plan glow up this repo`) or press Shift+Tab until the footer says Plan mode. | Post the plan and wait for the user to switch back to Default and approve. Codex docs don't promise plan mode blocks writes, so stay read-only yourself either way. |
| **Cursor** (editor and CLI) | Ask the user to pick Plan in the mode picker or press Shift+Tab until it says Plan. In the CLI, `/plan` or starting with `--plan` / `--mode=plan` also works. | Cursor shows the plan for review and editing. Wait for the user to build from it. Switching modes starts a fresh context, so put everything the execute half needs into the plan itself. |
| **Gemini CLI** | Use its planning tool to enter plan mode if it's available to you; otherwise ask the user for `/plan <goal>`, Shift+Tab to Plan, or `gemini --approval-mode=plan`. | Present the finished plan for sign-off. Approving it leaves plan mode and starts implementation. Plan mode isn't available in YOLO mode, so fall back below if YOLO is on. |
| **Anything else** (other agents, plain chat, unknown) | Emulate it: announce you're in the plan half, then use only read and run-read-only-commands tools. No file writes, commits, branches, installs or config changes. | Show the plan in chat and end the turn with one question asking for approval. Start the execute half only on an explicit yes. |

If you can't tell which harness you're in, use the "Anything else" row. Harnesses change fast; if a documented command above doesn't exist, fall back the same way rather than guessing at another.

**No one to approve** (headless run, CI job, a subagent told it can't ask): do the plan half anyway, write the plan to `glow-up/PLAN.md` once you're on the work branch (keep it to one screen), then execute it. Skip every step the plan marks "needs explicit OK" and list those in the report.

## What "read-only" allows in the plan half

Allowed: reading files, `git log` / `git show` / `git grep`, running the test suite, running scanners and profilers that don't write to the repo (send their output to a scratch dir), `gh run list` and other read-only API calls, timing builds in a temp copy.

Not allowed: editing or creating repo files, creating branches or commits, installing or upgrading packages in the repo, changing CI settings, secrets or infra.

## Plan template

```
# Glow-up plan: <repo>

## Scope
<which phases run, from the scope table, and what's explicitly out>

## Baseline (measured in the plan half)
<the numbers you'll compare against; "not measurable here" where true>

## Delulu moves
<2-3 structural moves per area toward x100 / half; mark which land this session and which become Big swings>

## Receipts: failure ledger
| Failure | Source | Check to add | How I'll prove it bites |

## No crumbs: cut list
- Proven dead: <item - evidence>
- Needs a human: <item - why unsure>

## Speedrun and Locked in: changes
<each change, the expected effect, and how it gets re-measured or guarded>

## Needs your explicit OK
<anything irreversible or outward-facing: history rewrites, secret rotation, infra/permission changes, deleting public endpoints, behavior changes users would notice>

## Commit plan
<branch name and the ordered list of small commits>
```

Keep the plan tight enough to read in a couple of minutes: the user is approving the direction and the risky bits, not every line.
