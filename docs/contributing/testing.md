# Documentation Testing

How Stellar-K8s documentation is validated in CI and locally.

## Link checking

| Check | Command | CI job |
| --- | --- | --- |
| Internal file and anchor links | `python3 scripts/check-links.py` / `make link-check` | `ci.yml` docs-link-check |
| Repo-wide links (markdown, source, configs) | `make link-check-all` (lychee) | `ci.yml` repo-wide-link-check |
| Weekly external link scan | lychee with `lychee.toml` | `link-check.yml` |

## Docs build

Build the site exactly like CI before pushing docs changes:

```bash
pip install -r requirements.txt
mkdocs build --strict
```

A strict build fails on missing nav targets, unresolvable links, and
warnings from plugins. Fix the warning rather than working around it.

## Generated pages

`docs/api-reference.md` is generated from the CRD schema — never edit it
by hand. Regenerate and verify with:

```bash
make generate-api-docs
make check-api-docs
```

## Stale content

`make check-stale-docs` flags documentation that has fallen behind the
source code. Update the page or the code so they agree again.

## Release notes

Release notes are generated from the commit history since the previous
tag. Preview them locally before tagging so the published notes are
accurate:

```bash
make release-notes
```

This invokes `scripts/generate-release-notes.sh`, which groups merged
pull requests and commits by type and writes the notes to stdout. To
preview notes for a specific range, pass the range to the script
directly:

```bash
scripts/generate-release-notes.sh v0.1.0..HEAD
```

When a tag is pushed, the release workflow runs the same script and
publishes the generated notes as the GitHub release body. Do not edit
the published notes by hand — fix the commit or PR title and re-run the
workflow instead.

See [Releasing](../release-process.md) for the full tagging and release
process, and [Contributing](index.md) for commit and PR title
conventions that feed into the generated notes.
## Repository hardening

The repository ships four hardening targets that mirror the release
pipeline. Run them locally before opening a PR that touches dependencies,
the Helm chart, or release metadata.

| Target | Command | Script | CI job |
| --- | --- | --- | --- |
| Dependency audit | `make audit` | `scripts/dep-gate.sh` | `release.yml` dependency-audit |
| Vulnerability scan | `make vuln-scan` | `scripts/trivy-fs.sh` | `release.yml` vuln-scan |
| Release notes | `make release-notes` | `scripts/generate-release-notes.sh` | `release.yml` release job |
| Version bump | `make bump-version` | `scripts/bump-chart-version.sh`, `scripts/tag-release.sh`, `scripts/tag-chart.sh` | `release.yml` helm job |

### Usage notes

- **`make audit`** runs `cargo audit` against the workspace using the
  policy in `.cargo/audit.toml`. Advisories are ignored **only** through
  `.cargo/audit.toml` — do not add ad-hoc `--ignore` flags to scripts or
  CI. Every entry in that file should carry a comment explaining why the
  advisory does not apply and when it can be removed.
- **`make vuln-scan`** runs a Trivy filesystem scan via
  `scripts/trivy-fs.sh`. Trivy findings are **advisory**: they are
  reported for triage and do not fail the build. Triage genuine issues
  into follow-up work rather than silencing them.
- **`make release-notes`** generates the release notes body from merged
  changes using `scripts/generate-release-notes.sh`. Review the output
  before publishing; the same script feeds the `release.yml` release job.
- **`make bump-version`** updates the chart version with
  `scripts/bump-chart-version.sh` and is paired with the tagging helpers
  `scripts/tag-release.sh` and `scripts/tag-chart.sh`. The `helm` job in
  `release.yml` performs the same steps in CI, so a local run should
  leave the working tree in the state CI expects.

### Cross-references

- Dependency and vulnerability policy: see the audit configuration in
  `.cargo/audit.toml` and the scan script in `scripts/trivy-fs.sh`.
- Release process: see the release workflow in `.github/workflows/release.yml`.
- Link integrity for any docs you add alongside these targets is covered
  by `make link-integrity` and the strict `mkdocs build --strict` above.
