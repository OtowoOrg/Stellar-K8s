# Security Review

> **Issue #1713** — Adds an automated security-review CI workflow and a local `make` target that consolidates dependency auditing, container scanning, and Helm security linting into a single gate.

## Overview

The security review gate runs on every pull request that touches controller source, Cargo manifests, `deny.toml`, Helm charts, or the Dockerfile.  It also runs daily at 03:00 UTC to catch advisories published overnight.

| Check | Tool | Failure condition |
|---|---|---|
| Dependency vulnerabilities | `cargo-audit` | Any unexcepted RUSTSEC advisory |
| License / ban / source policy | `cargo-deny` | Policy violation in `deny.toml` |
| Container & filesystem scan | Trivy | CRITICAL or HIGH CVE |
| Helm chart misconfiguration | Trivy config scan + `helm lint --strict` | CRITICAL/HIGH finding or lint error |

SARIF results from Trivy are uploaded to the repository's **Security → Code scanning** tab for triage.

## Local Usage

```bash
# Full local security review: secret scan, Trivy filesystem scan, RBAC audit
make security-review

# Individual checks
make audit          # cargo-audit + cargo-deny via scripts/dep-gate.sh
make security-scan  # audit + shellcheck + shell safety
make security-all   # audit + shellcheck + SBOM generation
```

`make security-review` runs three steps in order and stops at the first failure:

| Step | Script | Purpose |
|---|---|---|
| Secret scan | `scripts/check-secrets.sh` | Detects committed credentials |
| Trivy filesystem scan | `scripts/trivy-fs.sh` | Filesystem and IaC misconfiguration scan |
| RBAC audit | `examples/security/audit-rbac.sh` | Reviews the operator's RBAC rules |

It does not run `cargo-audit` or `cargo-deny`; use `make audit` for dependency checks. It writes no report file.

## CI Behaviour

| Trigger | Jobs |
|---|---|
| PR / push touching `src/**`, `controller/**`, `Cargo.toml`, `Cargo.lock`, `deny.toml`, `charts/**`, `Dockerfile`, or the workflow file | `dependency-audit`, `trivy-scan`, `helm-security` |
| Daily schedule (03:00 UTC) | All three jobs |
| `workflow_dispatch` | All three jobs |

All three jobs feed into a `security-summary` job that writes a consolidated Markdown table to the workflow summary.

## Artifacts

| Artifact | Retention |
|---|---|
| `sbom-<sha>/` (dependency tree + license JSON) | 90 days |
| Trivy SARIF → Security tab | Permanent (GitHub managed) |

## Dependency Policy

`deny.toml` at the repository root governs which licenses are allowed, which crates are banned, and which registries are trusted.  All `cargo-deny` policy changes must be reviewed by a maintainer.

## Escalation

Security findings that cannot be remediated immediately must be tracked via a GitHub Security Advisory.  See [`incident-response-playbook.md`](incident-response-playbook.md) for the escalation procedure.

## Cross-References

- CI workflow: [`.github/workflows/security-review.yml`](https://github.com/OtowoOrg/Stellar-K8s/blob/main/.github/workflows/security-review.yml)
- Existing audit workflow: [`.github/workflows/security-audit.yml`](https://github.com/OtowoOrg/Stellar-K8s/blob/main/.github/workflows/security-audit.yml)
- Compliance guide: [`compliance-guide.md`](compliance-guide.md)
- Dependency policy: [`dependency-updates.md`](dependency-updates.md)
- Incident response: [`incident-response-playbook.md`](incident-response-playbook.md)
