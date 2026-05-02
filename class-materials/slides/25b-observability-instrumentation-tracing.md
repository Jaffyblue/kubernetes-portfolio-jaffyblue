# Session 25b — Observability: Instrumentation, Tracing & Platforms

> **Related Sessions:** Session 25a (metrics, logs & Prometheus), Session 27 (service mesh — distributed tracing in practice), Session 29 (CI/CD — scanning in pipelines)

---

## Instrumentation — What It Is and Why It Matters

> **Analogy:** A car's engine doesn't come with a dashboard by default — the manufacturer instruments it by adding sensors (temperature, RPM, oil pressure). Instrumentation is the act of adding those sensors to your application so observability tools have something to read.

**Instrumentation** = adding code or configuration to your application so it emits observability signals (metrics, traces, logs) that monitoring systems can collect.

Without instrumentation, Kubernetes can only tell you about *infrastructure* (CPU, memory, pod status). With instrumentation, you can answer *application-level* questions:
- How many requests per second is my API handling?
- What's the 95th percentile response time?
- Which database query is the bottleneck?
- Where did this request spend time across microservices?

---

## Instrumentation Approaches

There are three main approaches, from least to most effort:

```
┌─────────────────────────────────────────────────────────────────┐
│                     Instrumentation Spectrum                    │
│                                                                 │
│  No code changes              Some code              Deep code  │
│  ◄──────────────────────────────────────────────────────────►   │
│                                                                 │
│  Infrastructure    Exporters/    Auto-         Manual            │
│  metrics           agents        instrument    instrument        │
│  (kubelet,         (node-        (OTel agent,  (Prometheus       │
│   cAdvisor)        exporter,     Datadog,      client, OTel     │
│                    blackbox)     Dynatrace)    SDK)              │
│                                                                 │
│  "Free" with K8s   DaemonSet    Init container  App code changes │
│                    deploy        or sidecar                      │
└─────────────────────────────────────────────────────────────────┘
```

| Approach | What you get | Effort | Best for |
|----------|-------------|--------|----------|
| **Infrastructure metrics** | CPU, memory, disk, network, pod state | Zero — built into K8s | Cluster health, capacity planning |
| **Exporters / agents** | Database stats, uptime probes, host metrics | Deploy a DaemonSet or sidecar | Third-party software (MySQL, Redis, NGINX) |
| **Auto-instrumentation** | HTTP request rate, latency, error rate, traces | Add an annotation | Standard web frameworks (Spring Boot, Express, Flask, Django) |
| **Manual instrumentation** | Custom business metrics, fine-grained spans | Write code | Domain-specific metrics (orders/sec, payment failures, queue depth) |

---

## Prometheus Instrumentation (Client Libraries)

Prometheus uses a **pull model** — your app exposes a `/metrics` HTTP endpoint, and Prometheus scrapes it. You add metrics using **Prometheus client libraries**.

**Supported Languages:** Go, Java, Python, Ruby, .NET, Node.js, Rust, and more

**Four Metric Types:**

| Type | Description | Example |
|------|-------------|---------|
| **Counter** | Only goes up (resets on restart) | `http_requests_total`, `errors_total` |
| **Gauge** | Goes up and down | `temperature`, `active_connections`, `queue_size` |
| **Histogram** | Bucketized distribution of values | `http_request_duration_seconds` (with percentiles) |
| **Summary** | Like histogram but calculates quantiles client-side | `rpc_duration_seconds` (less common, prefer histogram) |

---

## Prometheus Instrumentation — Python Example

