# Locked in: security playbook

## Scanners to run (pick what fits the stack)

| What | Tools |
|---|---|
| Secrets in code & history | gitleaks, trufflehog |
| Vulnerable deps | `npm audit` / `pnpm audit`, `pip-audit`, `govulncheck`, `cargo audit`, osv-scanner, Trivy |
| SAST | semgrep (`p/default`, plus language packs), CodeQL, bandit (Py), gosec (Go) |
| IaC / containers | checkov, tfsec/trivy config, hadolint, Trivy image scan |
| GitHub Actions | zizmor, actionlint |

Run them in Phase 0 for the baseline, fix in Phase 4, then wire them into CI to fail on new high/critical findings.

## Triage order

1. Live secrets → tell the user immediately; they must rotate (you can't). Then remove from code, add scanner to pre-commit + CI. Removing from history needs their OK (rewrites history).
2. Authn/authz bugs: missing ownership checks (IDOR), privilege escalation, auth bypass on new routes.
3. Injection: SQL/NoSQL/command/template injection, XSS, path traversal, SSRF, unsafe deserialization.
4. Known-exploitable dependency CVEs on reachable code.
5. Hardening gaps.

## CI/CD hardening

- Top-level `permissions: {}` or `contents: read`, widen per job only where needed.
- Pin third-party actions to full commit SHAs.
- No `pull_request_target` checking out PR code with secrets; no secrets exposed to fork PRs.
- Never interpolate `${{ github.event.* }}` user-controlled fields straight into `run:` (script injection) — pass via env.
- Enforce lockfiles; enable dependency review on PRs.
- OIDC to cloud instead of long-lived keys where possible.

## App hardening

- Parameterized queries everywhere; ORM raw-query escape hatches reviewed.
- Validate input at the boundary with a schema (zod, pydantic, etc.).
- Security headers: CSP, HSTS, X-Content-Type-Options, frame-ancestors; cookies `Secure; HttpOnly; SameSite`.
- Rate limit auth, password reset and expensive endpoints.
- Least-privilege DB/service credentials; no admin creds in app runtime.
- Log security events, never log secrets or tokens.
- Fewer dependencies = smaller attack surface (Phase 2 is a security win too).

## Ground rules

- Every fix gets a check (test, semgrep rule, CI scan) so it stays fixed.
- Never disable a security control, scanner or branch protection to make a build pass; flag it to the user instead.
- Changes to production infra, IAM, or shared secrets need the user's explicit OK.
