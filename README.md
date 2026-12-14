# tacostack

Agent skills I use for real engineering work. Each one is a folder with a `SKILL.md`, so it works with Claude Code, Codex, Copilot and any agent that reads the [Agent Skills](https://agentskills.io) format.

## Install

**Claude Code (plugin, updates itself):**

```bash
claude plugin marketplace add efraincarcamo/tacostack
claude plugin install tacostack@tacostack
```

**Any agent ([skills.sh](https://skills.sh), copies editable files):**

```bash
npx skills add efraincarcamo/tacostack
```

Pick one per agent; installing both gives you every skill twice.

## Skills

| Skill | What it does |
|---|---|
| [no-cap](skills/no-cap/SKILL.md) | Audits a PR, plan, spec or ops doc against the code, tests, CI and git history, including a plan that hasn't been built yet (checks its assumptions about the current code and the order of its steps). Flags weak claims, logical leaps and missing steps, and leads with a plain verdict: ready, ready with caveats, or not ready. Say "cap check" or "is this cap?" about a PR. |

Each skill has an `evals/` folder with test cases (synthetic git repos with planted defects, plus grader assertions) in the layout `claude plugin eval` reads.

## License

MIT