```python
from prometheus_client import Counter, Histogram, start_http_server
import time

# Define metrics
REQUEST_COUNT = Counter(
    'http_requests_total',
    'Total HTTP requests',
    ['method', 'endpoint', 'status']        # labels
)

REQUEST_LATENCY = Histogram(
    'http_request_duration_seconds',
    'HTTP request latency in seconds',
    ['method', 'endpoint'],
    buckets=[0.01, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0]
)

# Instrument your handler
def handle_request(method, endpoint):
    start = time.time()
    try:
        result = process_request()                # your app logic
        REQUEST_COUNT.labels(method, endpoint, '200').inc()
        return result
    except Exception:
        REQUEST_COUNT.labels(method, endpoint, '500').inc()
        raise
    finally:
        REQUEST_LATENCY.labels(method, endpoint).observe(time.time() - start)

# Expose /metrics on port 8080
start_http_server(8080)
```

**What `/metrics` output looks like:**
```
# HELP http_requests_total Total HTTP requests
# TYPE http_requests_total counter
http_requests_total{method="GET",endpoint="/api/orders",status="200"} 1547
http_requests_total{method="GET",endpoint="/api/orders",status="500"} 12

# HELP http_request_duration_seconds HTTP request latency in seconds
# TYPE http_request_duration_seconds histogram
http_request_duration_seconds_bucket{method="GET",endpoint="/api/orders",le="0.1"} 1200
http_request_duration_seconds_bucket{method="GET",endpoint="/api/orders",le="0.5"} 1500
http_request_duration_seconds_bucket{method="GET",endpoint="/api/orders",le="+Inf"} 1547
http_request_duration_seconds_sum{method="GET",endpoint="/api/orders"} 312.5
http_request_duration_seconds_count{method="GET",endpoint="/api/orders"} 1547
```

This is the raw text that Prometheus scrapes every 15-30 seconds. Each line is a time series identified by its metric name and labels.

---

## Prometheus Instrumentation — Go Example

```go
package main

import (
    "net/http"
    "github.com/prometheus/client_golang/prometheus"
    "github.com/prometheus/client_golang/prometheus/promhttp"
)

var (
    requestCount = prometheus.NewCounterVec(
        prometheus.CounterOpts{
            Name: "http_requests_total",
            Help: "Total HTTP requests",
        },
        []string{"method", "endpoint", "status"},
    )

    requestLatency = prometheus.NewHistogramVec(
        prometheus.HistogramOpts{
            Name:    "http_request_duration_seconds",
            Help:    "HTTP request latency",
            Buckets: prometheus.DefBuckets,
        },
        []string{"method", "endpoint"},
    )
)

func init() {
    prometheus.MustRegister(requestCount, requestLatency)
}

func main() {
    // Your app routes here...

    // Expose /metrics endpoint for Prometheus to scrape
    http.Handle("/metrics", promhttp.Handler())
    http.ListenAndServe(":8080", nil)
}
```

---

## OpenTelemetry Instrumentation

OpenTelemetry takes a different approach from Prometheus — instead of exposing an endpoint and waiting to be scraped, OTel **pushes** telemetry to a Collector (or directly to a backend).

**Key difference:**
```
Prometheus:     App ──/metrics──► Prometheus pulls
OpenTelemetry:  App ──OTLP push──► Collector ──► Any backend
```

**OTel covers all three signals** (metrics + traces + logs) with a single SDK, while Prometheus only handles metrics.

### Auto-Instrumentation (Zero Code Changes)

Most web frameworks can be auto-instrumented — the OTel agent intercepts HTTP calls, database queries, and gRPC calls automatically:

**Java (agent JAR):**
```bash
java -javaagent:opentelemetry-javaagent.jar \
  -Dotel.service.name=order-service \
  -Dotel.exporter.otlp.endpoint=http://otel-collector:4317 \
  -jar myapp.jar
```

**Python:**
```bash
pip install opentelemetry-distro opentelemetry-exporter-otlp
opentelemetry-bootstrap -a install     # auto-install framework instrumentors

OTEL_SERVICE_NAME=order-service \
OTEL_EXPORTER_OTLP_ENDPOINT=http://otel-collector:4317 \
opentelemetry-instrument python app.py
```

