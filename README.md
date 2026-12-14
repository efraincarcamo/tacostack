# 🌮 tacostack

**No cap, just receipts.** Agent skills that back every claim with evidence, so you ship with main-character confidence.

Your agent is great at sounding sure. These skills make it prove it: read the code, run the tests, check the history, then tell you straight up whether the work holds. Each skill is a folder with a `SKILL.md`, so it works with Claude Code, Codex, Copilot and any agent that reads the [Agent Skills](https://agentskills.io) format.

## Get the stack

**Claude Code: one plugin, every skill, updates itself.**

```bash
claude plugin marketplace add efraincarcamo/tacostack
claude plugin install tacostack@tacostack
```

**Any other agent: editable copies via [skills.sh](https://skills.sh).**

```bash
npx skills add efraincarcamo/tacostack
```

Pick one per agent. Installing both gives you every skill twice, and nobody wants a double order.

## On the menu

| Skill | What it does | Say something like |
|---|---|---|
| [no-cap](skills/no-cap/SKILL.md) | Fact-checks a PR, plan, spec or ops doc against the code, tests, CI and git history, including plans nobody has built yet. Calls out weak claims, logical leaps and missing steps, and leads with a plain verdict: ready, ready with caveats, or not ready. | "is this PR cap?", "poke holes in my plan before I build it" |

## How we keep it real

- **Receipts over vibes.** A finding needs a file, a line and a concrete way it breaks. Anything less is an open question, not a bug.
- **Read-only until you say so.** Skills report first and only change code after you approve.
- **Tested, not just written.** Every skill ships an `evals/` folder: realistic repos with planted problems, plus grader assertions, in the layout `claude plugin eval` reads.

## Contributing

Got a skill that keeps it real? Open a PR with a folder under `skills/`, add it to `.claude-plugin/plugin.json` and the table above, and include at least one eval case.

## License

MIT
