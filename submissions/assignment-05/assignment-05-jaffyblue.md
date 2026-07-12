# Assignment 05 — Jafaru Egieya

**GitHub username:** jaffyblue
**Date completed:** 2026-07-12

## 1. Answers to the 10 questions

**Q1 — control-plane components + per-node bucket:** 
kube-apiserver – The API server is the front door of Kubernetes: it receives API requests, authenticates and authorizes them, applies admission control, and updates cluster state.
etcd – etcd is the Kubernetes’ key-value datastore that stores the cluster’s state and configuration, including objects like Pods, Services, and nodes.
kube-scheduler – The scheduler watches for newly created Pods that do not yet have a node assigned and selects a suitable node for them.
Kube-controller manager – The controller manager runs controllers that continuously compare actual state to desired state and take action to bring the cluster back into the desired state.
The component that runs per-node is the kubelet. The kubelet runs on each node and makes sure the Pods assigned to that node are started and kept running through the container runtime.
DaemonSet controller makes one copy per node. 

**Q2 — static pods + bootstrap chicken-and-egg:** 
The kubelet reads the static Pod manifests directory and starts those Pods through the container runtime. It does not depend on the API server to create them first.
Static Pods solve the bootstrap chicken-and-egg problem because the kubelet can read Pod manifests directly from disk and start the control-plane Pods without needing the API server first. If you delete a static Pod’s mirror object from the API server, the actual static Pod usually keeps running, and the kubelet will recreate the mirror object because the manifest file still exists on disk.


**Q3 — etcd quorum + stateless API server:** 
i. etcd requires a quorum of more than half its members. A 1-member cluster needs 1 vote and tolerates 0 failures; a 2-member cluster needs 2 votes and also tolerates 0 failures. That is why 2-member etcd is worse than people expect and does not improve fault tolerance. Odd-sized clusters such as 3 or 5 are preferred because they increase survivability without creating wasted quorum requirements.

ii. If etcd’s data were destroyed, Kubernetes would lose its persistent cluster state, including objects like Pods, Deployments, Services, ConfigMaps, Secrets, and node records. The API server itself would still run because it is stateless, but it would no longer have the cluster data it depends on. Existing running containers or static pods might keep running temporarily on nodes, but the stored desired state and management history would be gone.

**Q4 — contexts + context-drift accident:**
The field that caused the different behavior was the namespace in the context. Even though the cluster did not change, each context can point to a different default namespace, so kubectl get pods returns different results. A concrete production accident caused by context drift is accidentally applying or deleting resources in the production namespace while thinking you are in a development context. The best preventive habit is to always verify the current context and namespace before running write commands.

**Q5 — request flow authn/authz/admission/persist + dry-run limits:** ...
The request line was GET /apis/apps/v1/namespaces/default/deployments/flow-demo. In the authentication stage, the API server identified the caller as kubernetes-admin using the client certificate. In the authorization stage, it checked that this user was allowed to get Deployments in the default namespace, which it was. In the admission stage, the request was allowed to continue without meaningful mutation because this was a read/existence check. In the persistence stage, the API server checked etcd for Deployment/default/flow-demo and returned 404 Not Found because it was not yet stored. Before any of that, --dry-run=client validated the manifest locally for syntax and client-side schema correctness without sending it to the API server. One class of error client-side validation cannot catch is authorization failures such as RBAC denial.

**Q6 — observe/diff/act mapping:** 
Observe: the Deployment/ReplicaSet controller observed the current cluster state and saw the set of Pods for flow-demo.

Diff: it computed that the actual number of healthy/running Pods did not match the desired replica count. First, it saw it needed more Pods, so new Pods appeared as Pending → ContainerCreating → Running. Later, when one Pod began Terminating/Completed, it again saw the running count drop below target and created flow-demo-5749b9745d-4h5kn as a replacement.

Act: it created replacement Pod objects to bring the actual state back to the desired number of replicas. Then the scheduler assigned them to a node, and the kubelet started them.

Did desired state change?
Most likely no. The desired state stayed the same the whole time: keep the Deployment at its configured replica count. What changed was the actual state as Pods were created, started, terminated, and replaced. The controllers kept reconciling the cluster back to that same target.