**Node.js:**
```bash
npm install @opentelemetry/auto-instrumentations-node
OTEL_SERVICE_NAME=order-service \
OTEL_EXPORTER_OTLP_ENDPOINT=http://otel-collector:4317 \
node --require @opentelemetry/auto-instrumentations-node/register app.js
```

Auto-instrumentation captures: HTTP request/response metrics, database query traces, gRPC call spans, and framework-specific events — with zero application code changes.

---

## OTel Manual Instrumentation — Python Example

When auto-instrumentation isn't enough (custom business metrics, domain-specific spans):

```python
from opentelemetry import trace, metrics
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.metrics import MeterProvider
from opentelemetry.exporter.otlp.proto.grpc.trace_exporter import OTLPSpanExporter
from opentelemetry.exporter.otlp.proto.grpc.metric_exporter import OTLPMetricExporter

# Setup (typically in app startup)
trace.set_tracer_provider(TracerProvider())
trace.get_tracer_provider().add_span_processor(
    BatchSpanProcessor(OTLPSpanExporter(endpoint="otel-collector:4317"))
)

tracer = trace.get_tracer("order-service")
meter = metrics.get_meter("order-service")

# Custom business metric
orders_placed = meter.create_counter(
    "orders_placed_total",
    description="Total orders placed",
    unit="1"
)

# Custom trace span
def place_order(order):
    with tracer.start_as_current_span("place_order") as span:
        span.set_attribute("order.id", order.id)
        span.set_attribute("order.total", order.total)
        span.set_attribute("order.items", len(order.items))

        validate_inventory(order)     # auto-creates child span if instrumented
        charge_payment(order)         # auto-creates child span if instrumented

        orders_placed.add(1, {"payment_method": order.payment_method})
        return order
```

This produces both a custom metric (`orders_placed_total`) and a trace span (`place_order`) with business context that auto-instrumentation alone cannot capture.

---

## Prometheus vs OTel Instrumentation — When to Use Which

| Aspect | Prometheus Client | OpenTelemetry SDK |
|--------|------------------|-------------------|
| **Signals** | Metrics only | Metrics + Traces + Logs |
| **Model** | Pull (expose `/metrics`) | Push (send to Collector) |
| **Backend lock-in** | Prometheus-specific format | Vendor-neutral (OTLP) |
| **Auto-instrumentation** | No (manual only) | Yes (agent-based) |
| **Maturity** | Battle-tested, very stable | GA for traces/metrics, maturing for logs |
| **K8s ecosystem** | Deep (ServiceMonitor, kube-prometheus-stack) | Growing (OTel Operator) |
| **Best for** | Infrastructure/platform teams already on Prometheus | Greenfield apps, multi-backend environments, when you need tracing |

**Practical Guidance:**
- **Already have Prometheus?** Keep using Prometheus client libraries for metrics. Add OTel SDK for tracing.
- **New application?** Use OTel SDK for everything — it can export metrics in Prometheus format via the Collector's Prometheus exporter.
- **Using Datadog/Dynatrace/Cloud Ops?** Use OTel SDK — these platforms all accept OTLP natively, so you instrument once and switch backends freely.
- **Both can coexist** — many teams use Prometheus client for infrastructure metrics and OTel SDK for application traces in the same cluster.

---

## OpenTelemetry (OTel)

A **CNCF graduated project** providing a vendor-neutral observability framework. Created by merging two earlier projects — OpenTracing and OpenCensus — into a single standard.

> **Analogy:** OpenTelemetry is like a universal power adapter. Your app speaks one "language" (OTLP), and the adapter (Collector) converts it to whatever plug your destination requires — Prometheus, Jaeger, Datadog, Dynatrace, or any other backend.

**Three Signal Types:** Traces, Metrics, Logs

---

## OpenTelemetry - Architecture

