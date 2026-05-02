# Session 20 — Storage

> **Related Sessions:** Session 14 (pod lifecycle — resource requests), Session 16 (StatefulSet volumeClaimTemplates)

---

## Storage Overview

Containers have an ephemeral filesystem — data is lost when the container restarts. Kubernetes provides volume abstractions to persist data beyond the container lifecycle.

**Key Concepts:**
- Volumes — directory accessible to containers in a Pod
- Persistent Volumes (PV) — cluster-level storage resource
- Persistent Volume Claims (PVC) — user's request for storage
- StorageClass — defines how storage is dynamically provisioned

---

## PV / PVC Relationship

- **PersistentVolume (PV)** — a piece of storage provisioned by an admin or dynamically via StorageClass
- **PersistentVolumeClaim (PVC)** — a request for storage by a user/pod
- PVC binds to a PV that satisfies its requirements (size, access mode, StorageClass)
- Pods reference PVCs, not PVs directly

**Analogy:** Think of a hotel. The room is the PV (the physical resource), the reservation is the PVC (your claim on it), and the hotel category (standard/suite) is the StorageClass — it defines what kind of room you get and how it is provisioned.

---

## Storage Lifecycle

```
┌──────────────┐     ┌──────────────┐     ┌──────────────┐     ┌──────────────┐
│ StorageClass │────►│ PVC created  │────►│  PV bound    │────►│ Pod mounts   │
│ (template)   │     │ (request)    │     │ (provisioned)│     │ (uses volume)│
└──────────────┘     └──────────────┘     └──────────────┘     └──────────────┘
```

**Provisioning:**
- **Static** — admin pre-creates PVs, PVCs bind to matching PVs
- **Dynamic** — PVC references a StorageClass, PV is created automatically

**Binding:**
- PVC binds to a PV that matches its requirements
- One-to-one binding — a PV can only be bound to one PVC

**Using:**
- Pod mounts the PVC as a volume

**Reclaiming:**
- What happens to the PV when the PVC is deleted
  - **Retain** — PV is kept, data preserved (manual cleanup)
  - **Delete** — PV and underlying storage are deleted

---

## Dynamic Provisioning with StorageClass

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: fast-ssd
provisioner: pd.csi.storage.gke.io    # GKE
parameters:
  type: pd-ssd
reclaimPolicy: Delete
allowVolumeExpansion: true
volumeBindingMode: WaitForFirstConsumer
```

**Volume Binding Modes:**
- `Immediate` — PV provisioned immediately when PVC is created
- `WaitForFirstConsumer` — PV provisioned only when a Pod using the PVC is scheduled (preferred — respects topology)

---

## PVC YAML Example

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: app-data
  namespace: default
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: fast-ssd
  resources:
    requests:
      storage: 10Gi
```

Once created, Kubernetes will look for a PV (or dynamically provision one) that satisfies the request. The PVC moves from `Pending` to `Bound` when a matching PV is found.

---

## Mounting a PVC in a Pod

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: app
spec:
  containers:
    - name: app
      image: nginx:stable
      volumeMounts:
        - name: data
          mountPath: /usr/share/nginx/html
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: app-data   # references the PVC above
```

The container reads and writes to `/usr/share/nginx/html`, which is backed by the persistent volume. Data survives container restarts.

---

## Access Modes

| Mode | Abbreviation | Description |
|------|-------------|-------------|
| ReadWriteOnce | RWO | Mounted read-write by a single node |
| ReadOnlyMany | ROX | Mounted read-only by many nodes |
| ReadWriteMany | RWX | Mounted read-write by many nodes |
| ReadWriteOncePod | RWOP | Mounted read-write by a single pod |

**Cloud Support:**
- Cloud environments typically support RWO and ROX
- RWX requires specific storage backends (NFS, Filestore, EFS, Azure Files)

---

## Cloud Provider Storage

| Provider | Block Storage | File Storage |
|----------|--------------|--------------|
| **GCP** | GCE Persistent Disk (pd-standard, pd-ssd) | Filestore (NFS) |
| **AWS** | EBS (gp3, io2) | EFS (NFS) |
| **Azure** | Azure Disk (Standard, Premium SSD) | Azure Files (SMB/NFS) |

---

## Volume Expansion, Snapshots & Cloning

**Volume Expansion:**
- StorageClass must have `allowVolumeExpansion: true`
- Edit PVC to increase `spec.resources.requests.storage`
- File system expansion may require pod restart

**Volume Snapshots:**
- Create point-in-time copies of PVs
- VolumeSnapshot, VolumeSnapshotClass, VolumeSnapshotContent CRDs
- Requires CSI driver support

```yaml
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: app-data-snapshot
spec:
  volumeSnapshotClassName: csi-pd-vsc   # VolumeSnapshotClass from your CSI driver
  source:
    persistentVolumeClaimName: app-data
