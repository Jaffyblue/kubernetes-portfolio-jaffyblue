# Assignment 06 — Jafaru Egieya

**GitHub username:** jaffyblue
**Date completed:** 2026-07-28

## 1. Answers to the 10 questions

**Q1 — spec vs status + defaulting + last-applied:** .
The user writes the spec while Kubernetes reports the status. For pod status, the kubelet provides the status. For deployment status, the deployment controller reports the status and so on. 
Yes, I did not provide default values for  spec.strategy or progressDeadlineSeconds when I submitted the Deployment YAML. The Kubernetes API server accepted the object and supplied default values before storing it.
kubectl apply uses the kubectl.kubernetes.io/last-applied-configuration annotation to store the previous manifest so it can compare that configuration with the live resource and the new manifest, allowing it to determine which fields should be added, changed, or removed. kubectl create does not normally need this annotation because it only creates a resource once and does not perform this comparison, although --save-config can be used to store the configuration for future apply operations.

**Q2 — labels vs annotations design rule:** ...
Using the luggage-tag analogy, labels are the short, standardized tags Kubernetes uses to identify, group, and select objects, while annotations are the notes attached to the luggage that provide extra information but are not used for sorting. Kubernetes uses labels, for example, to let a Service select the Pods that should receive traffic and to let a Deployment or ReplicaSet identify and manage its Pods. Annotations are better for non-selection data such as build or release information, checksums, URLs, contact details, descriptions, or the last-applied configuration. The 63-character limit applies to label values because labels are designed to be compact, indexed, and efficiently queried by selectors. Annotation values are not used for selection or indexing, so they can store much larger and more detailed text. Therefore, a label query does not return annotations because annotations are intentionally outside the label-selection system.

**Q3 — relabel experiment + orphaned pod:** ...
The ReplicaSet controller follows the observe → diff → act reconciliation loop:
Observe: It watches the Pods and sees that one Pod’s label was changed so it no longer matches the ReplicaSet’s selector.
Diff: The ReplicaSet still wants, for example, three matching Pods, but now it sees only two. The relabeled Pod is no longer counted toward the desired replica total.
Act: The controller creates a replacement Pod with the correct labels. It also releases the relabeled Pod by removing its controller ownership reference, so the Pod remains running but is no longer managed by that ReplicaSet.
The relabeled Pod is unmanaged because ReplicaSets identify their Pods through label selectors. Once the Pod no longer matches the selector, the controller stops reconciling it.
A legitimate use is to isolate a malfunctioning Pod for debugging. You can change its label, allow the ReplicaSet to create a healthy replacement, and inspect the original Pod without the controller immediately deleting or replacing it.
The technique can go wrong if the unmanaged Pod is forgotten. It may continue consuming CPU and memory or performing application work, potentially causing duplicate processing while the replacement Pod is also running.

**Q4 — the missing controller / operator pattern:** ...
The missing half of the operator pattern is a custom controller: the CRD only defines and stores Backup objects, while the controller performs the work. For postgres-nightly, the controller would watch the Backup resource, compare the desired schedule and configuration with the current cluster state, create or update the required CronJob or backup Job, and then update the resource’s status with information such as scheduled, running, succeeded, failed, last backup time, or error details. Examples of real operators include the Prometheus Operator, which watches CRDs such as Prometheus and ServiceMonitor, and cert-manager, which watches CRDs such as Certificate and Issuer.

**Q5 — CRD deletion blast radius:** 
When the Backup CRD was deleted, the postgres-nightly and redis-hourly custom resources were also deleted from the Kubernetes API and removed from etcd; they could no longer be queried because their resource type no longer existed. This makes deleting a CRD extremely dangerous because it deletes every object created from that CRD, not just the schema. For example, Argo CD’s Application CRD represents the applications Argo CD manages and their desired Git-based configuration. Deleting that CRD could remove all Application objects, causing Argo CD to lose management and reconciliation of those applications and, depending on finalizers and cascading-deletion settings, potentially delete or orphan the workloads they control.
**Q6 — phase/state table + explanations:** 
broken-image stays in the Pending phase because it was scheduled to a node but the kubelet could not pull the non-existent image, so the container never started. The difference between crasher and one-shot-fail is the spec.restartPolicy field: crasher used the default Always, so Kubernetes kept restarting it and the Pod remained Running, while one-shot-fail used Never, so it entered the Failed phase after exiting with an error. In CrashLoopBackOff, the kubelet is delaying each restart attempt for progressively longer periods to avoid continuously restarting a failing container.


