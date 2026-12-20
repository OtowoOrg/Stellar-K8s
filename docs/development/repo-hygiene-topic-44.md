# Repository Hygiene — Topic 44: Pull Request & Issue Tracking Hygiene

This note summarizes the pull request and commit hygiene practices expected for
all Stellar-K8s contributions.

## Rules

1. **Conventional Commits**: Prefix commit messages with a standard type (for
   example, `chore:`, `docs:`, `fix:`, or `feat:`).
2. **DCO sign-off**: Sign off every commit with `git commit -s` so it includes
   the `Signed-off-by:` trailer.
3. **Link issues clearly**: In the PR description, reference every resolved issue
   with GitHub closing keywords (for example, `Closes #2100`).
4. **Keep diffs focused**: Limit each PR to the changes required for its linked
   issue(s) and avoid unrelated formatting or refactoring churn.
5. **Pre-PR verification**: Confirm links, YAML navigation entries, and
   ownership rules remain valid before requesting review.

## Cross-References

- [Canonical Repository Health Checklist](repo-health-checklist.md)
- [CONTRIBUTING.md](../../CONTRIBUTING.md)
- [Issue Label Review](issue-label-review.md)
