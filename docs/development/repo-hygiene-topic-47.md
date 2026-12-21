# Repository Hygiene — Topic 47: Stale TODO & CRD Schema Drift Hygiene

This note documents the repository hygiene checks that prevent stale work-item
comments and generated CRD schema drift.

## Rules

1. **Link work-item comments**: Keep `TODO` comments under critical paths linked
   to valid issues so [`scripts/ci/check-stale-todos.sh`](../../scripts/ci/check-stale-todos.sh)
   passes in the `repo-hygiene` CI job.
2. **Prevent CRD schema drift**: After editing CRD definitions under `src/crd/`,
   regenerate derived JSON schemas with
   [`scripts/ci/extract-crd-json-schemas.py`](../../scripts/ci/extract-crd-json-schemas.py)
   and ensure `--check` reports no drift.
3. **Document generated updates**: Follow the
   [Regeneration Guide](regeneration-guide.md) when committing regenerated
   artifacts alongside source changes.

## Cross-References

- [Regeneration Guide](regeneration-guide.md)
- [Scripts Reference](scripts-reference.md)
- [Canonical Repository Health Checklist](repo-health-checklist.md)
