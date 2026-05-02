# Session 12 — Connecting to a Cluster & kubectl Essentials

---

## Kubectl - Kubernetes CLI

> kubectl is to the Kubernetes API server what a TV remote is to a TV — you send commands, and the TV's internal systems act on them.

- Communicates with the Cluster Control Plane API Server
- Links:
  - https://kubernetes.io/docs/reference/generated/kubectl/kubectl-commands
  - https://kubernetes.io/docs/reference/kubectl/

**Syntax:**
```
kubectl [command] [TYPE] [NAME] [flags]
```
- Command = create, get, describe, delete, etc.
- Type = API Resource/Object e.g., Pods, Deployments, etc.
- Name = Name of API Resource
- Flags = Specifies optional flags

**Config Location (default):** `$HOME/.kube` or `~/.kube`

**Setup Default Editor:**
```bash
export KUBE_EDITOR='code --wait'
```

---

## Connecting to Managed Clusters

```bash
# GKE
gcloud container clusters get-credentials CLUSTER_NAME --zone ZONE --project PROJECT_ID

# EKS
aws eks update-kubeconfig --name CLUSTER_NAME --region REGION

# AKS
az aks get-credentials --resource-group RG_NAME --name CLUSTER_NAME
```

**kubeconfig Structure:**

> Think of kubeconfig as a contact book: 'Clusters' are addresses, 'Users' are ID cards, and a 'Context' is a named entry that says 'go to this address as this person.'

- **Clusters** — API server endpoints and CA certificates
- **Users** — authentication credentials (tokens, certs, exec plugins)
- **Contexts** — a cluster + user + namespace combination
- **Current-context** — the active context

```bash
kubectl config get-contexts          # list all contexts
kubectl config use-context <name>    # switch context
kubectl config current-context       # show active context
```

---

## Kubectl - How It Works

- Performs client-side validation
- Generates a JSON format API request and sends it to the API Server
- API Server provides a response
- API request includes authentication information, which gets validated by the API Server
- Performs CRUD operations on API Server resources/objects

**API Request Flow:**

```
kubectl apply -f deployment.yaml
       │
       ▼  (1) Client-side validation
       ▼  (2) Read ~/.kube/config → find current-context
       ▼  (3) HTTPS request with auth token
       │
  ┌────▼─────────────┐
  │   API Server     │
  │                  │
  │  (4) Authn       │
  │  (5) Authz       │
  │  (6) Admission   │
  │  (7) Persist     │
  └──────────────────┘
       │
       ▼  Response back to kubectl
```

---

## Kubectl - Essential Commands

**Read Operations:**
```bash
kubectl get pods                          # list pods
kubectl get pods -o wide                  # with IP and node info
kubectl get pods -o yaml                  # full YAML output
kubectl get pods -o json                  # full JSON output
kubectl get pods -o jsonpath='{.items[*].metadata.name}'  # extract fields
kubectl describe pod <name>              # detailed info + events
kubectl logs <pod> -c <container>        # container logs
kubectl logs <pod> --previous            # logs from crashed container
```

**Write Operations:**
```bash
kubectl apply -f manifest.yaml           # declarative create/update
kubectl create deployment nginx --image=nginx  # imperative create
kubectl delete pod <name>                # delete resource
kubectl edit deployment <name>           # edit live resource
```

**Debug Operations:**
```bash
kubectl exec -it <pod> -- /bin/sh        # shell into container
kubectl port-forward svc/<name> 8080:80  # local port forward
kubectl top pods                         # resource usage (requires metrics-server)
```

> **Note on `--` in `kubectl exec`:** The `--` separates kubectl flags from the command passed to the container. Without it, kubectl might try to interpret container command flags as its own.

> **Note on `kubectl top`:** This command requires the **metrics-server** add-on to be installed in the cluster. On managed clusters (GKE, EKS, AKS) it is often pre-installed; on self-managed clusters you must deploy it separately.

---

## Imperative vs Declarative

**Imperative** — tell Kubernetes what to do step by step:
```bash
kubectl create deployment nginx --image=nginx
kubectl scale deployment nginx --replicas=3
kubectl expose deployment nginx --port=80
```

