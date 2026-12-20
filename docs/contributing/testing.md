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

See [Releasing](../releasing.md) for the full tagging and release
process, and [Contributing](index.md) for commit and PR title
conventions that feed into the generated notes.