**Q7 — readiness vs liveness, who unplugged the pod:** 
The output shows a normal readiness-probe failure: the kubelet detected that /tmp/ready was missing and changed the Pod’s Ready condition to false, but it did not restart the container, so the Pod remained Running with RESTARTS=0. The EndpointSlice controller in kube-controller-manager then updated the Service’s endpoints so that 10.42.0.59 (i.e. my ip) was no longer considered ready; kube-proxy used that updated endpoint information and stopped routing traffic to it. If this had been a liveness-probe failure, the kubelet on the node would have killed and restarted the container according to its restartPolicy. A legitimate production example is an application that is still running but is temporarily unable to serve requests because it is warming a large cache, experiencing a long garbage-collection pause, or cannot reach a required database; it should remain alive for recovery and debugging but be marked not ready so the Service sends traffic only to healthy Pods.

**Q8 — startup probe mechanics vs initialDelaySeconds:** ...
In the original Pod, the liveness probe began too early, failed while the application was still sleeping, and the kubelet repeatedly restarted the container before it could finish its 90-second startup. With a startupProbe, the kubelet temporarily suppresses both the liveness and readiness probes until the startup probe succeeds. It checks port 8080 every 10 seconds and allows up to 12 consecutive failures, giving the application roughly 120 seconds to start; once the port opens, the startup probe succeeds and normal liveness and readiness checking begins. This is better than setting initialDelaySeconds: 120 on the liveness probe because the startup probe is adaptive: if the application normally starts in 20 seconds, health monitoring begins after about 20 seconds rather than waiting the full 120 seconds. A large fixed initial delay therefore creates an unnecessary period in which a started application could become unhealthy without the kubelet detecting and restarting it. The fixed Pod confirms this behavior: it stayed at 0/1, had 0 restarts, and became 1/1 after the application finished starting.


**Q9 — init containers vs sleep vs in-app retry:** 
An init container is better than sleep 30 because it waits for the actual condition to occur rather than assuming the database will be ready after a fixed time (i.e. 30 seconds). It is also better than putting startup retry logic inside the application because Kubernetes enforces and exposes a clear startup sequence: the main containers cannot start until initialization completes successfully. This Kubernetes-level ordering and visible Init:0/1 status are features both alternatives lack. However, the application should still contain retry and reconnection logic when the database could become unavailable after startup, because an init container checks the dependency only before the application begins and does not protect against later outages.

**Q10 — QoS derivation + compressible vs non-compressible + eviction order:**
(a) QoS rules shown in your output
•	qos-guaranteed → Guaranteed: Every container has both CPU and memory requests and limits, and each request equals its corresponding limit. 
•	qos-burstable → Burstable: At least one resource request or limit is set, but the Pod does not meet the strict Guaranteed rule because its requests are lower than its limits. 
•	qos-besteffort → BestEffort: No CPU or memory requests or limits are defined. 
(b) CPU throttling versus memory killing
CPU is compressible because Kubernetes can temporarily restrict how much CPU time a container receives. When it reaches its CPU limit, the Linux scheduler throttles it; the application becomes slower but can continue running. Memory is non-compressible because allocated memory cannot simply be slowed down. If a container exceeds its memory limit, the kernel must reclaim memory immediately, so it terminates a process through an out-of-memory kill.
(c) Eviction order
Under node memory pressure, assuming equal Pod priority, Kubernetes generally evicts:
BestEffort > Burstable > Guaranteed
Pod priority, first targets Pods using more resources than their requests, while also considering Pod priority and memory usage. BestEffort Pods have requests of zero, so nearly all their memory usage is above their request, and they are usually evicted first. A production workload should not run as BestEffort because it has no reserved CPU or memory, can be starved when the node is busy, and receives the weakest protection during resource-pressure evictions. Guaranteed Pods are protected most strongly, although they are not completely immune to eviction.


