# Running end-to-end checks locally without colliding with other sessions

Several agent sessions often share one machine. Default dev ports (3000-3002, emulator 8080/9099) may already belong to another worktree's server or emulator. If you reuse them:

- Playwright's `reuseExistingServer` silently tests the **other** worktree's build, so a green run says nothing about your code.
- Seeding writes into another session's emulator data.

So before running anything, check who holds the ports:

```bash
for p in 3000 3001 3002 8080 9099; do lsof -nP -iTCP:$p -sTCP:LISTEN | tail -n +2; done
lsof -a -p <PID> -d cwd -Fn   # which directory a listener runs from
```

Never stop processes you didn't start.

## Isolated run

1. **Pick free ports** for the apps and emulators, and check they are free.
2. **Emulators**: write a separate Firebase config in your scratch directory with the new ports, `ui.enabled: false`, and distinct `hub` and `logging` ports. Point `rules` and `indexes` at absolute paths in the repo. Start with `--config <scratch config> --project <demo-project>`.
3. **App env**: if the repo hardcodes ports and emulator hosts in an env module (for example `scripts/e2e-env.mjs`), change them temporarily in the working tree. Build-time public variables are inlined, so rebuild after changing them. Record that the change must be reverted.
4. **Start the built apps yourself** on the new ports, and set the Playwright base URL variables (for example `PLAYWRIGHT_BASE_URL_*`) so Playwright starts no servers of its own. Export the emulator host variables for the seed script and the test process too.
5. Wait for readiness with a bounded loop (curl each port), then seed, then run the suite.

## Feature-specific scripts

Pilot or smoke scripts often need extra env (allowlists, operator IDs, a separate demo project, private media directories) and input files such as customer photos. If the real inputs aren't available, generate clearly synthetic placeholders (for example, gradient images with the expected file names and formats) and say in the report that real content was not tested.

To check a runtime switch (a pause flag, say), restart only the affected app with that env set and hit the API directly: confirm what is allowed and what is refused.

## Clean up

- Stop every process you started, by task or PID.
- Revert temporary env and config edits (`git checkout -- <file>`), and confirm `git status` is clean apart from intended changes.
- Remove files the scripts wrote outside your scratch directory, such as screenshots.
- Confirm none of your ports are still listening.

## Report

State which suite ran, the pass, fail and skip counts, which ports and env were used and why, and what the suite does **not** cover. Many suites have no specs for the feature under review, in which case a green run only shows nothing else broke.
