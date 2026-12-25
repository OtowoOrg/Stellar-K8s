# Key Rotation Policy

This page is the policy that governs when keys, secrets and certificates used by Stellar-K8s must be rotated, who owns each rotation, and what counts as compliant. It does not describe how to perform each rotation; the linked guides do that.

## Scope

This policy covers every key and credential that Stellar-K8s creates, stores or consumes:

- Validator signing seeds (`STELLAR_SEED`)
- Database credentials for Stellar Core and Horizon
- mTLS certificates (operator-managed CA and client/server certificates)
- Webhook TLS certificates and the webhook HMAC key
- Network passphrase secrets
- API tokens, OIDC client secrets and cloud (S3 / IAM) credentials

## Rotation Requirements

| Key / credential | Minimum rotation | Mechanism | Owner | Guide |
|---|---|---|---|---|
| Database passwords (Horizon / Core) | Every 90 days (PCI DSS 8.2.4 baseline); monthly or quarterly schedules are supported | Automated (`secretRotation`) | Platform team | [Secret Rotation](secret-rotation.md) |
| mTLS certificates (client and server) | Before expiry; automatic renewal within the operator threshold | Automated (operator-managed) | Platform team | [mTLS Certificate Rotation](security/mtls-cert-rotation.md) |
| Operator CA certificate | Annually, or immediately on compromise | Manual, in a maintenance window | Security owner | [Rotation Workflows](rotation-workflows.md#ca-certificate-rotation) |
| Webhook TLS certificate | Before expiry | cert-manager auto-renewal | Platform team | [Rotation Workflows](rotation-workflows.md#webhook-tls-certificate-rotation) |
| Webhook HMAC key | Annually, or on compromise or staff change | Manual | Deployer | [Credentials & Secrets](security/credentials-and-secrets.md) |
| Validator seed (`STELLAR_SEED`) | Per the validator operator's security policy; at minimum on suspected compromise | Manual, or the validator key rotation daemon where enabled | Validator operator | [Rotation Workflows](rotation-workflows.md) |
| Network passphrase secret | On network configuration change only | Update Secret; operator reconciles | Deployer | [Rotation Workflows](rotation-workflows.md#network-passphrase-secret-rotation) |
| API tokens / OIDC client secrets | Annually, or on compromise | Manual or External Secrets Operator | Identity owner | [Secret Management](secret-management-guide.md) |
| Cloud credentials (S3 / IAM) | Per cloud provider policy; prefer IRSA or workload identity so no long-lived key exists | Cloud IAM rotation | Cloud owner | [Secret Management with External KMS](secret-management-kms.md) |

The intervals above are the policy targets for this project. Where a row says "automated", the operator performs the rotation; the platform team is still responsible for confirming it ran (see [Monitoring](#monitoring)).

## Rules

1. **Rotate on compromise first.** Any suspected leak of a key triggers immediate rotation, regardless of schedule. Follow the [Incident Response Playbook](security/incident-response-playbook.md).
2. **No zero-downtime shortcuts.** Rotations that affect a running validator or API must use the dual-key or rolling approach described in the linked guides. Do not delete a live key before its replacement is serving.
3. **Keys never live in Git or in plain ConfigMaps.** Store them in a Kubernetes Secret, Vault, or an external KMS-backed store. See [Secrets Access Control](security/secrets-access-control.md).
4. **Least privilege.** Only the service accounts and people listed as owners may read or rotate a key.
5. **Every rotation is recorded.** Automated rotations emit audit events; manual rotations must be logged in the change record with date, owner and reason.
6. **Exceptions are time-boxed.** A key that cannot meet its interval needs a written exception with an expiry date, approved by the security owner.

## Monitoring

- Automated rotations expose Prometheus metrics and events; see [Rotation Monitoring](rotation-workflows.md#rotation-monitoring).
- Alert on any rotation that fails, and on any certificate within its renewal threshold.
- Review the table above at least once a year and after any change to the operator's rotation features.

## Related Documentation

- [Rotation Workflows](rotation-workflows.md): step-by-step procedures for every rotation type
- [Secret Rotation](secret-rotation.md): automated database credential rotation
- [Credentials & Secrets](security/credentials-and-secrets.md): where each secret is stored
- [Compliance Mapping](security/compliance-mapping.md): how these rules map to SOC 2, PCI DSS and ISO 27001