## 2. Files
Paste inline as fenced code blocks: `backup-crd.yaml`, `probed.yaml`, `slow-start-fixed.yaml`
(just the pod — highlight the startupProbe block you added).

`backup-crd.yaml`
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: backups.training.emagetech.io      # must be <plural>.<group>
spec:
  group: training.emagetech.io
  names:
    kind: Backup
    plural: backups
    singular: backup
    shortNames: [bk]
  scope: Namespaced
  versions:
    - name: v1
      served: true
      storage: true
      schema:
        openAPIV3Schema:
          type: object
          properties:
            spec:
              type: object
              required: [source, schedule]
              properties:
                source:
                  type: string
                  description: PVC or database to back up
                schedule:
                  type: string
                  description: Cron expression
                retentionDays:
                  type: integer
                  minimum: 1
                  default: 7
      additionalPrinterColumns:
        - name: Source
          type: string
          jsonPath: .spec.source
        - name: Schedule
          type: string
          jsonPath: .spec.schedule


`probed.yaml` 
apiVersion: apps/v1
kind: Deployment
metadata:
  name: probed
spec:
  replicas: 2
  selector:
    matchLabels:
      app: probed
  template:
    metadata:
      labels:
        app: probed
    spec:
      containers:
        - name: web
          image: nginx:1.27-alpine
          ports:
            - containerPort: 80
          # readiness = a file the container can create/remove
          readinessProbe:
            exec:
              command: ["cat", "/tmp/ready"]
            periodSeconds: 5
          livenessProbe:
            httpGet:
              path: /
              port: 80
            periodSeconds: 10
          lifecycle:
            postStart:
              exec:
                command: ["touch", "/tmp/ready"]
---
apiVersion: v1
kind: Service
metadata:
  name: probed
spec:
  selector:
    app: probed
  ports:
    - port: 80


`slow-start-fixed.yaml`
apiVersion: v1
kind: Pod
metadata:
  name: slow-start
spec:
  containers:
    - name: app
      image: busybox:1.36
      # pretend to boot for 90s, then serve on :8080
      command: ["sh", "-c", "sleep 90 && httpd -f -p 8080 -h /tmp"]
      livenessProbe:
        tcpSocket:
          port: 8080
        initialDelaySeconds: 10
        periodSeconds: 10
        failureThreshold: 3

## 3. Evidence

- Part 2.2 — selector drills (a)–(c)
COMMAND: kubectl get pods -l environment=production --show-labels
NAME         READY   STATUS    RESTARTS   AGE    LABELS
api-prod-1   1/1     Running   0          44s    app=api,environment=production
web-prod-1   1/1     Running   0          105s   app=web,environment=production
web-prod-2   1/1     Running   0          90s    app=web,deprecated=true,environment=production

COMMAND: kubectl get pods -l 'app=web,environment in (production,qa)'
NAME         READY   STATUS    RESTARTS   AGE
web-prod-1   1/1     Running   0          3m8s
web-prod-2   1/1     Running   0          2m53s
web-qa-1     1/1     Running   0          2m19s

COMMAND: kubectl get pods -l 'environment=production,!deprecated'
NAME         READY   STATUS    RESTARTS   AGE
api-prod-1   1/1     Running   0          3m11s
web-prod-1   1/1     Running   0          4m12s

- Part 2.4 — pod list before/after the relabel (showing the replacement + orphan)
COMMAND: kubectl get pods -l app=anatomy  
NAME                       READY   STATUS    RESTARTS   AGE
anatomy-5ffb9c8745-2gpzr   1/1     Running   0          41m
anatomy-5ffb9c8745-4tfq2   1/1     Running   0          45m
anatomy-5ffb9c8745-mx9hb   1/1     Running   0          45m
anatomy-5ffb9c8745-pxdmw   1/1     Running   0          41m