```
┌─────────────────────┐
│    Your Application  │
│                      │
│  OTel SDK            │
│  (auto or manual     │
│   instrumentation)   │
└──────────┬───────────┘
           │ OTLP (gRPC/HTTP)
           ▼
┌─────────────────────────────────────────────┐
│          OTel Collector                     │
│                                             │
│  Receivers ──► Processors ──► Exporters     │
│  (OTLP,        (batch,        (Prometheus,  │
│   Jaeger,       filter,        Jaeger,      │
│   Zipkin)       sample)        OTLP,        │
│                                Datadog,     │
│                                Dynatrace,   │
│                                Cloud Ops)   │
└─────────────────────────────────────────────┘
           │                    │
     ┌─────┘                    └─────┐
     ▼                                ▼
┌──────────┐                   ┌──────────────┐
│Prometheus│                   │ Datadog /    │
│+ Grafana │                   │ Dynatrace /  │
│          │                   │ Cloud Ops    │
└──────────┘                   └──────────────┘
```

---

## OpenTelemetry - Key Components

**SDKs (Instrumentation):**
- Available for: Go, Java, Python, Node.js, .NET, Rust, and more
- **Auto-instrumentation** — inject at runtime, zero code changes (Java agent, Python `opentelemetry-instrument`, K8s OTel Operator)
- **Manual instrumentation** — add spans, metrics, and log enrichment in your code for custom business logic

**Collector:**
- A vendor-agnostic proxy that receives, processes, and exports telemetry
- **Receivers** — accept data (OTLP, Jaeger, Prometheus scrape, Zipkin, etc.)
- **Processors** — batch, filter, sample, enrich, transform
- **Exporters** — send to backends (Prometheus, Jaeger, OTLP, Datadog, Dynatrace, Google Cloud, etc.)
- Deployed as DaemonSet (per-node) or Deployment (cluster-level gateway)

**OTLP (OpenTelemetry Protocol):**
- The native wire protocol for OTel — supports all three signal types
- gRPC and HTTP/protobuf transports
- Increasingly supported as a native ingest format by backends (Grafana, Datadog, Dynatrace, Google Cloud)

---

## OpenTelemetry - Auto-Instrumentation in Kubernetes

The **OpenTelemetry Operator** for Kubernetes can automatically inject instrumentation into pods — no application code changes required.

```yaml
# Install the OTel Operator
helm install opentelemetry-operator open-telemetry/opentelemetry-operator

# Create an Instrumentation resource
apiVersion: opentelemetry.io/v1alpha1
kind: Instrumentation
metadata:
  name: auto-instrumentation
  namespace: production
spec:
  exporter:
    endpoint: http://otel-collector.observability:4317
  propagators:
    - tracecontext
    - baggage
  sampler:
    type: parentbased_traceidratio
    argument: "0.25"        # sample 25% of traces
  java:
    image: ghcr.io/open-telemetry/opentelemetry-operator/autoinstrumentation-java:latest
  python:
    image: ghcr.io/open-telemetry/opentelemetry-operator/autoinstrumentation-python:latest
  nodejs:
    image: ghcr.io/open-telemetry/opentelemetry-operator/autoinstrumentation-nodejs:latest
```

**Inject into a Deployment by adding an annotation:**
```yaml
metadata:
  annotations:
    instrumentation.opentelemetry.io/inject-java: "true"      # for Java apps
    # instrumentation.opentelemetry.io/inject-python: "true"   # for Python apps
    # instrumentation.opentelemetry.io/inject-nodejs: "true"   # for Node.js apps
```

The Operator's mutating webhook injects a sidecar init container that adds the OTel agent to your app at startup — similar to how Istio injects Envoy sidecars.

---

## OpenTelemetry - Distributed Tracing

Traces follow a request as it travels across multiple services — the signal that metrics and logs cannot provide alone.