**Declarative** — tell Kubernetes the desired end state:
```bash
kubectl apply -f deployment.yaml
```
- Preferred for production — version-controlled, repeatable, auditable
- `kubectl apply` tracks changes via `last-applied-configuration` annotation

---

## API Discovery

```bash
kubectl api-resources              # list all resource types
kubectl api-resources --namespaced # only namespaced resources
kubectl api-versions               # list all API versions
kubectl explain pod                # documentation for a resource
kubectl explain pod.spec.containers  # drill into nested fields
kubectl explain pod --recursive    # full field tree
```

**Dry Run (client-side validation):**
```bash
kubectl apply -f manifest.yaml --dry-run=client -o yaml
```
- Validates manifest without sending to API server
- Useful for generating YAML templates from imperative commands

**Generate YAML from imperative commands without creating resources:**
```bash
# Generate a Deployment YAML without creating it
kubectl create deployment nginx --image=nginx --dry-run=client -o yaml > deployment.yaml
```

---

## Shell Productivity Tools

**Context & Namespace Switching:**

`kubectx` and `kubens` let you switch clusters and namespaces without typing full `kubectl config` commands.

```bash
# Install (macOS)
brew install kubectx

# Install via krew (cross-platform)
kubectl krew install ctx
kubectl krew install ns

# Usage
kubectx staging-cluster        # switch context
kubectx -                      # switch to previous context
kubens kube-system             # switch namespace
kubens -                       # switch to previous namespace
```

**Shell Autocompletion:**

```bash
# Bash — add to ~/.bashrc
source <(kubectl completion bash)
echo 'source <(kubectl completion bash)' >> ~/.bashrc

# Zsh — add to ~/.zshrc
source <(kubectl completion zsh)
echo 'source <(kubectl completion zsh)' >> ~/.zshrc
```

**Common Aliases:**

```bash
alias k=kubectl
alias kgp='kubectl get pods'
alias kgd='kubectl get deployments'
alias kgs='kubectl get svc'
alias kns='kubectl config set-context --current --namespace'
alias kdp='kubectl describe pod'
complete -o default -F __start_kubectl k   # enable completion for alias
```

**Colorized Output:**

`kubecolor` wraps kubectl and adds color highlighting to output, making it easier to scan large result sets. Install with `brew install kubecolor` and alias it: `alias kubectl=kubecolor`.

---

## kubectl Plugins and Krew

**What is Krew?**

Krew is the plugin manager for kubectl — think of it as `brew` or `apt` but specifically for kubectl plugins. It lets you discover, install, and manage over 200 community plugins.

**Installation:**

```bash
# macOS / Linux
(
  set -x; cd "$(mktemp -d)" &&
  OS="$(uname | tr '[:upper:]' '[:lower:]')" &&
  ARCH="$(uname -m | sed -e 's/x86_64/amd64/' -e 's/aarch64/arm64/')" &&
  KREW="krew-${OS}_${ARCH}" &&
  curl -fsSLO "https://github.com/kubernetes-sigs/krew/releases/latest/download/${KREW}.tar.gz" &&
  tar zxvf "${KREW}.tar.gz" &&
  ./"${KREW}" install krew
)
export PATH="${KREW_ROOT:-$HOME/.krew}/bin:$PATH"
```

**Essential Plugins:**

| Plugin | Purpose | Example |
| -------- | --------- | --------- |
| `ctx` | Fast context switching (same as `kubectx`) | `kubectl ctx staging` |
| `ns` | Fast namespace switching (same as `kubens`) | `kubectl ns kube-system` |
| `neat` | Clean up verbose YAML output (removes managed fields, status) | `kubectl get deploy nginx -o yaml \| kubectl neat` |
| `tree` | Show ownership hierarchy of resources | `kubectl tree deployment nginx` |
| `images` | List container images running in a cluster/namespace | `kubectl images -n default` |
| `node-shell` | Open a shell directly on a node (for debugging) | `kubectl node-shell <node-name>` |

