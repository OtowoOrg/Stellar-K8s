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

## Database initialization for fresh volumes

Fresh persistent volumes require a one-time **database schema initialization**
before the validator container can start for the first time. This step is
commonly referred to as the `new-db` procedure and must be run against an
empty `/opt/stellar/data` directory before `stellar-core run` is invoked.

### When initialization is required

| Scenario | Initialization required? | Notes |
|----------|-------------------------|-------|
| New PVC attached to a validator for the first time | **Yes** | The data directory is empty |
| Restored from a volume snapshot (`snapshotRef.volumeSnapshotName`) | **No** | The snapshot already contains initialized schema |
| Restored from a compressed backup (`snapshotRef.backupUrl`) | **No** | The archive includes the database files |
| PVC reused after a previous validator deletion | **Depends** | If the volume was retained (`retentionPolicy: Retain`) and contains data, initialization is not needed |
| Ledger data manually deleted | **Yes** | A wiped data directory requires reinitialization |

### Procedure: Initialize with an init container

The `stellar-core new-db` command creates the SQLite schema and writes the
necessary file structure under `/opt/stellar/data`. The recommended
approach is to run it as a Kubernetes init container so it completes before
the main validator container starts.

#### Example init container

Add this to your `StellarNode` manifest under `spec.initContainers`:

```yaml
apiVersion: stellar.k8s.io/v1alpha1
kind: StellarNode
metadata:
  name: validator
  namespace: stellar
spec:
  nodeType: Validator
  initContainers:
    - name: init-db
      image: stellar/stellar-core:latest
      command:
        - /usr/bin/stellar-core
        - new-db
        - --conf
        - /config/stellar-core.cfg
      volumeMounts:
        - name: data
          mountPath: /opt/stellar/data
        - name: config
          mountPath: /config
          readOnly: true
      securityContext:
        runAsUser: 10000
        runAsGroup: 10000
        fsGroup: 10000
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
```

The init container:

1. Runs `stellar-core new-db --conf /config/stellar-core.cfg` before the main container.
2. Writes the database schema to `/opt/stellar/data` on the mounted PVC.
3. Exits successfully, allowing the main validator container to start.

#### File ownership

The `stellar-core` process inside the official container image runs as UID
`10000`, GID `10000`. All files and directories under `/opt/stellar/data`
must be owned by that user and group for the process to open them.

The example above sets `runAsUser: 10000`, `runAsGroup: 10000`, and
`fsGroup: 10000` in the init container's `securityContext`. The `fsGroup`
setting ensures the PVC is mounted with group ownership `10000` and
permissions that allow the process to write.

!!! warning "Mismatched ownership causes permission errors"
    If the data directory is populated by a different UID/GID (for example,
    root or a backup-restore script running as a different user), the main
    validator container will fail to open the database with a permission
    error. Always set `fsGroup: 10000` on any container or init container
    that writes to the validator data volume.

### Procedure: Initialize with a one-off Job

If you prefer not to modify the `StellarNode` spec, run a standalone `Job`
before creating the validator:

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: init-validator-db
  namespace: stellar
spec:
  template:
    spec:
      restartPolicy: OnFailure
      containers:
        - name: init
          image: stellar/stellar-core:latest
          command:
            - /usr/bin/stellar-core
            - new-db
            - --conf
            - /config/stellar-core.cfg
          volumeMounts:
            - name: data
              mountPath: /opt/stellar/data
            - name: config
              mountPath: /config
              readOnly: true
          securityContext:
            runAsUser: 10000
            runAsGroup: 10000
            fsGroup: 10000
            allowPrivilegeEscalation: false
      volumes:
        - name: data
          persistentVolumeClaim:
            claimName: validator-data
        - name: config
          configMap:
            name: validator-config
```

Wait for the Job to complete:

```bash
kubectl wait --for=condition=complete --timeout=120s job/init-validator-db -n stellar
```

Then create the `StellarNode` resource. The validator pod will start against
an already-initialized data directory.

### Failure symptom when initialization is skipped

If `stellar-core run` is invoked against an uninitialized data directory,
the process exits with an error similar to:

```
exception 'Could not open SQL ledger state database'
  what: unable to open database file
```

or:

```
Database schema version mismatch
```

See [Troubleshooting: Database schema errors](#) for recovery steps.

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
- [Proactive Disk Scaling](../proactive-disk-scaling.md)
- [PVC Auto Expansion](../pvc-auto-expansion.md)
- [Volume Snapshots](../volume-snapshots.md)
- [Archive Pruning](../archive-pruning.md)
