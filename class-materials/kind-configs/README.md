# Kind Cluster Configurations for Local Labs

These configurations let you run the Kubernetes labs (11-30) locally using [Kind](https://kind.sigs.k8s.io/) (Kubernetes IN Docker) — no GKE access or cloud costs required.

---

## Prerequisites

- Docker Desktop running
- `kind` installed: `brew install kind` (macOS) or see [kind.sigs.k8s.io](https://kind.sigs.k8s.io/docs/user/quick-start/#installation)
- `kubectl` installed: `brew install kubectl`
- `helm` installed: `brew install helm`
- At least **8 GB RAM** allocated to Docker (16 GB recommended for full stack)

---

## Cluster Tiers

We provide two cluster configurations based on how many labs you want to run:

### Tier 1: Basic Cluster (Labs 11-16, 20-24)

A lightweight 3-node cluster for core Kubernetes concepts. No add-ons needed.

```bash
kind create cluster --config kind-basic.yaml --name k8s-lab
```

**What you get:** 1 control plane + 2 workers, Metrics Server, local-path storage, `standard` StorageClass.

**Labs supported:** 11 (Architecture), 12 (kubectl), 13 (API Objects), 14 (Pod Lifecycle), 15 (ConfigMaps), 16 (Controllers), 20 (Storage), 21 (RBAC), 22 (Troubleshooting), 23 (Scaling), 24 (Helm).

---

### Tier 2: Full Stack Cluster (Labs 11-28, 30)

A 3-node cluster with all platform add-ons installed via the setup script.

```bash
# 1. Create the cluster
kind create cluster --config kind-full.yaml --name k8s-lab-full

# 2. Install all add-ons
./setup-addons.sh
```

**What you get:** Everything in Tier 1 plus Calico (NetworkPolicy), MetalLB (LoadBalancer), Istio (service mesh + Gateway API), cert-manager, kube-prometheus-stack + Loki, ArgoCD, Kyverno, and Velero.

**Labs supported:** All labs 11-28 and 30 (Day 2 Ops — Velero, PDB, kubent parts).

---

## Lab Compatibility Notes

| Lab | Kind Support | Notes |
|-----|-------------|-------|
| 11-16 | Full | No modifications needed |
| 17 | Full | Requires Calico CNI (installed by `setup-addons.sh`) |
| 18 | Full | Uses Istio Gateway instead of GKE Gateway controller |
| 19 | Partial | cert-manager works; Cloud DNS solver replaced with self-signed ClusterIssuer |
| 20 | Full | Uses `standard` StorageClass (local-path on Kind vs GCE PD on GKE) |
| 21-22 | Full | No modifications needed |
| 23 | Partial | HPA works; topology spread limited (simulated zones via node labels) |
| 24 | Full | No modifications needed |
| 25 | Full | Prometheus + Grafana + Loki installed by setup script |
| 26 | Full | ArgoCD installed by setup script |
| 27 | Full | Istio + Bookinfo installed by setup script |
| 28 | Full | Kyverno installed by setup script |
| 29 | Not applicable | Cloud Build is a GCP service — see lab for local alternatives |
| 30 | Partial | Velero backup/restore works with MinIO; cluster upgrade section is GKE-specific |

---

## Managing Your Cluster

```bash
# List clusters
kind get clusters

# Get kubeconfig
kind get kubeconfig --name k8s-lab > ~/.kube/kind-config
export KUBECONFIG=~/.kube/kind-config

# Delete cluster when done (frees all resources)
kind delete cluster --name k8s-lab

# Load a local Docker image into Kind (skip registry push)
kind load docker-image myapp:latest --name k8s-lab
```

---

## Troubleshooting

**Pods stuck in Pending (insufficient resources):**
Increase Docker Desktop memory allocation (Settings > Resources > Memory). 8 GB minimum, 16 GB recommended for the full stack.

**LoadBalancer services stuck in `<pending>`:**
MetalLB must be installed. Run `./setup-addons.sh` or install manually. Check the MetalLB IP pool matches your Kind network: `docker network inspect kind | grep Subnet`.

**Storage PVCs stuck in Pending:**
The `standard` StorageClass should exist by default on Kind. Verify: `kubectl get sc`. If missing, the setup script installs the local-path-provisioner.

**Metrics Server not working (HPA shows `<unknown>`):**
The Kind configs include Metrics Server patches. If it's still not working: `kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml` and add `--kubelet-insecure-tls` to the container args.
