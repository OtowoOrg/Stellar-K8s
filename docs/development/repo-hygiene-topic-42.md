# Repository Hygiene — Topic 42: CODEOWNERS & Ownership Rules

This note documents the repository hygiene standard for maintaining
[`.github/CODEOWNERS`](../../.github/CODEOWNERS) in Stellar-K8s.

## Rules

1. **Default rule first**: Keep `* @stellar-k8s-maintainers` at the top so
   specific rules below override it (GitHub applies the **last matching rule**,
   not a union of owners).
2. **Trim redundant default-only entries**: Remove path entries whose sole owner
   is already `@stellar-k8s-maintainers` **only** when no earlier rule (such as
   `*.md` or a parent directory rule) would otherwise change their effective
   owner.
3. **Preserve Markdown sibling rules**: Keep explicit directory rules like
   `/config/` whenever the directory contains `.md` files that should not fall
   back to the earlier `*.md @stellar-k8s-maintainers @docs-team` rule.
4. **Verify effective owners**: Before merging changes, spot-check critical
   paths such as `/src/webhook/` (`@security-team`),
   `/.github/workflows/performance.yml` (`@performance-team`), ordinary
   controller files, and unmatched root paths.

## Cross-References

- [CONTRIBUTING.md — Fork and Pull Request Workflow](../../CONTRIBUTING.md)
- [Canonical Repository Health Checklist](repo-health-checklist.md)
- [Branch Protection](../branch-protection.md)
