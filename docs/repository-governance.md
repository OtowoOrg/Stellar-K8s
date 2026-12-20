# Repository Governance Files

Covers epics #2096 (branch protection), #2097 (CODEOWNERS update), #2098 (security policy) and #2099 (contributing guidelines).

| Epic  | Topic                  | Source of truth                                   |
|-------|------------------------|---------------------------------------------------|
| #2096 | Branch protection      | [branch-protection.md](branch-protection.md)      |
| #2097 | CODEOWNERS             | [`.github/CODEOWNERS`](https://github.com/OtowoOrg/Stellar-K8s/blob/main/.github/CODEOWNERS) |
| #2098 | Security policy        | [`SECURITY.md`](https://github.com/OtowoOrg/Stellar-K8s/blob/main/SECURITY.md) |
| #2099 | Contributing guidelines| [`CONTRIBUTING.md`](https://github.com/OtowoOrg/Stellar-K8s/blob/main/CONTRIBUTING.md) |

## Verify

```bash
make governance-check
```

Expected output: `governance files: OK`. The target fails if any file above is missing or this page is not in the `mkdocs.yml` nav.
