# No crumbs: cutting safely

## Entry points (map these before calling anything dead)

Code is live if any entry point reaches it, directly or through a chain. Collect all of them:

- **Manifests**: `package.json` (`main`, `bin`, `exports`, `scripts`), `pyproject.toml` scripts, `setup.cfg` console_scripts, `Cargo.toml` bins, `go` `main` packages.
- **Runtime bootstraps**: server entry files, `Dockerfile` `CMD`/`ENTRYPOINT`, `Procfile`, `docker-compose`, k8s manifests and Helm charts, serverless/Lambda handlers, `vercel.json`/`netlify.toml`.
- **Schedulers**: `crontab` files, k8s `CronJob`, GitHub Actions `schedule:`, Celery beat, Sidekiq cron, cloud schedulers in IaC.
- **CI and tooling**: workflow `run:` lines, Makefiles, git hooks, lint/build configs that load plugins by name.
- **Dynamic loading** (grep for all of these before declaring a file dead):
  - JS/TS: `require(` or `import(` with a non-literal argument, template strings or `+` concatenation in a path, `readdirSync`/`glob` over a folder, `require.context`.
  - Python: `importlib.import_module`, `__import__`, `getattr(module, name)`, entry_points, Django `INSTALLED_APPS` and URLconf strings, Celery task names.
  - Other: reflection (`Class.forName`, `reflect`), DI container registrations, plugin names in YAML/JSON config, route tables mapping strings to modules.
- **People**: scripts named in README, runbooks, on-call docs, incident postmortems. These are live for a human even with zero code references, so they belong on the "needs a human" list, not in the cut.

When a folder is loaded dynamically (`require("./providers/" + name)`), every file in it is live unless you can show no key ever maps to it. Searching only for the file's exported names misses this; search for the folder path and the basename as a string too.

Names lie both ways: `legacy/` or `old_` files can still be imported, and a tidy `utils/` file can have zero callers. Decide by references, never by name.

## Proving something is unused

Strong evidence (safe to delete):
- No references anywhere: `git grep -w <symbol>` across all apps, scripts, CI, infra, docs.
- Dead-code tools agree: `knip` / `ts-prune` (TS/JS), `vulture` (Python), `deadcode` / `staticcheck -checks U1000` (Go), `cargo udeps` / `-W dead_code` (Rust), `unused` IDE inspections (JVM).
- Unused deps: `depcheck`/`knip` (JS), `deptry` (Python), `go mod tidy` diff, `cargo machete`.
- Feature flag permanently on or off in every environment config → delete the dead branch and the flag.
- Coverage from the full suite plus production traffic logs shows zero hits (if the user can supply logs).

- Generated output checked in (`dist/`, `build/`, compiled assets) with nothing deploying from the committed copy: delete it and add it to `.gitignore`. Check Dockerfiles and deploy config first.

Weak evidence (put on the "needs a human" list instead):
- Dynamic dispatch: string-built imports, reflection, DI containers, plugin registries, `getattr`.
- Things external systems call: public API routes, webhooks, cron, queue consumers, CLI flags in other repos' scripts.
- DB columns/tables (other services or analytics may read them).
- Anything referenced only in docs or runbooks.

## Highest-yield cuts

1. Checked-in generated files and build output (regenerate in CI instead).
2. Duplicate copies of the same helper/config per package → one shared copy.
3. Abandoned experiments, examples, old migrations already squashed, v1 code paths with no callers.
4. Heavy dependencies used for one function (lodash for `_.get`, moment for formatting) → stdlib or small inline code.
5. Wrapper layers with exactly one implementation and no test seam value.
6. Commented-out code and stale TODO blocks (git keeps the history).
7. Overlapping CI workflows and scripts doing the same lint/test twice.
8. Dead feature flags and their branches.

## Cut ledger format

```markdown
| Path | Lines | Evidence | Action |
|---|---|---|---|
| public/build/ | 2,140 | output of `npm run build`; deploy builds fresh, nothing serves the committed copy | cut |
| src/payments/providers/adyen.js | 85 | loaded by `require("./providers/" + config.provider)`; prod config names adyen | keep |
| tools/backfill_invoices.py | 60 | no code refs, but the on-call runbook tells people to run it | needs a human |
```

## Batch discipline

- One category per commit, small enough to review.
- Full test suite + Phase 1 checks green after every batch.
- Commit message: what was removed, size delta, proof it was unused.
- If anything goes red, revert that batch rather than patching forward.
