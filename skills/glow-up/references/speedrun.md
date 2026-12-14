# Speedrun: performance playbook per layer

Always: measure → change one thing → re-measure → keep only if it helped.

## CI (usually the biggest win)

Profile: `gh run view <id> --json jobs` for per-job/step timings across ~20 recent runs; find the critical path.

- **Cache**: package-manager store (keyed on lockfile hash), build outputs (Turborepo/Nx/Bazel/Gradle remote cache), Docker layers (`cache-from`/BuildKit).
- **Do less**: path filters, affected-only builds/tests (`nx affected`, `turbo --filter=...[origin/main]`), skip docs-only changes.
- **Parallelize**: split lint/typecheck/test/build into parallel jobs; shard tests (`--shard`, `pytest-xdist`, `go test -p`); matrix only where it buys coverage.
- **Cancel stale runs**: `concurrency: { group: ${{ github.workflow }}-${{ github.ref }}, cancel-in-progress: true }` for PRs.
- **Cut setup cost**: one install shared via artifacts/cache, slimmer runner images, pre-built toolchain images, `npm ci` over `npm install`.
- **Faster tools where drop-in**: e.g. pnpm/bun over npm, esbuild/swc over tsc/babel for transpile, ruff over flake8+isort+black, vitest over jest — only if the suite passes unchanged.
- **Off the critical path**: nightly for slow e2e/fuzz, required-check only on what gates merge.
- **Flakes**: fix, don't retry-loop; retries hide real bugs and burn minutes.

## Backend

Profile: APM traces, `EXPLAIN ANALYZE` on slow queries, language profilers (py-spy, pprof, clinic.js, async-profiler), query logs per request.

- N+1 queries → eager loading / batching (DataLoader). Add a query-count assertion test as the guard.
- Missing indexes on filtered/joined/sorted columns.
- Cache read-heavy data (in-process LRU, Redis, HTTP caching headers/ETags) with explicit invalidation.
- Move slow side work (email, webhooks, image processing) to a queue.
- Batch and parallelize independent I/O; set timeouts on every outbound call.
- Right-size pools; avoid per-request client construction.
- Serialization: avoid over-fetching fields; paginate.
- Cold start: lazy-load heavy modules, trim deps (Phase 2 helps).

## Frontend

Profile: production build bundle analyzer (`vite-bundle-visualizer`, `webpack-bundle-analyzer`, `next build` output), Lighthouse, React Profiler / Performance panel.

- Route-level code splitting; lazy-load below-the-fold and rarely used features.
- Replace heavy deps (moment → date-fns/Intl, lodash → native, big icon packs → per-icon imports).
- Images: modern formats (AVIF/WebP), correct sizes, `loading="lazy"`, explicit dimensions (CLS).
- Fonts: subset, `font-display: swap`, preload the one critical font.
- Kill render-blocking scripts; defer third-party tags.
- Fix re-render storms: memoization where profiling shows it, stable props, state colocation.
- Server-render or pre-render where it cuts time-to-content.
- Guard it: `size-limit` or bundle budgets in CI, Lighthouse CI thresholds.

## On "x100"

x100 usually only comes from *not doing the work at all*: caching, skipping unaffected targets, removing a step, or replacing an O(n²) path. Look for those first; micro-optimizations add up to percent, not orders of magnitude. Report the real multiplier.
