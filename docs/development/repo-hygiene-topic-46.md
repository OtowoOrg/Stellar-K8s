# Repository Hygiene — Topic 46: Config Sample & YAML Schema Hygiene

This note documents the hygiene requirements for sample Kubernetes manifests and
YAML configuration files under `config/samples/`.

## Rules

1. **Validate sample manifests**: Keep manifests under `config/samples/` valid
   against [`scripts/ci/validate-config-samples.sh`](../../scripts/ci/validate-config-samples.sh)
   (kubeconform validation run in the CI `repo-hygiene` job).
2. **Keep YAML formatting consistent**: Follow repository `.yamllint.yml` rules
   for indentation, line endings, and quoting.
3. **Sync examples with CRD changes**: Whenever CRD schemas change in
   `src/crd/`, update affected sample manifests in the same pull request.
4. **Cross-check schema docs**: Consult
   [YAML Schema Validation](../yaml-schema-validation.md) for local validation
   commands and troubleshooting.

## Cross-References

- [YAML Schema Validation](../yaml-schema-validation.md)
- [Scripts Reference](scripts-reference.md)
- [Canonical Repository Health Checklist](repo-health-checklist.md)
