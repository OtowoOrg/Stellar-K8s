# Storage

How the operator provisions and mounts persistent storage for a `StellarNode`,
and how that relates to the paths you configure on the node itself.

## The data volume

Every node gets exactly one `PersistentVolumeClaim` named `<node>-data`, built
from `spec.storage`. It is attached to the pod as the volume `data`.

| Node type | PVC claim | Volume | Mount path | Access |
| --- | --- | --- | --- | --- |
| Validator | `<node>-data` | `data` | `/opt/stellar/data` | Read-write |
| Horizon | `<node>-data` | `data` | `/data` | Read-write |
| SorobanRpc | `<node>-data` | `data` | `/data` | Read-write |

`/opt/stellar/data` is the path that matters for validator configuration. Any
file the node writes — the SQLite database, BucketList checkpoints, and a
`LOG_FILE_PATH` log if you set one — belongs under it. Everything else in the
container is read-only: the pod sets `readOnlyRootFilesystem: true`, and the
`config` `ConfigMap` volume is mounted read-only at `/config`.

A freshly provisioned validator PVC is empty and must be initialized with
`stellar-core new-db` before the validator starts for the first time. See
[Initialize a fresh validator database](#initialize-a-fresh-validator-database).

## `spec.storage` fields

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `mode` | `PersistentVolume` \| `Local` | `PersistentVolume` | `Local` additionally honours `nodeAffinity` to pin to a storage node |
| `storageClass` | string | `standard` | Passed through as the PVC's `storageClassName` |
| `size` | string | see below | Resize the field to expand; see [Expansion](#expansion) |
| `retentionPolicy` | `Delete` \| `Retain` | `Delete` | `Retain` keeps the PVC when the CR is deleted |
| `annotations` | map | none | Applied to the PVC |
| `nodeAffinity` | object | none | Only meaningful when `mode: Local` |
| `snapshotRef` | object | none | Bootstrap from a snapshot or compressed backup |

Access mode is always `ReadWriteOnce`. A `StellarNode` runs as a single replica
per node, so a shared-filesystem access mode would not buy you anything.

### Sizing

If `spec.storage.size` is empty, the operator falls back to a default derived
from the history mode:

| `historyMode` | Default size |
| --- | --- |
| `Full` | `1500Gi` |
| `Recent` | `100Gi` |

Set `spec.storage.size` explicitly. Relying on the fallback couples your
capacity to an unrelated field, so changing `historyMode` on a node that never
set a size would silently request a different amount of storage.

Sizing must cover the ledger, BucketList checkpoints, and — if you set one — the
`LOG_FILE_PATH` log file. See
[Configuration](index.md#log-output-and-rotation) for why the log file is worth
budgeting for.

## Expansion

To grow a volume, edit `spec.storage.size` and apply. The operator reconciles
the new request onto the existing PVC.

This only works if the `StorageClass` has `allowVolumeExpansion: true`. With the
default `standard` class this is usually set, but many cloud and on-premises
classes ship with it disabled — check before you plan an expansion:

```bash
kubectl get storageclass standard -o jsonpath='{.allowVolumeExpansion}{"\n"}'
```

If it reads `false` or is empty, expansion is rejected by the API server and you
need a different class or a migration. See
[PVC Auto Expansion](../pvc-auto-expansion.md) and
[Proactive Disk Scaling](../proactive-disk-scaling.md).

Filesystem expansion only becomes visible inside the container after the pod
restarts. **The operator does not restart it for you.** The pod template
references the PVC by the stable name `<node>-data`, so changing only
`spec.storage.size` does not alter the pod spec and does not trigger a rollout.
Restart the workload yourself once the PVC reports the new capacity:

```bash
# Validator — runs as a StatefulSet, so pods are <node>-0, <node>-1, ...
kubectl -n <namespace> delete pod <node>-0

# Horizon / SorobanRpc — run as a Deployment
kubectl -n <namespace> rollout restart deployment/<node>
```

Either way the replacement pod comes up on the same PVC, so the expanded
filesystem is already there when it starts.

The workload kind is not configurable — it follows from `nodeType`:

| `nodeType` | Workload |
| --- | --- |
| `Validator` | `StatefulSet` |
| `Horizon` | `Deployment` |
| `SorobanRpc` | `Deployment` |

## Bootstrap from a snapshot

`spec.storage.snapshotRef` lets a new node start from existing data instead of
catching up from genesis. Two mechanisms are supported, and they are mutually
exclusive — set only one of `volumeSnapshotName` or `backupUrl`:

| Field | Mechanism | Behaviour |
| --- | --- | --- |
| `volumeSnapshotName` | CSI `VolumeSnapshot` | Set as the PVC's `dataSource`; volume clone, near-instant, no init container |
| `backupUrl` | Compressed archive in S3 or on a PVC | Injects an init container that downloads and extracts the archive before the node starts |

`snapshotRef.volumeSnapshotName` takes precedence over
`spec.restoreFromSnapshot.volumeSnapshotName` when both are set.

The archive-restore init container is idempotent: it checks whether the data
directory is already populated and exits immediately if it is, so a re-run does
not overwrite live data.

For the surrounding procedure see
[Backup and Disaster Recovery Runbook](../backup-disaster-recovery-runbook.md)
and [Volume Snapshots](../volume-snapshots.md).

## Initialize a fresh validator database

A newly provisioned validator PVC starts empty. Stellar Core does not create
its ledger schema on the first `run`, so initialize it once before the
validator starts:

```bash
stellar-core new-db --conf /config/stellar-core.cfg
```

`--conf` points at the generated `ConfigMap` file mounted at
`/config/stellar-core.cfg`. `new-db` reads `DATABASE` and the bucket paths from
that file and creates the schema and local bucket state for the selected
network.

!!! note "Confirm `DATABASE` and `BUCKET_DIR_PATH` point at the persistent volume"

    The operator mounts the validator PVC at `/opt/stellar/data`, but it does
    not add `DATABASE` or `BUCKET_DIR_PATH` keys to `stellar-core.cfg` for you.
    Set them as root keys in `spec.validatorConfig.quorumSet` (above any table
    header) before initializing:

    ```yaml
    spec:
      validatorConfig:
        quorumSet: |
          DATABASE="sqlite3:///opt/stellar/data/stellar.db"
          BUCKET_DIR_PATH="/opt/stellar/data/buckets"

          [QUORUM_SET]
          THRESHOLD_PERCENT=67
          VALIDATORS=["$self"]
    ```

    If `DATABASE` is omitted, Stellar Core uses its built-in default
    (`sqlite3://:memory:` on v21, or a relative `stellar.db` path in newer
    releases), which is not on the persistent volume. If `BUCKET_DIR_PATH` is
    omitted, it defaults to the relative path `buckets`, which is outside the
    mounted volume and may hit the read-only root filesystem. For an external
    database, set `DATABASE` to that database's connection string instead.

### When to run or skip `new-db`

| Volume state | Action |
| --- | --- |
| Fresh PVC with no Stellar Core data | Run `new-db` once before the first validator start |
| Restored from a `VolumeSnapshot` or `backupUrl` archive | **Skip** — the restored volume already contains an initialized database and buckets |
| Existing validator that has already started or synced | **Skip** — `new-db` resets local state |
| Corrupted database you intend to rebuild | Run only after capturing evidence and a snapshot; follow the [PVC recovery playbook](../operations/pvc-troubleshooting.md) |

`stellar-core new-db` is a reset operation. Never run it against a running
validator, and never run it on a volume restored from a backup unless you have
deliberately decided to discard that restored state.

### Procedure

1. Stop the validator and wait for its pod to disappear. For a new node, set
   `spec.suspended: true` in the `StellarNode` before applying it and wait for
   the PVC to become `Bound`. For an existing node:

   ```bash
   kubectl -n stellar patch stellarnode validator-primary --type=merge \
     -p '{"spec":{"suspended":true}}'
   kubectl -n stellar scale statefulset validator-primary --replicas=0
   kubectl -n stellar wait --for=delete pod/validator-primary-0 --timeout=180s
   ```

2. Confirm the generated `ConfigMap` exists and points storage paths at the PVC:

   ```bash
   kubectl -n stellar get configmap validator-primary-config \
     -o jsonpath='{.data.stellar-core\.cfg}' | grep -E '^(DATABASE|BUCKET_DIR_PATH)='
   ```

3. Apply a one-off pod that mounts the PVC at the same path as the validator
   (`/opt/stellar/data`) and runs with the same UID/GID as the operator's pods.
   Replace the image tag with the node's `spec.version` and adjust the
   namespace, PVC, and `ConfigMap` names:

   ```yaml title="validator-db-init.yaml"
   apiVersion: v1
   kind: Pod
   metadata:
     name: validator-db-init
     namespace: stellar
     labels:
       stellar.org/debug-pod: "true"
   spec:
     restartPolicy: Never
     securityContext:
       runAsNonRoot: true
       runAsUser: 10000
       runAsGroup: 10000
       fsGroup: 10000
       seccompProfile:
         type: RuntimeDefault
     containers:
       - name: db-init
         image: stellar/stellar-core:v21.0.0
         command:
           - /usr/bin/stellar-core
           - new-db
           - --conf
           - /config/stellar-core.cfg
         securityContext:
           allowPrivilegeEscalation: false
           readOnlyRootFilesystem: true
           capabilities:
             drop:
               - ALL
         volumeMounts:
           - name: data
             mountPath: /opt/stellar/data
           - name: config
             mountPath: /config
             readOnly: true
     volumes:
       - name: data
         persistentVolumeClaim:
           claimName: validator-primary-data
       - name: config
         configMap:
           name: validator-primary-config
   ```

4. Run the initialization and wait for the pod to complete:

   ```bash
   kubectl apply -f validator-db-init.yaml
   kubectl -n stellar wait \
     --for=jsonpath='{.status.phase}'=Succeeded \
     pod/validator-db-init --timeout=10m
   kubectl -n stellar logs validator-db-init
   kubectl -n stellar delete pod validator-db-init
   ```

5. Resume the validator. The operator scales the StatefulSet back up and
   `stellar-core` starts against the initialized database:

   ```bash
   kubectl -n stellar patch stellarnode validator-primary --type=merge \
     -p '{"spec":{"suspended":false}}'
   ```

### File ownership

The operator runs every validator container as UID/GID `10000:10000` with
`fsGroup: 10000` and a read-only root filesystem. The data directory and the
files `new-db` creates must therefore be owned by, or writable by, `10000:10000`.

The one-off pod above uses the same security context, so files it creates are
owned by `10000:10000`. Fresh dynamically provisioned volumes normally get this
ownership from `fsGroup`, but static, local, or pre-populated PVs may arrive as
`root:root` or another UID. In that case `new-db` fails with a permission error.
Correct the volume ownership from a privileged maintenance pod before retrying,
for example `chown -R 10000:10000 /mnt/stellar-data`, or provision the PV
directory with ownership `10000:10000`.

Inside the mounted data directory, verify:

```bash
stat -c '%u:%g %a %n' /opt/stellar/data
```

The UID and GID must both be `10000` and the owner must have write permission.

### If initialization is skipped

A validator started against an empty, uninitialized PVC exits during startup
and enters `CrashLoopBackOff` with a missing or invalid database schema error.
See
[Common Issues — Issue 16: Validator Fails to Start on Uninitialized Database](../troubleshooting/common-issues.md#issue-16-validator-fails-to-start-on-uninitialized-database)
for the symptom and diagnosis.

## Interaction with node configuration

Two consequences follow from the single-volume layout, both covered in more
detail in [Configuration](index.md):

- **Only `/opt/stellar/data` is writable and persistent.** A `LOG_FILE_PATH` or
  `BUCKET_DIR_PATH` pointing elsewhere either fails to open (read-only root
  filesystem) or lands in a container filesystem that is discarded when the pod
  is replaced.
- **Node state and log files share one allocation.** Anything written under
  `/opt/stellar/data` draws on the same `spec.storage.size` as the ledger.

## Related

- [Configuration](index.md) — generated ConfigMap keys, `LOG_FILE_PATH`, `BUCKET_DIR_PATH`
- [CRD Reference](crd-reference.md) — every `StellarNode` field
- [Common Issues](../troubleshooting/common-issues.md) — uninitialized-database symptom and other troubleshooting
- [PVC Corruption Recovery](../operations/pvc-troubleshooting.md)
- [Proactive Disk Scaling](../proactive-disk-scaling.md)
- [PVC Auto Expansion](../pvc-auto-expansion.md)
- [Volume Snapshots](../volume-snapshots.md)
- [Archive Pruning](../archive-pruning.md)
