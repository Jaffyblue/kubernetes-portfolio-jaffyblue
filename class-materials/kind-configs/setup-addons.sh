#!/usr/bin/env bash
# ============================================================
# Kind Full Stack Add-on Installer
#
# Installs all platform add-ons needed for Kubernetes labs 11-28, 30.
# Run this AFTER creating the cluster with kind-full.yaml.
#
# Usage:
#   kind create cluster --config kind-full.yaml --name k8s-lab-full
#   ./setup-addons.sh
#
# Requirements:
#   - kind cluster running (kubectl context set)
#   - helm v3 installed
#   - kubectl installed
#   - Internet access (for pulling charts and images)
# ============================================================

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log()  { echo -e "${GREEN}[+]${NC} $*"; }
warn() { echo -e "${YELLOW}[!]${NC} $*"; }
err()  { echo -e "${RED}[x]${NC} $*"; exit 1; }

# ---- Pre-flight checks ----
command -v kubectl >/dev/null 2>&1 || err "kubectl not found. Install: brew install kubectl"
command -v helm >/dev/null 2>&1    || err "helm not found. Install: brew install helm"
command -v kind >/dev/null 2>&1    || err "kind not found. Install: brew install kind"

kubectl cluster-info >/dev/null 2>&1 || err "No cluster reachable. Create one first: kind create cluster --config kind-full.yaml --name k8s-lab-full"

log "Starting add-on installation for Kind cluster..."
echo ""

# ---- Add Helm Repositories ----
log "Adding Helm repositories..."
helm repo add calico https://docs.tigera.io/calico/charts 2>/dev/null || true
helm repo add metallb https://metallb.github.io/metallb 2>/dev/null || true
helm repo add istio https://istio-release.storage.googleapis.com/charts 2>/dev/null || true
helm repo add jetstack https://charts.jetstack.io 2>/dev/null || true
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>/dev/null || true
helm repo add grafana https://grafana.github.io/helm-charts 2>/dev/null || true
helm repo add kyverno https://kyverno.github.io/kyverno 2>/dev/null || true
helm repo add vmware-tanzu https://vmware-tanzu.github.io/helm-charts 2>/dev/null || true
helm repo update

# ============================================================
# 1. CALICO CNI — NetworkPolicy support (Lab 17)
# ============================================================
log "Installing Calico CNI (for NetworkPolicy support)..."
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.28.0/manifests/calico.yaml

log "Waiting for Calico pods to be ready..."
kubectl wait --for=condition=Ready pods -l k8s-app=calico-node -n kube-system --timeout=120s 2>/dev/null || warn "Calico pods not ready yet — they may take a few minutes"

# ============================================================
# 2. METRICS SERVER — HPA support (Lab 23)
# ============================================================
log "Installing Metrics Server..."
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# Patch Metrics Server for Kind (needs --kubelet-insecure-tls)
kubectl patch deployment metrics-server -n kube-system \
  --type='json' \
  -p='[{"op": "add", "path": "/spec/template/spec/containers/0/args/-", "value": "--kubelet-insecure-tls"}]' 2>/dev/null || true

# ============================================================
# 3. METALLB — LoadBalancer support (Labs 18, 19)
# ============================================================
log "Installing MetalLB (for LoadBalancer services)..."
helm install metallb metallb/metallb \
  --namespace metallb-system \
  --create-namespace \
  --wait --timeout 120s

# Determine Kind Docker network subnet for MetalLB IP pool
KIND_SUBNET=$(docker network inspect kind -f '{{(index .IPAM.Config 0).Subnet}}' 2>/dev/null || echo "172.18.0.0/16")
# Use the last /24 of the subnet for MetalLB
IFS='.' read -r a b c d <<< "${KIND_SUBNET%%/*}"
METALLB_START="${a}.${b}.255.200"
METALLB_END="${a}.${b}.255.250"

log "Configuring MetalLB IP pool: ${METALLB_START} - ${METALLB_END}"
kubectl apply -f - <<EOF
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: kind-pool
  namespace: metallb-system