COMMAND: kubectl get pods --show-labels | grep -E 'anatomy|escaped'
anatomy-5ffb9c8745-2gpzr   1/1     Running   0          43m   app=escaped,pod-template-hash=5ffb9c8745
anatomy-5ffb9c8745-4tfq2   1/1     Running   0          47m   app=anatomy,pod-template-hash=5ffb9c8745
anatomy-5ffb9c8745-8qmrn   1/1     Running   0          11s   app=anatomy,pod-template-hash=5ffb9c8745
anatomy-5ffb9c8745-mx9hb   1/1     Running   0          47m   app=anatomy,pod-template-hash=5ffb9c8745
anatomy-5ffb9c8745-pxdmw   1/1     Running   0          43m   app=anatomy,pod-template-hash=5ffb9c8745

- Part 3.2 — `kubectl get backups` with your printer columns; the defaulted `retentionDays`
COMMAND: kubectl get backups 
NAME               SOURCE              SCHEDULE
postgres-nightly   pvc/postgres-data   0 2 * * *
redis-hourly       pvc/redis-data      0 * * * *

COMMAND: 	kubectl get backup redis-hourly -o jsonpath='{.spec.retentionDays}{"\n"}' 
7
- Part 3.3 — the schema rejection error for `bad-backup`
ERROR: The Backup "bad-backup" is invalid: spec.retentionDays: Invalid value: 0: spec.retentionDays in body should be greater than or equal to 1

- Part 3.4 — `kubectl get backups` after CRD deletion

- Part 4 — the four-pod phase/state table's raw outputs
Pod	Phase	Container state (+ reason)	Restarts
broken-image	Pending	Waiting — ImagePullBackOff	0
one-shot	Succeeded	Terminated — Completed	0
one-shot-fail	Failed	Terminated — Error	0
crasher	Running	Alternates between Terminated — Error and Waiting — CrashLoopBackOff	4

- Part 5.2 — `kubectl get endpoints probed` before, during, and after the readiness flip
BEFORE
NAME     ENDPOINTS                     AGE
probed   10.42.0.59:80,10.42.0.60:80   38s
DURING
NAME     ENDPOINTS       AGE
probed   10.42.0.60:80   3m44
AFTER
NAME     ENDPOINTS                     AGE
probed   10.42.0.59:80,10.42.0.60:80   5m28s

- Part 5.3 — `slow-start` restart loop evidence AND `slow-start-fixed` reaching Running with 0 restarts
`slow-start` restart loop evidence`
COMMAND: kubectl get pod slow-start -w 
NAME         READY   STATUS    RESTARTS   AGE
slow-start   1/1     Running   0          15s
slow-start   1/1     Running   1 (0s ago)   60s
slow-start   1/1     Running   2 (0s ago)   2m

slow-start-fixed
COMMAND: kubectl get pod slow-start-fixed -w 
NAME               READY   STATUS    RESTARTS   AGE
slow-start-fixed   0/1     Running   0          29s
slow-start-fixed   0/1     Running   0          100s
slow-start-fixed   1/1     Running   0          100s


- Part 6 — `ordered-app` stuck at `Init:0/1`, then Running after the service appeared
COMMAND: kubectl get pod ordered-app 
NAME          READY   STATUS     RESTARTS   AGE
ordered-app   0/1     Init:0/1   0          104s

COMMAND: kubectl logs ordered-app -c wait-for-db --tail 3
waiting for db
nc: bad address 'fake-db'
waiting for db

COMMAND: kubectl get pod ordered-app -w 
NAME          READY   STATUS    RESTARTS   AGE
ordered-app   1/1     Running   0          5m8s 

- Part 7.1 — the QoS custom-columns output
COMMAND:  kubectl get pods -o custom-columns='NAME:.metadata.name,QOS:.status.qosClass' | grep qos-
qos-besteffort   BestEffort
qos-burstable    Burstable
qos-guaranteed   Guaranteed

- Part 7.2 — the `OOMKilled` reason
COMMAND: kubectl get pod oom-victim -o jsonpath='{.status.containerStatuses[0].state.terminated.reason}{"\n"}'
OOMKilled

## 4. One trade-off I had to make
Once tradeoff I had to make is the use of init containers vs in-app retry. Init containers enforce and expose a clear Kubernetes-managed startup sequence: the main containers cannot start until initialization completes successfully. In-app retry logic can delay application readiness, but Kubernetes sees only the application container running unless probes are also configured.

## 5. One thing I'm still unsure about
I am still unsure about pod priority BestEffort > Burstable > Guaranteed.