```

**Volume Cloning:**
- Create a new PVC from an existing PVC
- `dataSource` field in the new PVC references the source PVC

---

## StatefulSet + PVC Patterns

- StatefulSets use `volumeClaimTemplates` — each pod gets its own PVC
- PVCs are named: `<template-name>-<statefulset-name>-<ordinal>`
- When a StatefulSet pod is deleted and recreated, it reattaches to the same PVC
- PVCs are NOT deleted when the StatefulSet is scaled down (data is preserved)
- Manual cleanup required: `kubectl delete pvc <name>`

---

## Ephemeral Volumes

Not every volume needs to outlive the pod. Kubernetes provides several ephemeral volume types for scratch data, configuration injection, and inter-container communication.

**`emptyDir`** — created when a pod is assigned to a node, deleted when the pod is removed:
- Shared data between init containers and app containers (e.g., init container downloads assets, app container serves them)
- Scratch space for sorting, processing, or caching
- `medium: ""` (default) — backed by the node's disk
- `medium: "Memory"` — backed by tmpfs (RAM); fast but counts against the container's memory limit

**`configMap` and `secret` as volume types:**
- Mount a ConfigMap or Secret as files inside the pod
- Updates to the ConfigMap/Secret propagate to the mounted files (eventually, not instantly)
- See **Session 15** for detailed coverage of ConfigMaps and Secrets

**`projected` volumes** — combine multiple sources into a single mount point:
- Sources: `configMap`, `secret`, `downwardAPI`, `serviceAccountToken`
- Useful when a single directory needs files from several origins (e.g., app config + TLS cert + pod metadata)
- Every pod already uses a projected volume — the service account token mounted at `/var/run/secrets/kubernetes.io/serviceaccount`

---

## CSI (Container Storage Interface)

CSI is a standard interface between Kubernetes and storage providers — the same idea as CNI for networking. Before CSI, storage drivers were compiled into the Kubernetes binary ("in-tree"); CSI moves them out-of-tree so vendors can release independently.

**How CSI drivers work:**
- **Node plugin** — a DaemonSet running on every node; handles mounting/unmounting volumes on the local node
- **Controller plugin** — a Deployment (typically 1-2 replicas); handles provisioning, snapshotting, and attaching volumes at the cluster level
- Both components register with the kubelet and the Kubernetes API via the CSI socket

**Listing installed CSI drivers:**
```bash
kubectl get csidrivers
```

**Common CSI drivers:**

| Driver | Provisioner Name | Platform |
|--------|-----------------|----------|
| GCE Persistent Disk | `pd.csi.storage.gke.io` | GKE |
| EBS CSI | `ebs.csi.aws.com` | EKS |
| Azure Disk CSI | `disk.csi.azure.com` | AKS |
| Longhorn | `driver.longhorn.io` | Any (self-managed) |
| Rook-Ceph | `rook-ceph.rbd.csi.ceph.com` | Any (self-managed) |

**Connection to StorageClass:** the `provisioner` field in a StorageClass names the CSI driver that will handle volume creation. When you write `provisioner: pd.csi.storage.gke.io`, Kubernetes delegates all storage operations to the GCE PD CSI driver.

---

## Common Pitfalls

| Pitfall | Symptom | Fix |
|---------|---------|-----|
| PVC stuck in Pending — no matching PV or StorageClass | PVC stays in `Pending` state indefinitely | Run `kubectl describe pvc <name>` and check events; verify the StorageClass exists (`kubectl get sc`) and matches the PVC's `storageClassName` |
| Cross-zone volume attachment failure | Pod fails to start with `Multi-Attach error` or attachment timeout; PV is in zone-a but pod scheduled in zone-b | Set `volumeBindingMode: WaitForFirstConsumer` on the StorageClass so the PV is provisioned in the same zone as the pod |
| StatefulSet PVC orphans accumulating cost | After scaling down a StatefulSet, unused PVCs and their underlying disks remain and incur charges | Manually delete orphaned PVCs, or use `persistentVolumeClaimRetentionPolicy` (stable in v1.27+) to automate cleanup on scale-down or deletion |
| Trying to use RWX with block storage (GCE PD, EBS) | PVC creation or pod mount fails because the driver does not support `ReadWriteMany` | Use a file-based backend for RWX: Filestore (GKE), EFS (EKS), or Azure Files (AKS) |
| Volume expansion requires pod restart | PVC `spec.resources.requests.storage` is updated but the pod still sees the old size | Restart the pod so the kubelet performs the filesystem resize on mount; some CSI drivers support online expansion without a restart — check driver documentation |

---

## Troubleshooting Storage

**Key diagnostic commands:**
```bash
# Inspect PVC events (most useful starting point)
kubectl describe pvc <name>