**Example Workflow:**

```bash
kubectl krew install neat
kubectl get deploy nginx -o yaml | kubectl neat    # clean, readable YAML
kubectl krew install tree
kubectl tree deployment nginx                       # shows ReplicaSet → Pods hierarchy
```

---

## Advanced Output Filtering

**JSONPath Examples:**

```bash
# Extract all pod IPs in the current namespace
kubectl get pods -o jsonpath='{.items[*].status.podIP}'

# Get pod names and their images (tab-separated, one per line)
kubectl get pods -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.spec.containers[*].image}{"\n"}{end}'

# List node names and their allocatable memory
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.allocatable.memory}{"\n"}{end}'

# Get the restart count for a specific container
kubectl get pod <name> -o jsonpath='{.status.containerStatuses[?(@.name=="nginx")].restartCount}'
```

**Field Selectors (server-side filtering):**

```bash
# Find pods NOT in Running state
kubectl get pods --field-selector status.phase!=Running

# Find pods on a specific node
kubectl get pods --field-selector spec.nodeName=node-1
```

**Piping to `jq` for Complex Transformations:**

```bash
# Get all containers with their resource requests
kubectl get pods -o json | jq '.items[] | {pod: .metadata.name, containers: [.spec.containers[] | {name: .name, cpu: .resources.requests.cpu, memory: .resources.requests.memory}]}'

# Find pods with no resource limits set
kubectl get pods -o json | jq '[.items[] | select(.spec.containers[].resources.limits == null) | .metadata.name] | unique'

# Export just the spec of a deployment (useful for backup/migration)
kubectl get deploy nginx -o json | jq '.spec'
```

---

## Common Pitfalls

| Pitfall | What Happens | Fix |
| --------- | ------------- | ----- |
| Forgetting `--` before command in `kubectl exec` | Shell interprets flags locally instead of passing them to the container | Always use `kubectl exec <pod> -- <command>` |
| Editing live resources with `kubectl edit` in production | Bypasses GitOps workflow; changes are not tracked in version control and will be overwritten on next sync | Use `kubectl diff -f manifest.yaml` to preview, then apply from Git |
| Context drift after switching clusters | Commands silently target the wrong cluster, potentially modifying production | Always verify with `kubectl config current-context` before destructive operations |
| Using `kubectl create` when resource may already exist | Command fails with "already exists" error | Prefer `kubectl apply` which is idempotent — creates if missing, updates if present |
| Writing YAML manifests from scratch | Error-prone, time-consuming, easy to miss required fields | Use `--dry-run=client -o yaml` to scaffold: `kubectl create deploy nginx --image=nginx --dry-run=client -o yaml` |

---

## Key Takeaways

- **kubectl** is the primary CLI for interacting with Kubernetes — it translates your commands into authenticated HTTPS requests to the API server.
- **kubeconfig** holds all the information kubectl needs to connect: cluster endpoints, credentials, and named contexts that combine them.
- Prefer **declarative** (`kubectl apply -f`) over imperative commands in production — it is version-controllable, repeatable, and auditable.
- Use `--dry-run=client -o yaml` to generate and inspect manifests before applying them, and remember that `kubectl top` requires metrics-server to be present in the cluster.

---

## Review Questions

### Beginner

1. What are the four parts of the `kubectl` command syntax, and what does each part represent?
2. Where does kubectl look for connection information by default, and what are the three sections of a kubeconfig file?
3. What is the difference between `kubectl apply` and `kubectl create`? When would you choose one over the other?
4. What command would you run to shell into a running container, and what does the `--` separator do?
5. What does `kubectl describe pod <name>` show that `kubectl get pod <name>` does not?

### Intermediate

1. A colleague runs `kubectl top pods` and gets an error. What is the most likely cause, and how would you fix it?
2. You need to make a change to a Deployment manifest but want to validate it without applying it to the cluster. What command would you run, and what does "client-side validation" actually check?
3. Explain the steps kubectl takes between you pressing Enter on `kubectl apply -f deployment.yaml` and the resource being persisted to etcd — include authentication and admission in your answer.
