# Cloud IAM Role Review

> Periodic review checklist for the cloud IAM roles, workload identities, and service accounts that Stellar-K8s deployments depend on.
>
> Tracking: #2191

This page covers **cloud-provider identities** (AWS IAM roles via IRSA or instance profiles, GCP service accounts via Workload Identity, and equivalent Azure identities). Kubernetes RBAC is covered separately in [rbac-hardening.md](rbac-hardening.md).

---

## Scope

| Identity | Used by | Typical grant | Reference |
|---|---|---|---|
| Operator workload identity | `stellar-operator` ServiceAccount (snapshot reconciler, cloud SDK calls) | Only the APIs enabled for the deployment | `src/controller/snapshot/reconciler.rs` (SDK uses ambient credentials: IRSA, instance role, or `~/.aws/credentials`) |
| History archive access | Archive upload, pruning, and verification jobs | Scoped to the archive bucket prefix | [archive-pruning.md](../archive-pruning.md) |
| Forensic snapshot writer | Forensic snapshot jobs | `s3:PutObject` on the forensic prefix only | [forensic-snapshot.md](../forensic-snapshot.md) |
| Volume snapshot KMS access | EBS CSI driver role / GCE PD CSI service account | KMS encrypt/decrypt on one key | [volume-snapshots.md](../volume-snapshots.md) |
| DNS management | Node or ExternalDNS identity | Route53 record changes in named hosted zones | [peer-discovery.md](../peer-discovery.md) |
| Secret retrieval | External Secrets Operator ServiceAccount | Read-only on the validator secret prefix | [rbac-hardening.md](rbac-hardening.md#aws-secrets-manager-through-eso) |

Stellar-K8s should never hold a long-lived static cloud credential in a manifest. Any identity that appears in a `StellarNode`, Helm value, or ConfigMap is a finding.

---

## Review Checklist

Run this checklist for every role or service account in the table above, at least once per quarter and before each production release.

### 1. Inventory

- [ ] Every identity has a named owner and a documented purpose.
- [ ] Every identity is bound to a Kubernetes ServiceAccount through IRSA or Workload Identity, not an access key.
- [ ] No access keys or service-account JSON keys exist in `values.yaml`, `StellarNode` specs, or Git history.

### 2. Least privilege

- [ ] Actions are limited to the exact APIs the feature uses (for example, `s3:GetObject` and `s3:ListBucket` for read-only archive verification, not `s3:*`).
- [ ] Resources are scoped to bucket prefixes, hosted zones, or KMS key ARNs, not `*`.
- [ ] Wildcard resources are allowed only where the provider requires them (for example, `route53:ListHostedZones`) and are noted in the review.
- [ ] Features that are disabled in the deployment have no permissions granted.

### 3. Trust policy

- [ ] The trust policy (IRSA `sub`/`aud` conditions, or Workload Identity binding) names the exact namespace and ServiceAccount.
- [ ] No trust policy accepts a wildcard namespace or service account.
- [ ] Cross-account or cross-project trust is listed explicitly and approved by the owner.

### 4. Lifecycle

- [ ] Credentials are short-lived (STS or metadata-served tokens). Rotation is automatic; no manual rotation is required.
- [ ] Roles that are no longer used are deleted, not left attached.
- [ ] Changes to IAM policies go through the same review as code changes.

### 5. Observability

- [ ] CloudTrail (AWS) or Cloud Audit Logs (GCP) are enabled for the accounts that hold these roles.
- [ ] Alerts fire on `AccessDenied` spikes from operator identities.
- [ ] Policy changes on these roles produce an audit event that is retained per [compliance-mapping.md](compliance-mapping.md).

---

## Review Procedure

1. Export the current policy for each identity:
   - AWS: `aws iam get-role-policy`, `aws iam list-attached-role-policies`, and `aws iam get-role` for the trust policy.
   - GCP: `gcloud projects get-iam-policy` filtered to the service account, and `gcloud iam service-accounts get-iam-policy`.
2. Compare each policy against the grants in the table above and the checklist.
3. Use the provider's policy simulator (`aws iam simulate-principal-policy`) to confirm that the operator can perform its required actions and cannot perform the forbidden ones.
4. Record the result (date, reviewer, findings, and any removed grants) in the change log for the release.
5. Open a PR for every grant that is removed or narrowed. Do not widen a grant without a documented feature requirement.

---

## Findings to Reject

A review should fail if any of the following are true:

- A role uses `"Action": "*"` or `"Resource": "*"` for a storage, KMS, or secret-read permission.
- A ServiceAccount has an IAM binding whose trust condition is missing or matches all namespaces.
- A static access key or service-account key is present in Git, Helm values, or cluster Secrets created by Stellar-K8s.
- A role is shared between the operator and unrelated workloads.

---

## Related Docs

- [rbac-hardening.md](rbac-hardening.md) — Kubernetes RBAC and ESO least-privilege policy
- [credentials-and-secrets.md](credentials-and-secrets.md) — credential ownership and rotation
- [secrets-access-control.md](secrets-access-control.md) — secret rotation runbooks
- [compliance-mapping.md](compliance-mapping.md) — control mapping for audit evidence
- [archive-pruning.md](../archive-pruning.md) — S3 and GCS permissions for archive pruning
