# Repository Hygiene — Topic 45: CI Cache Key & Workflow Hygiene

This note documents the CI cache key and workflow hygiene checks enforced by the
`repo-hygiene` job in [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml).

## Rules

1. **Consistent cache keys**: Follow the repository cache key naming and scope
   conventions verified by
   [`scripts/ci/check-cache-keys.sh`](../../scripts/ci/check-cache-keys.sh).
2. **Scoped restores**: Avoid overly broad fallback keys that mask dependency
   drift or bloat runner storage.
3. **Avoid duplicate workflow steps**: Reuse existing helper scripts in
   `scripts/ci/` instead of copying shell logic across workflows.
4. **Verify locally before pushing**: Confirm workflow YAML changes remain
   valid and aligned with the `repo-hygiene` job expectations.

## Cross-References

- [Scripts Reference](scripts-reference.md)
- [Canonical Repository Health Checklist](repo-health-checklist.md)
- [CI Commands Reference](../../.github/CI_COMMANDS.md)