```
User request
     │
     ▼
┌─────────────────────────────────────────────────────────────┐
│  Trace: abc123                                              │
│                                                             │
│  ├── Span: API Gateway        (12ms)                        │
│  │   ├── Span: Auth Service   (3ms)                         │
│  │   └── Span: Order Service  (8ms)                         │
│  │       ├── Span: Inventory  (2ms)                         │
│  │       └── Span: Payment    (5ms)  ◄── bottleneck here    │
│  └── Total: 12ms                                            │
└─────────────────────────────────────────────────────────────┘
```

**Key Concepts:**
- **Trace** — the full journey of a request across services
- **Span** — a single operation within a trace (one service, one function call)
- **Context propagation** — passing trace IDs across service boundaries via HTTP headers (`traceparent`)
- **Sampling** — controlling what percentage of traces are recorded (100% is expensive at scale)

**Trace Backends:**
- Jaeger (CNCF graduated) — open-source, self-hosted
- Grafana Tempo — pairs with Grafana, uses object storage
- Cloud-native: Google Cloud Trace, AWS X-Ray, Azure Monitor

---

## Observability Platforms - Commercial & Cloud-Native

While Prometheus + Grafana + Loki is the open-source standard, production environments often use managed platforms for scale, correlation, and reduced operational burden.

### Cloud Provider Solutions

| Platform | Provider | Strengths |
|----------|----------|-----------|
| **Google Cloud Operations** (Cloud Monitoring + Cloud Logging + Cloud Trace) | GCP | Native GKE integration, auto-collected metrics, Monitoring Query Language (MQL), no agent for GKE system metrics |
| **Amazon CloudWatch** + **AWS X-Ray** | AWS | Native EKS integration, Container Insights, Embedded Metrics Format, X-Ray for tracing |
| **Azure Monitor** + **Application Insights** | Azure | Native AKS integration, Container Insights, KQL query language, Application Insights for APM |

### Third-Party Platforms

| Platform | Key Strengths |
|----------|--------------|
| **Datadog** | Unified metrics/logs/traces/APM, extensive K8s integration (Datadog Agent DaemonSet), 800+ integrations, AI-powered root cause analysis |
| **Dynatrace** | Full-stack auto-instrumentation (OneAgent), automatic topology mapping, Davis AI engine for anomaly detection, strong enterprise support |
| **New Relic** | Full-stack observability, generous free tier, K8s cluster explorer, NRQL query language |
| **Splunk** (+ SignalFx) | Industry-leading log analytics, real-time streaming metrics, strong compliance/security use cases |
| **Elastic** (ELK Stack) | Elasticsearch + Kibana for logs, Elastic APM for traces, self-hosted or cloud, powerful full-text search |
| **Grafana Cloud** | Managed Prometheus, Loki, Tempo, and Grafana — the open-source stack without the operational burden |

---

## Choosing an Observability Strategy

```
                    Open Source                  Managed / Commercial
                    ───────────                  ─────────────────────
Metrics:           Prometheus                   Datadog, Dynatrace, Cloud Monitoring
Logs:              Grafana Loki                 Splunk, Elastic, Cloud Logging
Traces:            Jaeger, Tempo                Datadog APM, Dynatrace, Cloud Trace
Dashboards:        Grafana                      Datadog, Dynatrace, Cloud Console
Alerting:          Alertmanager                 PagerDuty integration (all platforms)
```

**Decision Factors:**
- **Cost** — open-source is free to run but costs engineer time to operate; commercial platforms charge per host/GB/event
- **Scale** — Prometheus works well to ~10M time series; beyond that, consider Thanos, Cortex, or a managed platform
- **Correlation** — commercial platforms (Datadog, Dynatrace) correlate metrics + logs + traces in a single pane; open-source requires Grafana with multiple data sources
- **Compliance** — some industries require specific log retention, audit trails, or data residency that managed platforms handle out of the box
- **Team size** — small teams benefit from managed platforms; large platform teams can justify operating the open-source stack

