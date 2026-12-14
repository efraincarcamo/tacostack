# Probes that find real problems

Use these while verifying claims. Each one comes from a finding that a well-written PR description had hidden.

## State and guards

- **Combined guards on mixed states.** `site.state === "live" && tenant.status === "live"`: what happens to a live site whose tenant is `past_due` or `canceled`? List the real enum values and walk each one through.
- **Bypass branches.** `h.launched || h.approved === h.draft`: after launch, is approval ever required again? Does the doc promise it is?
- **Self-attested escapes.** A checkbox (`verified: true`) or a free-text reason with a minimum length replacing an approval. Fine if documented as such, a weak claim if described as a control.
- **Rollback symmetry.** Restoring or reverting changes the public pointer. Does it also update the status fields other systems read (tenant status, order status, site state)?
- **Lost approval.** Does any automatic write (autosave, background sync) reset approval or review state without the user doing anything?

## Shared helpers and duplicated code

- A helper whose result means "hold" in one caller and "reject" in another. New callers of an old helper often pick the stricter handling and silently drop data (leads, signups, bookings) when an external service fails.
- Fixes applied to one of several per-app copies (hooks, CSP configs, middleware). `git grep` the siblings.
- Comments on shared code that the new callers make false.

## Flags, allowlists and pause switches

- What does each flag block besides the thing it's named for? Pause, kill and allowlist removal must not block read-only views, rollback or cost reconciliation.
- What happens to existing data when a tenant leaves an allowlist: is it still served, still manageable?
- "Dormant", "no behavior change", "safe to merge": find every changed function on shared paths (webhooks, checkout, public reads, domain attach) and confirm each is gated.

## Money, quotas and budgets

- Which bucket does each case land in? Check the exact condition that picks onboarding vs maintenance, trial vs paid, migration vs new.
- Does the reserve actually bound the spend? Check input size limits, max output tokens and price per unit together.
- On failure with unknown cost: is the hold kept, and can anything release it besides a human?
- Can a redelivered task or retried request charge twice?

## Concurrency and reservations

- Reserve-then-act flows (domains, inventory, slugs): on each failure exit after the reservation, is it released, kept on purpose, or leaked? Does the doc say the same?
- Is releasing safe when the external call may have partly succeeded (timeout, ambiguous error, a request already sent)?
- Are keys normalized the same way in every reader and writer (case, `www.`, trailing dots)?
- Is the "atomic" step really one transaction, or a save followed by a separate claim that can fail?

## Tests and verification claims

- Tests that write directly to the DB to satisfy the gate they claim to exercise.
- Tests covering only the in-memory fallback while production uses Firestore or SQL.
- One identity playing two roles (operator and owner), so separation isn't tested.
- Fields left undefined so equality checks pass trivially.
- "N tests passed" and similar claims: check CI on the **head** commit, since late fix commits often land after the local run.
- Pilot or smoke scripts: does the scenario match the real pilot (custom domain, paid plan, SSL) or a simpler one?

## Process and history

- "Reviewed": count actual reviews and comments on each referenced PR.
- Customer data, photos, keys or `.env` files added in early commits and removed later are still in history.
- Identical boilerplate verification text across many PR bodies is a sign it was not re-run per PR.

## Infra and ops docs

- Every identity, role, bucket or queue the ops doc mentions: is it in Terraform (or equivalent)?
- Does the runtime identity have the permissions the code path needs, and no more?
- Hot paths: a new transaction or uncached read on every public request is a latency and contention risk even if correct.
- Recovery steps: can an operator actually perform each one with the tools and permissions the PR provides?
- Secrets and settings the PR says are "not populated yet": if main auto-deploys, what does each code path do without them on the first deploy (soft fallback, or a 500)?
- Origin bypass: if a check depends on a host or edge header, can a caller reach the origin directly (public run.app or similar) and skip it? Is the header gated by a secret, or can anyone set it?