spec:
  addresses:
    - ${METALLB_START}-${METALLB_END}
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: kind-l2
  namespace: metallb-system
EOF

# ============================================================
# 4. ISTIO — Service mesh + Gateway API (Labs 18, 27)
# ============================================================
log "Installing Istio (base + istiod + gateway)..."

helm install istio-base istio/base \
  --namespace istio-system \
  --create-namespace \
  --wait --timeout 120s

helm install istiod istio/istiod \
  --namespace istio-system \
  --set pilot.resources.requests.cpu=100m \
  --set pilot.resources.requests.memory=256Mi \
  --wait --timeout 120s

helm install istio-ingress istio/gateway \
  --namespace istio-system \
  --set service.type=LoadBalancer \
  --wait --timeout 120s

# Install Gateway API CRDs
log "Installing Gateway API CRDs..."
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.0/standard-install.yaml 2>/dev/null || true

# Deploy Bookinfo sample app for Lab 27
log "Deploying Bookinfo sample app (Lab 27)..."
kubectl create namespace bookinfo 2>/dev/null || true
kubectl label namespace bookinfo istio-injection=enabled --overwrite
kubectl apply -n bookinfo -f https://raw.githubusercontent.com/istio/istio/release-1.23/samples/bookinfo/platform/kube/bookinfo.yaml

# ============================================================
# 5. CERT-MANAGER — TLS automation (Lab 19)
# ============================================================
log "Installing cert-manager..."
helm install cert-manager jetstack/cert-manager \
  --namespace cert-manager \
  --create-namespace \
  --set crds.enabled=true \
  --set resources.requests.cpu=50m \
  --set resources.requests.memory=64Mi \
  --wait --timeout 120s

# Create a self-signed ClusterIssuer (replaces Let's Encrypt for local labs)
log "Creating self-signed ClusterIssuer (local alternative to Let's Encrypt)..."
kubectl apply -f - <<EOF
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: selfsigned-issuer
spec:
  selfSigned: {}
---
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-staging
spec:
  # On Kind, we use self-signed certs since there's no public DNS
  # Lab 19 references letsencrypt-staging — this alias lets the lab
  # YAML work without modification
  selfSigned: {}
EOF

# ============================================================
# 6. KUBE-PROMETHEUS-STACK + LOKI — Observability (Lab 25)
# ============================================================
log "Installing kube-prometheus-stack (Prometheus + Grafana + Alertmanager)..."
helm install prometheus-monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  --set prometheus.prometheusSpec.serviceMonitorSelectorNilUsesHelmValues=false \
  --set prometheus.prometheusSpec.podMonitorSelectorNilUsesHelmValues=false \
  --set grafana.service.type=NodePort \
  --set grafana.service.nodePort=31000 \
  --set grafana.resources.requests.cpu=50m \
  --set grafana.resources.requests.memory=128Mi \
  --set prometheus.prometheusSpec.resources.requests.cpu=100m \
  --set prometheus.prometheusSpec.resources.requests.memory=256Mi \
  --wait --timeout 300s

log "Installing Loki (log aggregation)..."
helm install loki grafana/loki-stack \
  --namespace monitoring \
  --set loki.resources.requests.cpu=50m \
  --set loki.resources.requests.memory=128Mi \
  --set promtail.resources.requests.cpu=50m \
  --set promtail.resources.requests.memory=64Mi \
  --wait --timeout 120s

# ============================================================
# 7. ARGOCD — GitOps (Lab 26)
# ============================================================
log "Installing ArgoCD..."
kubectl create namespace argocd 2>/dev/null || true
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# Patch ArgoCD server to use NodePort for easy access
kubectl patch svc argocd-server -n argocd \
  --type='json' \
  -p='[{"op": "replace", "path": "/spec/type", "value": "NodePort"},{"op": "replace", "path": "/spec/ports/0/nodePort", "value": 31001}]' 2>/dev/null || true

# ============================================================
# 8. KYVERNO — Policy engine (Lab 28)
# ============================================================
log "Installing Kyverno..."
helm install kyverno kyverno/kyverno \
  --namespace kyverno \
  --create-namespace \
  --set resources.requests.cpu=100m \
  --set resources.requests.memory=128Mi \
  --wait --timeout 120s

