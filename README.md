# 🌮 tacostack

**No cap, just receipts.** Agent skills that back every claim with evidence, so you ship with main-character confidence.

These are the skills I use to keep coding agents honest. They're small, they work with any model, and every one ships with evals so you can see that it does what it says. Take what you need and make them your own.

## Installation

<details>
<summary><strong>Claude Code</strong></summary>

```bash
claude plugin marketplace add efraincarcamo/tacostack
claude plugin install tacostack@efraincarcamo
```

Claude Code leaves auto-update off for third-party marketplaces. To turn it on, run `/plugin`, open **Marketplaces**, select `efraincarcamo` and choose **Enable auto-update**. To update once by hand, run `claude plugin update tacostack@efraincarcamo`.

</details>

<details>
<summary><strong>Any other agent, or editable files</strong> (manual updates)</summary>

```bash
npx skills@latest add efraincarcamo/tacostack
```

To update, run `npx skills@latest update`.

</details>

Pick one per agent. Installing both gives you every skill twice.

If you added this marketplace before 0.2.0, it was named `tacostack`. Switch to the new name:

```bash
claude plugin uninstall tacostack@tacostack
claude plugin marketplace remove tacostack
claude plugin marketplace add efraincarcamo/tacostack
claude plugin install tacostack@efraincarcamo
```

## Why These Skills Exist

### #1: The Agent Says It's Done. It Isn't.

> "The first principle is that you must not fool yourself — and you are the easiest person to fool."
>
> Richard Feynman, _Cargo Cult Science_

**The Problem**: Agents write confident summaries. The PR says "14 tests pass" and there are 7. The plan says "fully dormant behind a flag" and one change ships the owner's email on every public page. The write-up reads great, so nobody checks it against the code.

Plans have the same problem before a line is written. "All reads go through `getCustomer()`" sounds right until you grep and find two queries that don't.

**The Fix**: [`no-cap`](./skills/no-cap/SKILL.md). Point it at a PR, a plan, a spec or a rollout doc. It lists every claim, checks each one against the code, tests, CI and git history, and opens with a verdict: ready, ready with caveats, or not ready. Every finding comes with a file, a line and the state that breaks it. It doesn't touch your code unless you ask.

Say "is this PR cap?" or "poke holes in my plan before I build it".

### #2: "Make It 100x Faster" Turns Into Vibes

> "If you can't measure it, you can't improve it."
>
> Attributed to Peter Drucker

**The Problem**: Ask an agent to make a repo faster, smaller and safer and you get a big diff with no before and after. It deletes a file nobody imports by name, and that file turns out to be loaded with a string-built `require`. It says CI is "much faster" without timing it. The bug from last quarter comes back because nobody turned it into a test.

**The Fix**: [`glow-up`](./skills/glow-up/SKILL.md). It plans in your harness's plan mode first (Claude Code, Codex, Cursor, Gemini CLI), and only changes code after you approve. Then it works in this order:

- **Receipts:** turn every past failure (reverts, hotfixes, postmortems, skipped flaky tests) into a check, and prove each one fails on the old bug.
- **No crumbs:** cut dead code and dependencies, aiming for half. It pins behavior with tests before the first delete and keeps a ledger of why each cut is safe.
- **Speedrun:** make CI, the backend and the frontend faster, measured before and after.
- **Locked in:** fix security issues, and add guard tests so the old CI problems can't creep back.

"x100" and "half the code" are on purpose: the skill aims that high to force structural moves, then reports what it actually measured and lists the rest as big swings. It ships with `size_receipt.py`, which measures a cut, and `prove_red.py`, which proves a check fails on the buggy code.

Say "glow up this repo", "speedrun the CI" or "make sure this bug can never come back".

### #3: "Build It Like They Do" Turns Into Guesswork

> "Imitation is the sincerest form of flattery."
>
> Proverb

**The Problem**: You point an agent at a repo you admire and say "do it like that". It describes what the repo probably does, or repeats a README that stopped being true two releases ago. Then it brings over machinery built for a scale you'll never see, and nobody mentions the license.

**The Fix**: [`yoink`](./skills/yoink/SKILL.md). It learns the design and leaves the code. It studies how the repo structures its data, compares that with yours, and looks for what would make your own code better. It reads the source at a pinned commit, writes a short brief with a file and line for every claim, checks the license, and ends with a verdict: adopt, adapt or skip. Then it waits for your OK before building. If you only ask how something works, it answers and changes nothing.

It's slower than just asking. Use it when you want a record you can check, and skip it for small copies.

Say "how does pg-boss stop two workers taking the same job?" or "yoink the retry pattern from this repo".

## Evals

Each skill has an `evals/` folder: small git repos with problems planted in them, plus the assertions a good run should pass. They use the layout `claude plugin eval` reads, so you can rerun them after you change a skill.

## License

MIT
