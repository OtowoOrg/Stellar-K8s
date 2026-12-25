# Periodic Access Review

This runbook defines how operators review who, and what, can access the Stellar-K8s operator and the resources it manages. It covers three surfaces:

1. **Cluster RBAC**: the operator ServiceAccount and the human roles that can read or change `StellarNode` resources and Secrets.
2. **Repository access**: who can merge to `main` and who owns each path, as defined by `.github/CODEOWNERS`.
3. **Secret access**: who can read the credentials the operator consumes.

It is the recurring evidence source for the "Secret access reviewed and audited" and RBAC rows in the [Compliance Checklist](../production-security-hardening.md#compliance-checklist). The least-privilege permission map the review checks against is in [RBAC Hardening](rbac-hardening.md).

## Cadence and owners

| Review | Frequency | Owner | Evidence |
| --- | --- | --- | --- |
| Cluster RBAC bindings | Quarterly, and after any operator upgrade | Platform / SRE on-call | Signed-off export of bindings (see below) |
| Operator ServiceAccount permissions | Every release, and whenever `charts/stellar-operator/templates/rbac.yaml` changes | Maintainers with `@security-team` review | `examples/security/audit-rbac.sh` output |
| Repository access and CODEOWNERS | Quarterly | Repository admins | Team membership export and CODEOWNERS diff |
| Secret access | Quarterly, and on any staff offboarding | Security team | Secret-backend audit log (Vault, AWS Secrets Manager, or KMS) |

A review is not complete until every finding has an owner and a due date, or is marked as accepted with a reason.

## Procedure

### 1. Cluster RBAC

Export every binding that references the operator namespace, the managed workload namespace, or the operator's ClusterRoles:

```bash
kubectl get rolebindings,clusterrolebindings -A -o wide \
  | grep -Ei 'stellar|operator' > access-review-bindings.txt

kubectl get clusterrolebindings -o json \
  | jq -r '.items[] | select(.roleRef.name=="cluster-admin") | .metadata.name + " -> " + ([.subjects[]? | (.kind + "/" + (.namespace // "-") + "/" + .name)] | join(", "))'
```

Check each result against these rules:

- The operator ServiceAccount (`stellar-operator`) must not be bound to `cluster-admin`.
- No human subject should hold write access to Secrets in the managed `stellar` namespace unless they are on the on-call or break-glass list.
- Every binding must name a current team, user, or ServiceAccount. Remove bindings for people who have left.

Confirm what the operator ServiceAccount can actually do:

```bash
kubectl auth can-i --list \
  --as=system:serviceaccount:stellar-system:stellar-operator \
  -n stellar

bash examples/security/audit-rbac.sh
```

Any wildcard verb or resource, or any permission not listed in [RBAC Hardening](rbac-hardening.md#exact-permission-map), is a finding.

### 2. Human access to the operator API

The REST API authorizes requests through `SubjectAccessReview` (`src/rest_api/auth.rs`). Confirm that each persona in the compliance checklist (reader, operator, admin, auditor) maps to a binding you have reviewed in step 1:

```bash
kubectl auth can-i get stellarnodes -n stellar \
  --as=<user-or-group-to-check>
kubectl auth can-i patch stellarnodes -n stellar \
  --as=<user-or-group-to-check>
```

Use `kubectl auth can-i` with the same identity that the API receives. A reader should return `no` for `patch` and `create`.

### 3. Repository access

- Compare `.github/CODEOWNERS` against the current GitHub team membership. Every team named in CODEOWNERS must exist and have members.
- Confirm that branch protection and rulesets on `main` still require review from code owners. See [Branch Protection](../branch-protection.md).
- Remove write access for anyone who no longer contributes. Record removals in the review output.

### 4. Secret access

- List who can read each secret the operator consumes (validator seeds, database credentials, API keys). The source of truth is the secret backend, not Kubernetes.
- Check the secret backend audit log for reads by identities that are not on the reviewed list.
- Confirm rotation dates are current, as required by [Secret Rotation](../secret-rotation.md).

## Recording the result

Store the review output in the internal evidence location, not in this repository, because it contains usernames and group names. Each record must include:

- Date, reviewer, and reviewed scope (cluster, repository, secrets).
- The bindings and memberships reviewed, with counts.
- Findings, each with an owner, a due date, or an accepted-risk reason.
- Sign-off from someone other than the reviewer.

## Failure criteria

Treat the review as failed, and block the next release or production promotion, if any of these hold:

- The operator ServiceAccount has `cluster-admin`, wildcard RBAC, or Secret write access outside the operator's documented scope.
- A departed user or unknown subject still holds a binding to the operator or managed namespaces.
- A CODEOWNERS team has no members, or a protected path has no code owner.
- Secret backend logs show reads from identities that cannot be explained.

## Related references

- [RBAC Hardening](rbac-hardening.md)
- [Secrets Access Control](secrets-access-control.md)
- [Credentials and Secrets](credentials-and-secrets.md)
- [Security Review](security-review.md)
- [Production Security Hardening](../production-security-hardening.md)
