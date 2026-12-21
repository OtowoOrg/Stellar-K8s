# Repository Hygiene — Topic 43: Documentation & Navigation Hygiene

This note captures the documentation hygiene checklist for keeping Stellar-K8s
docs navigable, consistent, and free of dangling links or orphaned pages.

## Rules

1. **File naming**: Place new development guides under `docs/development/` using
   `kebab-case.md` filenames.
2. **Navigation registration**: Register every new documentation page under the
   appropriate section in [`mkdocs.yml`](../../mkdocs.yml) so it is discoverable
   and passes navigation coverage checks.
3. **Relative links**: Use relative paths for internal links and confirm each
   target exists in the repository.
4. **Cross-references**: Link related guides back to each other (for example,
   linking new hygiene notes from the
   [Canonical Repository Health Checklist](repo-health-checklist.md)).

## Cross-References

- [Canonical Repository Health Checklist](repo-health-checklist.md)
- [Documentation Navigation Coverage](docs-nav-coverage.md)
- [Documentation Link Integrity](docs-link-integrity.md)
- [Documentation Build](docs-build.md)