**Q7 — scheduler-down blast radius:** .
The two new Pod objects were created by the ReplicaSet controller (acting under the Deployment’s desired state), not by the scheduler. Scaling the Deployment changed the desired replica count, and the ReplicaSet controller responded by creating the extra Pod objects.
The scheduler’s missing contribution was the spec.nodeName field. Because the scheduler was down, those Pods existed but stayed Pending with no node assigned. Once the scheduler came back, it filled in spec.nodeName, and the kubelets on those nodes could start the containers.
Yes, the already-running Pods would have kept serving traffic during the scheduler outage. That shows the data plane is loosely coupled to the control plane: existing workloads can keep running and serving even when a control-plane component like the scheduler is unavailable, but the cluster cannot place new Pods until the scheduler returns.

**Q8 — kubelet as systemd + kube-proxy + pause container:** 
(a) The kubelet runs as a systemd service because it must already be running to start Pods, including static control-plane Pods. If it ran as a Pod, there would be no component available to start it in the first place.
(b) kube-proxy does not forward packets itself; it installs iptables/ipvs rules so that the Linux kernel performs the real packet forwarding and NAT.
(c) The pause container is the Pod sandbox container that holds the shared namespaces, especially the network namespace. Without it, containers in the same Pod would not share a single Pod IP and network stack, so Pod-level networking and sidecar-style communication would break.

**Q9 — kubectl top + aggregation layer:** ...
kubectl top failed on a fresh cluster because the metrics.k8s.io API was not yet available, usually because metrics-server was missing or not ready. kubectl get pods worked because Pods are a native resource served directly by kube-apiserver. The aggregation layer lets kube-apiserver proxy requests for extra API groups like metrics.k8s.io to external API backends, whereas native resources are handled directly by the API server itself.

**Q10 — three ways to get an image + which for scripts:** ...
Three ways to check the current image are:
i. kubectl describe deployment drill | grep -i "Image:"
ii. kubectl get deployment drill -o jsonpath='{.spec.template.spec.containers[*].image}'
iii. kubectl get deployment drill -o yaml | grep "image:"
In a script, I would use the jsonpath version because it reads a structured field directly from the object and is more reliable than grepping human-readable output.

## 2. Cluster survey

Paste the output of:

- `kubectl get nodes -o wide`
NAME                    STATUS   ROLES           AGE   VERSION   INTERNAL-IP   EXTERNAL-IP   OS-IMAGE                         KERNEL-VERSION     CONTAINER-RUNTIME
k8s-lab-control-plane   Ready    control-plane   13m   v1.34.0   172.18.0.2    <none>        Debian GNU/Linux 12 (bookworm)   7.0.0-22-generic   containerd://2.1.3
k8s-lab-worker          Ready    <none>          12m   v1.34.0   172.18.0.3    <none>        Debian GNU/Linux 12 (bookworm)   7.0.0-22-generic   containerd://2.1.3
k8s-lab-worker2         Ready    <none>          12m   v1.34.0   172.18.0.4    <none>        Debian GNU/Linux 12 (bookworm)   7.0.0-22-generic   containerd://2.1.3


- `kubectl get pods -n kube-system -o wide` (with your three-bucket classification)
NAME                                            READY   STATUS    RESTARTS   AGE   IP           NODE                    NOMINATED NODE   READINESS GATES
coredns-66bc5c9577-pwx8t                        1/1     Running   0          13m   10.244.0.3   k8s-lab-control-plane   <none>           <none>
coredns-66bc5c9577-vnncf                        1/1     Running   0          13m   10.244.0.4   k8s-lab-control-plane   <none>           <none>
etcd-k8s-lab-control-plane                      1/1     Running   0          13m   172.18.0.2   k8s-lab-control-plane   <none>           <none>
kindnet-9mc6r                                   1/1     Running   0          13m   172.18.0.2   k8s-lab-control-plane   <none>           <none>
kindnet-c6mbx                                   1/1     Running   0          13m   172.18.0.4   k8s-lab-worker2         <none>           <none>
kindnet-mcwcm                                   1/1     Running   0          13m   172.18.0.3   k8s-lab-worker          <none>           <none>
kube-apiserver-k8s-lab-control-plane            1/1     Running   0          13m   172.18.0.2   k8s-lab-control-plane   <none>           <none>
kube-controller-manager-k8s-lab-control-plane   1/1     Running   0          13m   172.18.0.2   k8s-lab-control-plane   <none>           <none>
kube-proxy-7bnrn                                1/1     Running   0          13m   172.18.0.4   k8s-lab-worker2         <none>           <none>
kube-proxy-ls6g6                                1/1     Running   0          13m   172.18.0.2   k8s-lab-control-plane   <none>           <none>
kube-proxy-z7phg                                1/1     Running   0          13m   172.18.0.3   k8s-lab-worker          <none>           <none>
kube-scheduler-k8s-lab-control-plane            1/1     Running   0          13m   172.18.0.2   k8s-lab-control-plane   <none>           <none>


