# Updating Network Policies

This guide explains how to change `NetworkPolicy` rules for Stellar workloads without cutting off validator peer traffic or API access. It covers the two policy layers the operator uses:

- **Per-node policies** generated from `spec.networkPolicy` on each `StellarNode` (see [Network Isolation](./network-isolation.md#a-per-node-policies-reconciler-generated)).
- **Namespace-level policies** deployed by the Helm chart via `networkIsolation` values (see [Network Isolation](./network-isolation.md#b-namespace-level-policies-helm-deployed)).

For rule templates to copy from, see [Network Policy Templates](./network-policy-templates.md). For the default-deny model these changes build on, see [Zero-Trust Network Policies](./network-policy-zero-trust.md).

## Before You Change Anything

1. **Confirm your CNI enforces NetworkPolicy.** Flannel does not enforce it by default. See the [CNI dependency note](./network-isolation.md#security-considerations).
2. **Record the current policies** so you can roll back:

   ```bash
   kubectl get networkpolicies -n <namespace> -l app.kubernetes.io/managed-by=stellar-operator -o yaml \
     > np-backup-$(date +%Y%m%d%H%M).yaml
   ```

3. **Identify the flows you are changing.** Validator peer traffic uses TCP 11625; the HTTP/API and metrics ports come from your node configuration. Anything you remove must not be needed by a peer, Horizon, or Prometheus.

## Option A: Update a Per-Node Policy

Per-node policies are driven entirely by `spec.networkPolicy` on the `StellarNode`. Do not edit the generated `NetworkPolicy` directly; the operator owns it.

```yaml
spec:
  networkPolicy:
    enabled: true
    allowNamespaces:
      - stellar-mainnet-horizon
    allowPodSelector:
      app.kubernetes.io/name: my-client
    allowCidrs:
      - 10.20.0.0/16
    allowMetricsScrape: true
    metricsNamespace: monitoring
```

Apply the change and check the result:

```bash
kubectl apply -f stellarnode.yaml -n <namespace>
kubectl get networkpolicies -n <namespace> -l app.kubernetes.io/managed-by=stellar-operator -o yaml
```

Confirm that the ingress and egress rules match what you intended before you consider the change live.

## Option B: Update a Namespace-Level Policy

Namespace-level policies apply to every pod in the namespace. Change them through Helm values, not by editing the objects:

```yaml
networkIsolation:
  mainnetNamespaces:
    - stellar-mainnet
    - stellar-mainnet-2
```

```bash
helm upgrade stellar-operator ./charts/stellar-operator -f values.yaml
kubectl get networkpolicies -n <namespace> -l stellar.org/policy-type=network-isolation
```

Helm will reconcile any drift. If you `kubectl edit` these objects, the next `helm upgrade` overwrites your change.

## Verify the Change

Run these checks after every update:

```bash
# Validator peer port is still reachable from a same-network pod (expect success)
kubectl run peer-check --image=busybox --rm -it --restart=Never -n <namespace> -- \
  nc -zv <validator-service> 11625

# Cross-network access is still blocked (expect timeout)
kubectl run xnet-check --image=busybox --rm -it --restart=Never -n stellar-testnet -- \
  wget -T3 http://mainnet-horizon.stellar-mainnet.svc.cluster.local:8000
```

Also check that the StellarNode is healthy and that no `NetworkSafetyViolation` event was raised:

```bash
kubectl describe stellarnode <name> -n <namespace> | grep -A5 NetworkSafetyViolation
```

## Rollback

If connectivity breaks after an update:

1. Revert the `spec.networkPolicy` block (or Helm values) to the previous version and re-apply.
2. If the change was made with `kubectl edit`, re-apply the backup from step 2 above:

   ```bash
   kubectl apply -f np-backup-<timestamp>.yaml
   ```

3. Re-run the verification checks.

## Rules of Thumb

- **Change one flow at a time.** Adding an allow rule is safe to roll out; removing one can silently break peers.
- **Never widen `allowCidrs` to `0.0.0.0/0`.** It defeats the default-deny model.
- **Keep namespace labels authoritative.** The `stellar.org/network` label is the trust anchor for these policies; restrict who can change it with RBAC or Gatekeeper.
- **Treat the Helm values file as the source of truth** for namespace-level policies, and commit it to Git so changes are reviewed.