# ============================================================
# 9. VELERO + MINIO — Backup/Restore (Lab 30)
# ============================================================
log "Installing MinIO (S3-compatible storage for Velero backups)..."
kubectl create namespace velero 2>/dev/null || true
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: minio
  namespace: velero
spec:
  replicas: 1
  selector:
    matchLabels:
      app: minio
  template:
    metadata:
      labels:
        app: minio
    spec:
      containers:
        - name: minio
          image: minio/minio:latest
          args: ["server", "/data", "--console-address", ":9001"]
          env:
            - name: MINIO_ROOT_USER
              value: "minioadmin"
            - name: MINIO_ROOT_PASSWORD
              value: "minioadmin"
          ports:
            - containerPort: 9000
            - containerPort: 9001
          resources:
            requests:
              cpu: 50m
              memory: 128Mi
          volumeMounts:
            - name: data
              mountPath: /data
      volumes:
        - name: data
          emptyDir: {}
---
apiVersion: v1
kind: Service
metadata:
  name: minio
  namespace: velero
spec:
  selector:
    app: minio
  ports:
    - name: api
      port: 9000
    - name: console
      port: 9001
EOF

log "Waiting for MinIO to be ready..."
kubectl wait --for=condition=Ready pods -l app=minio -n velero --timeout=60s 2>/dev/null || warn "MinIO not ready yet"

# Create Velero credentials secret
kubectl create secret generic cloud-credentials \
  --namespace velero \
  --from-literal=cloud="[default]
aws_access_key_id=minioadmin
aws_secret_access_key=minioadmin" 2>/dev/null || true

log "Installing Velero..."
helm install velero vmware-tanzu/velero \
  --namespace velero \
  --set configuration.backupStorageLocation[0].name=default \
  --set configuration.backupStorageLocation[0].provider=aws \
  --set configuration.backupStorageLocation[0].bucket=velero \
  --set configuration.backupStorageLocation[0].config.region=minio \
  --set configuration.backupStorageLocation[0].config.s3ForcePathStyle=true \
  --set "configuration.backupStorageLocation[0].config.s3Url=http://minio.velero.svc:9000" \
  --set configuration.volumeSnapshotLocation[0].name=default \
  --set configuration.volumeSnapshotLocation[0].provider=aws \
  --set configuration.volumeSnapshotLocation[0].config.region=minio \
  --set credentials.existingSecret=cloud-credentials \
  --set snapshotsEnabled=false \
  --set initContainers[0].name=velero-plugin-for-aws \
  --set initContainers[0].image=velero/velero-plugin-for-aws:v1.10.0 \
  --set initContainers[0].volumeMounts[0].mountPath=/target \
  --set initContainers[0].volumeMounts[0].name=plugins \
  --wait --timeout 120s 2>/dev/null || warn "Velero install may need manual bucket creation"

# Create the Velero backup bucket in MinIO
log "Creating Velero bucket in MinIO..."
kubectl run minio-mc --rm -i --restart=Never --namespace velero \
  --image=minio/mc:latest -- \
  sh -c "mc alias set myminio http://minio.velero.svc:9000 minioadmin minioadmin && mc mb myminio/velero --ignore-existing" 2>/dev/null || warn "Bucket creation may need retry"

# ============================================================
# Summary
# ============================================================
echo ""
echo "============================================================"
log "All add-ons installed!"
echo "============================================================"
echo ""
echo "  Access points (via NodePort):"
echo "    Grafana:  http://localhost:31000  (admin / prom-operator)"
echo "    ArgoCD:   http://localhost:31001"
echo ""
echo "  ArgoCD admin password:"
echo "    kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d && echo"
echo ""
echo "  Verify add-ons:"
echo "    kubectl get pods -A | grep -E '(calico|metallb|istio|cert-manager|monitoring|argocd|kyverno|velero)'"
echo ""
echo "  Labs ready: 11-28, 30"
echo "  Lab 29 (CI/CD) requires GCP Cloud Build — run separately"
echo "============================================================"