- `docker exec k8s-lab-control-plane ls /etc/kubernetes/manifests`
etcd.yaml
kube-apiserver.yaml
kube-controller-manager.yaml
kube-scheduler.yaml

## 3. Evidence

Paste command + output (trim to the relevant lines):
`kubectl exec -n kube-system etcd-k8s-lab-control-plane -- \`
 ` etcdctl --endpoints=https://127.0.0.1:2379 \`
`  --cacert=/etc/kubernetes/pki/etcd/ca.crt \`
 ` --cert=/etc/kubernetes/pki/etcd/server.crt \`
 ` --key=/etc/kubernetes/pki/etcd/server.key \`

OUTPUT -  get /registry/pods/default --prefix --keys-only

- Part 2.2 — the etcd key for your `etcd-canary` pod

/registry/pods/default/etcd-canary

- Part 3.2 — `kubectl get pods` under the `k8s-lab-system` context (no -n flag)
` kubectl get pods`

NAME                                            READY   STATUS    RESTARTS   AGE
coredns-66bc5c9577-pwx8t                        1/1     Running   0          6h46m
coredns-66bc5c9577-vnncf                        1/1     Running   0          6h46m
etcd-k8s-lab-control-plane                      1/1     Running   0          6h46m
kindnet-9mc6r                                   1/1     Running   0          6h46m
kindnet-c6mbx                                   1/1     Running   0          6h46m
kindnet-mcwcm                                   1/1     Running   0          6h46m
kube-apiserver-k8s-lab-control-plane            1/1     Running   0          6h46m
kube-controller-manager-k8s-lab-control-plane   1/1     Running   0          6h46m
kube-proxy-7bnrn                                1/1     Running   0          6h46m
kube-proxy-ls6g6                                1/1     Running   0          6h46m
kube-proxy-z7phg                                1/1     Running   0          6h46m
kube-scheduler-k8s-lab-control-plane            1/1     Running   0          6h46m


- Part 4.2 — the request line(s) from `kubectl apply -v=8`
` kubectl apply -f flow-demo.yaml -v=8 2>&1 | grep -E '"Request" verb|"Response" status' | head -6`
I0712 18:39:42.941007   50788 round_trippers.go:527] "Request" verb="GET" url="https://127.0.0.1:41463/openapi/v3?timeout=32s" headers=<
I0712 18:39:42.945806   50788 round_trippers.go:632] "Response" status="200 OK" headers=<
I0712 18:39:42.946293   50788 round_trippers.go:527] "Request" verb="GET" url="https://127.0.0.1:41463/openapi/v3/apis/apps/v1?hash=3258B508CA72C63031127189C429705647D1C110F058E1507D3368B991153B5718529C08BE77691909E8AF19631583E8A0263E8B2E5B834C9E6E427E66C0F3A6&timeout=32s" headers=<
I0712 18:39:42.947098   50788 round_trippers.go:632] "Response" status="200 OK" headers=<
I0712 18:39:42.963427   50788 round_trippers.go:527] "Request" verb="GET" url="https://127.0.0.1:41463/apis/apps/v1/namespaces/default/deployments/flow-demo" headers=<
I0712 18:39:42.965416   50788 round_trippers.go:632] "Response" status="404 Not Found" headers=<

` kubectl auth whoami`
ATTRIBUTE                                           VALUE
Username                                            kubernetes-admin
Groups                                              [kubeadm:cluster-admins system:authenticated]
Extra: authentication.kubernetes.io/credential-id   [X509SHA256=4753f555a02bcf5daf18cd069fde7b0d05565c38686e658e05a773b353e6a757]

- Part 5.1 — the `-w` output showing the deleted pod replaced

`kubectl get pods -l app=flow-demo -w`
NAME                         READY   STATUS    RESTARTS   AGE
flow-demo-5749b9745d-lgv9w   1/1     Running   0          13m
flow-demo-5749b9745d-8gvxm   0/1     Pending   0          0s
flow-demo-5749b9745d-pw6xx   0/1     Pending   0          0s
flow-demo-5749b9745d-8gvxm   0/1     Pending   0          0s
flow-demo-5749b9745d-pw6xx   0/1     Pending   0          0s
flow-demo-5749b9745d-8gvxm   0/1     ContainerCreating   0          0s
flow-demo-5749b9745d-pw6xx   0/1     ContainerCreating   0          0s
flow-demo-5749b9745d-pw6xx   1/1     Running             0          0s
flow-demo-5749b9745d-8gvxm   1/1     Running             0          1s
flow-demo-5749b9745d-8gvxm   1/1     Terminating         0          25s
flow-demo-5749b9745d-4h5kn   0/1     Pending             0          0s
flow-demo-5749b9745d-8gvxm   1/1     Terminating         0          25s
flow-demo-5749b9745d-4h5kn   0/1     Pending             0          0s
flow-demo-5749b9745d-4h5kn   0/1     ContainerCreating   0          0s
flow-demo-5749b9745d-8gvxm   0/1     Completed           0          25s
flow-demo-5749b9745d-8gvxm   0/1     Completed           0          26s
flow-demo-5749b9745d-8gvxm   0/1     Completed           0          26s
flow-demo-5749b9745d-4h5kn   1/1     Running             0          1s

- Part 5.2 — the stuck pod: `Pending` phase + empty `spec.nodeName`
`kubectl get pods -l app=flow-demo -o wide`
NAME                         READY   STATUS    RESTARTS   AGE   IP           NODE              NOMINATED NODE   READINESS GATES
flow-demo-5749b9745d-2n9pv   0/1     Pending   0          7s    <none>       <none>            <none>           <none>
flow-demo-5749b9745d-4h5kn   1/1     Running   0          13m   10.244.2.4   k8s-lab-worker2   <none>           <none>
flow-demo-5749b9745d-cn6wf   0/1     Pending   0          7s    <none>       <none>            <none>           <none>
flow-demo-5749b9745d-lgv9w   1/1     Running   0          27m   10.244.1.2   k8s-lab-worker    <none>           <none>
flow-demo-5749b9745d-pw6xx   1/1     Running   0          13m   10.244.1.3   k8s-lab-worker    <none>           <none>

STUCK=$(kubectl get pods -l app=flow-demo --field-selector spec.nodeName= -o jsonpath='{.items[0].metadata.name}')

` kubectl describe pod $STUCK | tail -10`

    Type:                    Projected (a volume that contains injected data from multiple sources)
    TokenExpirationSeconds:  3607
    ConfigMapName:           kube-root-ca.crt
    Optional:                false
    DownwardAPI:             true
QoS Class:                   BestEffort
Node-Selectors:              <none>
Tolerations:                 node.kubernetes.io/not-ready:NoExecute op=Exists for 300s
                             node.kubernetes.io/unreachable:NoExecute op=Exists for 300s
Events:                      <none>

`kubectl get pod $STUCK -o jsonpath='{.spec.nodeName}{"\n"}{.status.phase}{"\n"}'`

Pending




- Part 5.3 — the same pods `Running` after the scheduler returned
`kubectl get pods -l app=flow-demo -o wide`
NAME                         READY   STATUS    RESTARTS   AGE     IP           NODE              NOMINATED NODE   READINESS GATES
flow-demo-5749b9745d-2n9pv   1/1     Running   0          6m46s   10.244.2.5   k8s-lab-worker2   <none>           <none>
flow-demo-5749b9745d-4h5kn   1/1     Running   0          19m     10.244.2.4   k8s-lab-worker2   <none>           <none>
flow-demo-5749b9745d-cn6wf   1/1     Running   0          6m46s   10.244.1.4   k8s-lab-worker    <none>           <none>
flow-demo-5749b9745d-lgv9w   1/1     Running   0          34m     10.244.1.2   k8s-lab-worker    <none>           <none>
flow-demo-5749b9745d-pw6xx   1/1     Running   0          20m     10.244.1.3   k8s-lab-worker    <none>           <none>

- Part 7.3 — outputs of drills (a)–(d)
(a)` kubectl get pods -A -o jsonpath='{range .items[*]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.spec.nodeName}{"\n"}{end}'`
default drill-565cf946bf-d66sw  k8s-lab-worker2
default etcd-canary     k8s-lab-worker2
default flow-demo-5749b9745d-2n9pv      k8s-lab-worker2
default flow-demo-5749b9745d-4h5kn      k8s-lab-worker2
default flow-demo-5749b9745d-cn6wf      k8s-lab-worker
default flow-demo-5749b9745d-lgv9w      k8s-lab-worker
default flow-demo-5749b9745d-pw6xx      k8s-lab-worker
kube-system     coredns-66bc5c9577-pwx8t        k8s-lab-control-plane
kube-system     coredns-66bc5c9577-vnncf        k8s-lab-control-plane
kube-system     etcd-k8s-lab-control-plane      k8s-lab-control-plane
kube-system     kindnet-9mc6r   k8s-lab-control-plane
kube-system     kindnet-c6mbx   k8s-lab-worker2
kube-system     kindnet-mcwcm   k8s-lab-worker
kube-system     kube-apiserver-k8s-lab-control-plane    k8s-lab-control-plane
kube-system     kube-controller-manager-k8s-lab-control-plane   k8s-lab-control-plane
kube-system     kube-proxy-7bnrn        k8s-lab-worker2
kube-system     kube-proxy-ls6g6        k8s-lab-control-plane
kube-system     kube-proxy-z7phg        k8s-lab-worker
kube-system     kube-scheduler-k8s-lab-control-plane    k8s-lab-control-plane
local-path-storage      local-path-provisioner-7b8c8ddbd6-dxtbk k8s-lab-control-plane

(b) `kubectl get pods -n kube-system -o jsonpath='{.items[*].spec.containers[*].image}' | tr ' ' '\n' | sort -u`
docker.io/kindest/kindnetd:v20250512-df8de77b
registry.k8s.io/coredns/coredns:v1.12.1
registry.k8s.io/etcd:3.6.4-0
registry.k8s.io/kube-apiserver:v1.34.0
registry.k8s.io/kube-controller-manager:v1.34.0
registry.k8s.io/kube-proxy:v1.34.0
registry.k8s.io/kube-scheduler:v1.34.0

(c) `kubectl get pods -A --field-selector status.phase!=Running`
No resources found

(d)` kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.allocatable.memory}{"\n"}{end}'`
k8s-lab-control-plane   23160708Ki
k8s-lab-worker  23160708Ki
k8s-lab-worker2 23160708Ki



- Part 7.4 — `kubectl top nodes` working after the metrics-server fix
`kubectl top nodes`
NAME                    CPU(cores)   CPU(%)   MEMORY(bytes)   MEMORY(%)   
k8s-lab-control-plane   81m          0%       605Mi           2%          
k8s-lab-worker          15m          0%       220Mi           0%          
k8s-lab-worker2         18m          0%       247Mi           1%  

## 4. One trade-off I had to make

I chose a declarative approach for most of the drills because it helped me see the full desired state in one YAML file and made it easier to reapply or check my work. The other option, imperative commands, would have been faster for quick experiments and small one-off changes, but it is easier to forget exactly what was created or changed later. As someone still learning Kubernetes, declarative felt slower at first, but it helped me understand what the cluster was supposed to look like.

## 5. One thing I'm still unsure about
None! I will continue practicing, reading, and watching videos. 

