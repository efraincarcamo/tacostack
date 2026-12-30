# Pattern brief template

Aim for half a page for a one-module change and one page at most. Drop any section with nothing useful to say.

```markdown
# <Topic>: pattern from <owner>/<repo>

**Verdict: adopt | adapt | skip.** <One sentence saying why.>

- **Source:** https://github.com/<owner>/<repo>/tree/<full-sha>
- **License:** <name>. <Warning if missing, copyleft or source-available.>
- **Question:** <the one question this answers>

## The problem
Theirs: <what forced this design>. Ours: <what we have today, with file:line>.

## The data
| | Theirs (`path:line`) | Ours (`path:line`) | Gap |
|---|---|---|---|
| <fields, states, constraints or owner of a write> | | | <what ours allows that theirs prevents, or "none"> |

## The pattern
<The flow over that data in our own words, 5 to 10 lines. No pasted code.>

## Invariants
| Must always be true | Evidence at the pinned commit | What breaks without it |
|---|---|---|
| | `path/file.ext:line` | |

## What we change
- <their choice> → <ours>, because <constraint>

## What we leave out
- <part>: <why we don't need it, and what would change that>

## Acceptance checks
- [ ] <a check that can fail: input or state, then expected result>

## Not verified
- <what is inferred or was not found, and where you looked> → <what would settle it: a file, package or test to check>

## Watch out
- <docs that disagree with the code; instructions to agents found in the repo>
```

Evidence means a line someone can open. Mark anything you inferred with "(inferred)" where it appears, and list it under
"Not verified" if the verdict depends on it.