# List all PVs and their status / bound PVC
kubectl get pv

# Filter events for provisioning failures
kubectl get events --field-selector reason=ProvisioningFailed
```

**Check CSI driver pod logs** when provisioning or attachment fails:
```bash
kubectl logs -n kube-system -l app=csi-driver --tail=50
```
Adjust the label selector to match your driver (e.g., `app.kubernetes.io/name=gcp-compute-persistent-disk-csi-driver` on GKE).

**Cross-reference:** See **Session 22** for the general Kubernetes troubleshooting methodology — the same describe-events-logs pattern applies to storage debugging.

---

## Key Takeaways

- Pods should not rely on local container storage for anything that must survive a restart — use PVCs
- StorageClass is the template; PVC is the request; PV is the fulfillment
- Use `WaitForFirstConsumer` binding mode in multi-zone clusters to avoid cross-zone volume attachment errors
- The `Recycle` reclaim policy was removed entirely in Kubernetes v1.11 — only `Retain` and `Delete` are valid
- RWX access requires a file-based backend (NFS, Filestore, EFS, Azure Files) — block storage (EBS, GCE PD, Azure Disk) is RWO only
- VolumeSnapshots require a CSI driver and the snapshot CRDs to be installed separately
- StatefulSet PVCs outlive their pods by design — delete them explicitly when no longer needed

---

## Review Questions

### Beginner

1. What is the difference between a PersistentVolume (PV) and a PersistentVolumeClaim (PVC)? Which one does a Pod reference directly?
2. What does a StorageClass define, and how does it relate to dynamic provisioning?
3. What is the difference between the `Retain` and `Delete` reclaim policies, and when would you choose each?
4. Which access mode would you use if you need multiple pods across different nodes to read and write to the same volume simultaneously?
5. Why is `WaitForFirstConsumer` the preferred volume binding mode in multi-zone clusters?

### Intermediate

1. A StatefulSet named `db` has 3 replicas and uses a `volumeClaimTemplate` named `data`. You scale the StatefulSet down to 1 replica. What happens to the PVCs for the two removed pods, and what action must you take if you want to fully clean up the storage?
2. A developer asks you to expand a PVC from 10Gi to 50Gi. Walk through what conditions must be true for this to succeed and what steps are involved, including any potential impact on a running Pod.