**Best Practice:** Regardless of backend, **instrument with OpenTelemetry**. OTel SDKs and the Collector give you the freedom to switch backends without re-instrumenting your applications.

---

## Google Cloud Operations for GKE (Deep Dive)

Since this course uses GKE, here's how Google Cloud's native observability works:

**Auto-collected (no agent needed):**
- System metrics (CPU, memory, disk, network) for nodes and pods
- Kubernetes metadata (pod status, container restarts, node conditions)
- Control plane logs (API server, scheduler, controller manager)
- Audit logs

**Requires configuration:**
- Application logs — written to stdout/stderr are automatically collected by the GKE logging agent
- Custom metrics — expose a Prometheus `/metrics` endpoint; Google Cloud Managed Service for Prometheus scrapes it
- Custom traces — instrument with OpenTelemetry, export to Cloud Trace

**Google Cloud Managed Service for Prometheus:**
- Drop-in replacement for self-managed Prometheus
- Uses the same PromQL, ServiceMonitors, and recording rules
- Data stored in Google Cloud (Monarch) — scales without managing TSDB
- Query from Grafana (via the Managed Prometheus data source) or Cloud Monitoring

```bash
# Enable managed collection on a GKE cluster
gcloud container clusters update my-cluster \
  --enable-managed-prometheus \
  --region us-central1
```

Your existing `ServiceMonitor` and `PodMonitor` CRDs continue to work — no migration required.

---

## Key Takeaways

- **Instrumentation** is the act of adding sensors to your application so observability tools have something to read — without it, you only see infrastructure metrics.
- **Prometheus client libraries** use a pull model (expose `/metrics`) and are battle-tested for Kubernetes metrics. Four metric types: Counter, Gauge, Histogram, Summary.
- **OpenTelemetry** is the vendor-neutral standard for instrumentation — instrument once with OTel SDKs, then export to any backend. The OTel Operator can auto-instrument Java, Python, and Node.js apps in Kubernetes with zero code changes.
- **Distributed tracing** is essential for debugging latency in microservice architectures — traces follow a request across service boundaries and reveal which service is the bottleneck.
- **Prometheus and OTel can coexist** — use Prometheus client for infrastructure metrics and OTel SDK for application traces in the same cluster.
- Commercial platforms (Datadog, Dynatrace, Splunk, New Relic) and cloud-native solutions (Google Cloud Operations, CloudWatch, Azure Monitor) provide unified observability with less operational overhead — choose based on cost, scale, and team capacity.
- **GKE users** get auto-collected system metrics and logs for free, and can use Google Cloud Managed Prometheus for a fully managed PromQL-compatible metrics backend.

---

## Review Questions

### Beginner

1. What is the difference between auto-instrumentation and manual instrumentation? When would you use each?
2. Name the four Prometheus metric types and give a real-world example of when you would use each one.
3. What is OpenTelemetry, and how does its push model differ from Prometheus's pull model?
4. What is a trace, what is a span, and how do they relate to each other in a distributed system?
5. Your team is evaluating Datadog vs. the open-source Prometheus + Grafana + Loki stack. Name three factors that would influence this decision.

### Intermediate

1. Your team is building a new Python microservice and needs to track both infrastructure health (CPU, memory) and a custom business metric (orders processed per minute). Compare using the Prometheus client library versus the OpenTelemetry SDK for this use case, including the instrumentation model, what each approach gives you out of the box, and which you would recommend for a system that may switch observability backends in the future.
2. An alert fires indicating high error rates for a microservice. Describe how you would use all three observability pillars in sequence — metrics, logs, and traces — to go from the initial alert to identifying the root cause in a distributed system.
3. You are deploying the OpenTelemetry Operator in a GKE cluster that already has kube-prometheus-stack. Describe how you would configure the OTel Collector to export metrics in Prometheus format so existing ServiceMonitors, dashboards, and alert rules continue to work alongside new OTel-instrumented applications.
