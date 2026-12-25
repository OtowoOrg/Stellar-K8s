# Operator Environment Variables Cheat Sheet

Quick reference for the key environment variables used by the Stellar-K8s operator.

| Variable | Default | Description |
| :--- | :--- | :--- |
| `STELLAR_OPERATOR_CONFIG` | _(none)_ | Path to the operator configuration file. |
| `STELLAR_OPERATOR_IMAGE` | _(none)_ | Container image reference used by the operator for managed workloads. |
| `OPERATOR_NAMESPACE` | `default` | Kubernetes namespace where the operator and webhooks run. |
| `OPERATOR_LEASE_NAME` | `stellar-operator-leader` | Name of the Kubernetes `Lease` resource used for leader election. |
| `POD_NAMESPACE` | `default` | Namespace of the running operator pod (typically injected via Downward API). |
| `POD_NAME` | `HOSTNAME` | Name of the running operator pod (falls back to `HOSTNAME`). |
| `REST_API_PORT` | `8080` | Port on which the operator REST API server listens. |
| `RUST_LOG` | `info` | Log level filter (e.g., `info`, `debug`, `stellar_k8s=debug`). |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | _(disabled)_ | OTLP gRPC/HTTP endpoint for OpenTelemetry trace export. |
| `SCHEMA_MIGRATOR_ENABLED` | `false` | Enables automatic CRD/schema migration checks on startup. |
| `STELLAR_APPARMOR_ENABLED` | `false` | Gates pod-level AppArmor annotations on generated validator workloads. When `true` the operator adds `container.apparmor.security.beta.kubernetes.io/<container>: runtime/default` annotations to every validator `Pod` it creates. When unset or `false`, no AppArmor annotations are applied. Requires Kubernetes 1.4+ and an AppArmor-aware container runtime. |

## Example: Enabling AppArmor Annotations

To enable AppArmor profile enforcement on validator pods, set `STELLAR_APPARMOR_ENABLED` in the operator `Deployment`:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: stellar-operator
  namespace: stellar-system
spec:
  template:
    spec:
      containers:
        - name: operator
          image: stellar-k8s/operator:latest
          env:
            - name: STELLAR_APPARMOR_ENABLED
              value: "true"
```

After applying, every new validator `Pod` will carry the AppArmor annotation:

```yaml
metadata:
  annotations:
    container.apparmor.security.beta.kubernetes.io/stellar-node: runtime/default
```

Existing workloads must be recreated (delete the `StellarNode` and re-apply) for the annotation to take effect.

!!! note "Runtime prerequisite"
    AppArmor annotations require a Linux kernel with AppArmor LSM enabled and a container runtime that understands the `container.apparmor.security.beta.kubernetes.io/*` annotation. Most recent Kubernetes distributions (1.4+) include this by default. If your cluster does not support AppArmor, the annotation is silently ignored and does not cause the pod to fail.

## Related Documentation

- [Operations Overview](../operations/index.md)
- [CRD Architecture Manual](crd-manual.md)
- [Pod Security Standards](../security/pss.md)
