# 🌮 tacostack

**No cap, just receipts.** Agent skills that back every claim with evidence, so you ship with main-character confidence.

These are the skills I use to keep coding agents honest. They're small, they work with any model, and every one ships with evals so you can see that it does what it says. Take what you need and make them your own.

## Installation

<details>
<summary><strong>Claude Code</strong></summary>

```bash
claude plugin marketplace add efraincarcamo/tacostack
claude plugin install tacostack@tacostack
```

Claude Code leaves auto-update off for third-party marketplaces. To turn it on, run `/plugin`, open **Marketplaces**, select `tacostack` and choose **Enable auto-update**. To update once by hand, run `claude plugin update tacostack@tacostack`.

</details>

<details>
<summary><strong>Any other agent, or editable files</strong> (manual updates)</summary>

```bash
npx skills@latest add efraincarcamo/tacostack
```

To update, run `npx skills@latest update`.

</details>

Pick one per agent. Installing both gives you every skill twice.

## Why These Skills Exist

### #1: The Agent Says It's Done. It Isn't.

> "The first principle is that you must not fool yourself — and you are the easiest person to fool."
>
> Richard Feynman, _Cargo Cult Science_

**The Problem**: Agents write confident summaries. The PR says "14 tests pass" and there are 7. The plan says "fully dormant behind a flag" and one change ships the owner's email on every public page. The write-up reads great, so nobody checks it against the code.

Plans have the same problem before a line is written. "All reads go through `getCustomer()`" sounds right until you grep and find two queries that don't.

**The Fix**: [`no-cap`](./skills/no-cap/SKILL.md). Point it at a PR, a plan, a spec or a rollout doc. It lists every claim, checks each one against the code, tests, CI and git history, and opens with a verdict: ready, ready with caveats, or not ready. Every finding comes with a file, a line and the state that breaks it. It doesn't touch your code unless you ask.

Say "is this PR cap?" or "poke holes in my plan before I build it".

## Evals

Each skill has an `evals/` folder: small git repos with problems planted in them, plus the assertions a good run should pass. They use the layout `claude plugin eval` reads, so you can rerun them after you change a skill.

## License

MIT
