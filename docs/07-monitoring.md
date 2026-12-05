# Phase 7: Monitoring & logging (Prometheus, Grafana, Loki, Alertmanager)

> 🎯 **Phase objective:** know what the app is doing **without** asking it. How many requests per second? How
> many fail? How slow are they? Which version runs where? And when something breaks: get **told** (an
> alert), see **what** broke (a dashboard) and **why** (the logs), in minutes, not when a user complains.
> Everything is installed the Phase 6 way: by Argo CD, from Git.

**Status:** ✅ built and verified on the kind cluster (4–5 Dec 2026): the app exposes metrics, the monitoring stack
runs (23 scrape targets, all up), the app ships its own alerts and dashboard, 2 real incidents caught and
explained, 1 blind spot found and fixed, 12 real problems found and fixed · 👤 still yours: merging the PR, pointing
Argo CD back at `main` (Step 7.8), and switching monitoring on for prod in your next promotion PR

**Legend:** ✅ done · ⏳ waiting · ⚠️ problem found · 👤 you must do this · 🧪 experiment

> New words (metric, time series, label, cardinality, scrape, exporter, counter, gauge, histogram, PromQL,
> rate, percentile, RED method, ServiceMonitor, PrometheusRule, operator, CRD, alert states, Alertmanager,
> receiver, silence, LogQL, runbook…) are explained in **Step 7.1**, and all of them are in the
> [glossary](glossary.md). Owner of this phase: **🤝 shared**: the platform team runs the monitoring stack, the
> app team instruments its code and owns its alerts and dashboard.

---

## 🧭 Programmer or DevOps? How to read this phase

Monitoring is where programmers and DevOps meet again: **only the code knows** what a "request" or a "task" is,
so the programmer writes the measuring. **Only the platform** can collect, store and alert on it for every app.

| Step | Owner | What a programmer should know | What a DevOps engineer takes from it |
|---|---|---|---|
| 7.1 Monitoring in plain words | 🤝 Shared | ⭐ Metrics vs logs vs alerts, the RED method | Pull model, time series, labels, cardinality |
| 7.2 The app measures itself (`/metrics`) | 💻 Programmer | ⭐ 3 metrics, route templates, a separate port | Why the metrics port is not public |
| 7.3 The stack, file by file | 🛠️ DevOps | Where the dashboard and alerts of *your* app live | Operator + CRDs, multi-source Applications, an AppProject for platform software |
| 7.4 Install it from a branch | 🛠️ DevOps | — | ⭐ 8 real problems: a full disk, a broken cluster network, CRDs too big, an immutable disk size, false alarms |
| 7.5 Alerts: rules, tests, Alertmanager | 🤝 Shared | ⭐ How your alerts are written and tested | `for:`, severities, promtool unit tests, receivers |
| 7.6 Grafana: the dashboard, PromQL, LogQL | 🤝 Shared | ⭐ Read the dashboard, write 5 queries | Data sources, provisioning dashboards from Git |
| 7.7 🧪 Two real incidents | 🤝 Shared | ⭐ From alert → dashboard → log line → fix | A blind spot in our own alert, and the deploy it blocked |
| 7.8 👤 Merge, then check | 👤 You | What to expect right after the merge | Switching from a test branch to `main` with a Terraform-managed root |

**Fast reading path:** 7.1 → 7.2 → 7.6 → 7.7. Then 7.4 for the war stories.

---

## Where are we now?

```mermaid
flowchart TD
    P6(["Phase 6: Argo CD ✅<br/>(Git = deploy button)"]) --> A
    A["7.1 Monitoring in plain words"] --> B["7.2 /metrics in the app (port 9000)"]
    B --> C["7.3 gitops/: 1 project + 3 Applications<br/>(kube-prometheus-stack, Loki, Alloy)"]
    C --> D["7.4 Installed from a branch<br/>⚠️ 8 real problems"]
    D --> E["7.5 Alert rules + promtool tests"]
    E --> F["7.6 Grafana dashboard from Git"]
    F --> G["7.7 🧪 Incident A caught · Incident B missed → fixed"]
    G --> H["7.8 👤 merge, root → main, prod in the next promotion"]
    H --> P8(["Phase 8: Azure (AKS)"])

    classDef done fill:#2e7d32,color:#fff
    classDef you fill:#f9a825,color:#000
    class A,B,C,D,E,F,G,P6 done
    class H you
```

### What we end up with

```mermaid
flowchart LR
    subgraph app["namespace taskapi-dev"]
        api["API pod<br/>:8000 /tasks (public)<br/>:9000 /metrics (internal)"]
        sm["ServiceMonitor"]
        pr["PrometheusRule<br/>(4 alerts)"]
        cm["ConfigMap<br/>(dashboard JSON)"]
    end
    subgraph mon["namespace monitoring"]
        prom["Prometheus<br/>stores metrics 3 days"]
        am["Alertmanager"]
        graf["Grafana"]
        loki["Loki<br/>stores logs 3 days"]
        alloy["Alloy"]
        ksm["kube-state-metrics<br/>node-exporter ×3"]
    end
    prom -- "pulls every 30 s" --> api
    prom -- "pulls" --> ksm
    sm -. "tells Prometheus<br/>what to scrape" .-> prom
    pr -. "rules" .-> prom
    prom -- "firing alerts" --> am
    alloy -- "reads pod logs<br/>(Kubernetes API)" --> api
    alloy -- "pushes" --> loki
    cm -. "picked up by sidecar" .-> graf
    graf -- "PromQL" --> prom
    graf -- "LogQL" --> loki
    you["you (browser)"] --> graf & prom & am
```

| Who | Does what | Never does |
|---|---|---|
| **The app** | counts its requests, times them, prints access logs | push anything anywhere (Prometheus comes and reads) |
| **Prometheus** | pulls `/metrics` from every target every 30 s, stores time series, evaluates alert rules | send notifications (that's Alertmanager) |
| **Alertmanager** | groups firing alerts, would send them to Slack/e-mail/…, silences | decide *what* is wrong (rules do) |
| **Alloy** | follows every pod's logs and ships them to Loki | parse or keep logs |
| **Loki** | stores logs, indexed by a few labels only | index the log text (it scans it at query time) |
| **Grafana** | dashboards + exploring metrics and logs | store data (it only queries Prometheus and Loki) |
| **Argo CD** | installs all of the above from Git and keeps it there | — |
| **Terraform** | the `monitoring` namespace + Grafana's admin password | install the monitoring software (Argo CD does) |

### New files in this phase

```
app/taskapi/
└── metrics.py                         ← the 3 metrics, the middleware that fills them, the :9000 server
helm/taskapi/
├── templates/servicemonitor.yaml      ← "Prometheus, scrape my port 9000"
├── templates/prometheusrule.yaml      ← the app's 4 alert rules
├── templates/grafana-dashboard.yaml   ← ConfigMap that carries the dashboard into Grafana
└── files/grafana-dashboard.json       ← the dashboard itself (12 panels)
gitops/
├── apps/
│   ├── project-platform.yaml          ← AppProject "platform": which charts, which namespaces
│   ├── monitoring-kube-prometheus-stack.yaml   ← Prometheus + Alertmanager + Grafana + exporters
│   ├── monitoring-loki.yaml           ← Loki
│   └── monitoring-alloy.yaml          ← Alloy
└── values/monitoring/                 ← OUR settings for those 3 charts
    ├── kube-prometheus-stack.yaml
    ├── loki.yaml
    └── alloy.yaml
terraform/modules/k8s-platform/
└── monitoring.tf                      ← namespace monitoring + the Grafana admin Secret
tests/alerts/
└── taskapi-alerts.test.yaml           ← unit tests for the alert rules (promtool)
docs/
├── 07-monitoring.md                   ← this guide
└── 07-commands.md                     ← one-page command cheat sheet for this phase
```

Changed files:
[`app/taskapi/main.py`](../app/taskapi/main.py), [`config.py`](../app/taskapi/config.py) (metrics middleware + port) ·
[`app/requirements.in`](../app/requirements.in) / `requirements.txt` (`prometheus-client==0.26.0`) ·
[`app/tests/test_unit.py`](../app/tests/test_unit.py) (3 new tests) ·
[`helm/taskapi/`](../helm/taskapi/) chart **0.3.0** (port `metrics` on the Deployment and Service, a `monitoring:`
block in the values, on in dev, off in prod for now) ·
[`terraform/local/platform/`](../terraform/local/platform/) (`monitoring_namespace = "monitoring"`, provider `random`) ·
[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) (alert-rule checks, kubeconform on `gitops/apps`) ·
[`scripts/ci-local.sh`](../scripts/ci-local.sh) (same checks + `compose run --build`).

---

## Step 7.1: Monitoring in plain words

### 🎯 Objective
Understand the three kinds of signals, the tools, and every new word, before touching anything.

### 📚 Concept: metrics, logs, alerts (and what each is for)

| | **Metrics** | **Logs** | **Alerts** |
|---|---|---|---|
| What | numbers over time: `requests = 1 543` at 10:00:00, `1 601` at 10:00:30 … | text lines the app prints: `GET /tasks 500` + a stack trace | a rule on metrics: "error rate > 5 % for 2 min" → someone is told |
| Answers | **is** something wrong? how much? since when? | **why** is it wrong? | **who** must look, **now** |
| Cost | tiny (a number per 30 s per series) | big (every line is stored) | — |
| Our tool | Prometheus | Loki (+ Alloy to collect) | Prometheus rules → Alertmanager |
| Looked at in | Grafana dashboards | Grafana "Explore" / logs panel | Alertmanager UI (later: Slack, phone) |

A typical incident uses all three, in this order: **alert** ("errors in dev!") → **dashboard** (since 22:40,
only `/tasks`, all pods) → **logs** (`relation "tasks" does not exist`) → fix. Step 7.7 does exactly that.

> A fourth signal, **traces** (one request followed through many services), matters when there are many
> services. We have one API and one database, so we skip it; the tool would be Grafana Tempo or Jaeger with
> OpenTelemetry.

### 📚 Concept: Prometheus **pulls**

Most people expect the app to *send* its numbers somewhere. Prometheus does the opposite: every 30 s it
**calls** `GET /metrics` on each **target** and reads plain text like this:

```
http_requests_total{method="GET",route="/tasks",status="200"} 284.0
http_requests_total{method="GET",route="/tasks/{task_id}",status="404"} 71.0
```

Each line = one **time series**: a name, some **labels** (`key="value"`), and the current value. Prometheus
writes down the value with a timestamp every scrape. Why pull?
- Prometheus knows the list of targets, so **"a target doesn't answer" is itself a signal** (`up == 0`).
- The app needs no address, credentials or retry logic for a monitoring server.
- A program that measures something it doesn't own (Linux, Postgres, Kubernetes) is called an **exporter**:
  a small HTTP server that translates that thing's numbers into this text format. We get two from the chart:
  **node-exporter** (each node's CPU, memory, disk) and **kube-state-metrics** (Kubernetes objects: "deployment
  taskapi wants 1 pod, has 0 available").

### 📚 Concept: counter, gauge, histogram

| Type | Goes | Example | You almost always query it with |
|---|---|---|---|
| **Counter** | only **up** (resets to 0 when the process restarts) | `http_requests_total` | `rate(x[5m])`: per-second increase over the last 5 min |
| **Gauge** | up and down | `kube_deployment_status_replicas_available`, memory used | the value itself, `avg`, `max` |
| **Histogram** | a set of counters, one per duration **bucket** (≤ 5 ms, ≤ 10 ms, … ≤ 5 s) | `http_request_duration_seconds_bucket` | `histogram_quantile(0.95, …)`: the **p95** |

**p95 = 0.36 s** means: 95 % of requests were faster than 0.36 s, 5 % slower. Averages hide the slow ones
(9 requests at 10 ms + 1 at 3 s average 0.3 s, which describes nobody), so latency is always given as
**percentiles**: p50 (the typical user), p95, p99 (the unlucky ones).

### 📚 Concept: the RED method (what to measure for a service)

For every service that answers requests, measure three things:
- **R**ate: requests per second
- **E**rrors: how many of them fail (here: HTTP 5xx)
- **D**uration: how long they take (p95)

With these three you can answer "is it OK for users?" for *any* HTTP service. The app's dashboard (Step 7.6)
and its alerts (Step 7.5) are built on exactly these.

### 📚 Concept: labels and **cardinality**

Each distinct combination of label values is **one more time series** (memory, disk, query time). Labels with
a few values (`method`, `status`, `route` *template*) are fine. A label with **unbounded** values (user id,
the real path `/tasks/17`, `/tasks/18`, …) creates a new series for every value, forever: a **cardinality
explosion**, the classic way to kill a Prometheus. That's why our `route` label holds the route **template**
(`/tasks/{task_id}`) and unknown paths all share `route="unmatched"`.

### 📚 Concept: the words of this phase

| Word | Meaning here |
|---|---|
| **scrape** | one `GET /metrics` by Prometheus; **scrape interval** = how often (30 s) |
| **target** | one endpoint Prometheus scrapes (a pod's port 9000, a node-exporter…). `up{…}` = 1 if the last scrape worked |
| **PromQL** | Prometheus' query language: `sum by (route) (rate(http_requests_total[5m]))` |
| **recording/alerting rule** | a PromQL expression Prometheus evaluates every 30 s; an alerting rule fires when it returns something |
| **operator** | a program in the cluster that turns *custom* objects into real ones. The **Prometheus Operator** turns a `Prometheus` object into a StatefulSet, and `ServiceMonitor`/`PrometheusRule` objects into Prometheus config |
| **CRD** (Custom Resource Definition) | teaches Kubernetes a new object type (`ServiceMonitor`, `PrometheusRule`, `Prometheus`…) |
| **ServiceMonitor** | "scrape the pods behind *this* Service, port `metrics`, path `/metrics`, every 30 s". Lives next to the app, written by the app team |
| **PrometheusRule** | a list of alert rules, as a Kubernetes object. Lives next to the app too |
| **alert states** | **inactive** (condition false) → **pending** (true, but not yet for `for:` minutes) → **firing** (true long enough, sent to Alertmanager) → back to inactive = **resolved** |
| **Alertmanager** | receives firing alerts, **groups** them (100 pods down = 1 message), **routes** them to a **receiver** (Slack, e-mail, PagerDuty…), and applies **silences** ("mute this for 2 h, we know") |
| **LogQL** | Loki's query language: `{namespace="taskapi-dev"} \|= "error"` |
| **runbook** | a short page "this alert fired: what it means, what to check, how to fix". Each alert links to one |
| **retention** | how long data is kept (ours: 3 days, both metrics and logs) |

### 🛠️ Tools

| Tool | Version | Installed by |
|---|---|---|
| **kube-prometheus-stack** (Helm chart) | 94.4.1 | Argo CD. Contains: Prometheus Operator v0.95.2, **Prometheus v3.16.0**, **Alertmanager v0.35.1**, **Grafana 13.3.2**, kube-state-metrics v2.20.0, node-exporter v1.13.1, ~150 ready-made alert rules and ~30 dashboards for Kubernetes itself |
| **Loki** (Helm chart) | 7.7.0 (Loki 3.6.11) | Argo CD |
| **Alloy** (Helm chart) | 1.16.0 (Alloy v1.22.0) | Argo CD. Grafana's collector; replaces Promtail, which Grafana deprecated |
| **prometheus-client** (Python) | 0.26.0 | `requirements.txt` |
| **promtool** | from `prom/prometheus:v3.16.0` | CI + `ci-local.sh` (Docker image) |

---

## Step 7.2: The app measures itself (`/metrics`)

### 🎯 Objective
The API counts and times every request and serves the numbers on `http://<pod>:9000/metrics`, **not** on the
public port 8000.

### 📄 File: [`app/taskapi/metrics.py`](../app/taskapi/metrics.py)

Three metrics, one middleware, one server:

```python
REQUESTS = Counter("http_requests_total", "...", ["method", "route", "status"])
LATENCY  = Histogram("http_request_duration_seconds", "...", ["method", "route"],
                     buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0))
BUILD    = Info("taskapi_build", "Version of the running Task API.")   # → taskapi_build_info{version="sha-…"} 1
```

- **`route_of(request)`** reads the route **template** that FastAPI matched (`/tasks/{task_id}`), or
  `"unmatched"` for unknown paths (cardinality, Step 7.1).
- **`record_request`** is an HTTP **middleware**: code that runs around *every* request. It starts a timer,
  calls the endpoint, then counts the request with its status and records the duration. `status` starts at
  **500**: if the endpoint raises (database down), the request is still counted, as the 500 the user gets.
- **`start_metrics_server(port)`** starts prometheus-client's own little HTTP server on port 9000, in a
  background thread, when the app starts (FastAPI's `lifespan` in [`main.py`](../app/taskapi/main.py)).
  `APP_METRICS_PORT=0` turns it off ([`config.py`](../app/taskapi/config.py)).
- **`taskapi_build_info{version=…} 1`**: the version as a label. The dashboard shows which version each pod
  runs, and "errors started" can be lined up with "new version deployed".

### ❓ Why a separate port (9000) and not `/metrics` next to `/tasks`?

The Gateway's HTTPRoute only forwards to the Service's port 80 → pod port 8000. Port 9000 is reachable
**inside** the cluster (Prometheus) but **not from outside**. Metrics leak a lot (all routes, traffic volumes,
versions) and nobody outside needs them. The Deployment and the Service of chart 0.3.0 declare the port
`metrics: 9000`, the HTTPRoute is unchanged.

### ❓ Why the bucket boundaries 5 ms … 5 s?

A histogram can only answer "what's the p95" **between** two bucket boundaries, so the buckets must surround the
numbers you care about. Our alert threshold is 0.5 s, so there are boundaries at 0.25, 0.5 and 1.0. Each bucket is one
more time series per route, so 10 is plenty.

### ⌨️ Commands (and the 3 new unit tests)

```bash
cd app
docker compose run --build --rm tests           # lint + unit + integration tests in containers (Phase 1)
```

The 3 new tests in [`app/tests/test_unit.py`](../app/tests/test_unit.py):
- `test_metrics_count_requests_by_route_template`: two calls to `/tasks/1` and `/tasks/2` add 2 to **one**
  series `route="/tasks/{task_id}"`, not two series.
- `test_metrics_unknown_paths_share_one_label`: `/nope` and `/also-nope` both land in `route="unmatched"`.
- `test_metrics_exposition_has_build_info_and_histogram`: the text output contains `taskapi_build_info` and
  the histogram buckets.

### 📤 Output (real)

```
All checks passed!
11 files already formatted
9 passed, 6 deselected in 3.16s          ← unit tests (6 integration tests run separately)
============================== 15 passed in 3.98s ==============================
```

Then the real container, from outside:

```
up after 7s: {"status":"ok","version":"local-phase7"}
port 8000 /metrics → 404                  ← not on the public port: good
port 9000 /metrics:
http_requests_total{method="GET",route="/health",status="200"} 3.0
http_requests_total{method="GET",route="/tasks/search",status="422"} 1.0
http_requests_total{method="GET",route="unmatched",status="404"} 2.0
http_request_duration_seconds_count{method="GET",route="/health"} 3.0
taskapi_build_info{version="local-phase7"} 1.0
```

### ⚠️ Real problem #1: the tests ran against an old image

The first run printed **12 passed**, but there were 15 tests. `docker compose run tests` reuses the image
`tests` **as built last time** if it exists; the new test file was not in it. Nothing failed, so it looked
green. Fix, here and in [`scripts/ci-local.sh`](../scripts/ci-local.sh):

```bash
docker compose run --build --rm tests     # --build: rebuild first (fast thanks to the layer cache)
```

Lesson: **count your tests**. "Green" with fewer tests than you wrote is not green. CI on GitHub always builds
from scratch, so it never had this problem: one more reason to run CI, not just local checks.

> Small one: `ruff format --check` failed once (an extra blank line before `@asynccontextmanager`). `ruff format`
> fixes it; CI runs the same check (Phase 2).

---

## Step 7.3: The monitoring stack, file by file

### 🎯 Objective
Know which file decides what, before installing anything.

### 📄 [`terraform/modules/k8s-platform/monitoring.tf`](../terraform/modules/k8s-platform/monitoring.tf): namespace + Grafana password

| Resource | What | Why in Terraform and not in Git/Argo CD |
|---|---|---|
| `kubernetes_namespace_v1.monitoring` | namespace `monitoring` with labels `pod-security…/enforce=privileged`, `warn=baseline`, `gateway-access=true` | the namespace's **security level** is a platform decision. **privileged**: node-exporter must read the node itself (host network, host PID, `/proc`, `/sys`), which *restricted* and *baseline* forbid. `warn=baseline` still prints a warning for everything else that needs more than baseline |
| `random_password.grafana_admin` + `kubernetes_secret_v1.grafana_admin` | Secret `grafana-admin` (`admin-user`, `admin-password`, 32 chars) | a password made **inside** a chart would be re-generated on every Argo CD render (the Phase 6 database-password trap, Step 6.4). Terraform makes it once and keeps it in its state |

All three behind `var.monitoring_namespace` (`null` → not created). In
[`terraform/local/platform/main.tf`](../terraform/local/platform/main.tf): `monitoring_namespace = "monitoring"`.
The provider `hashicorp/random` (`= 3.9.1`) is new, so `.terraform.lock.hcl` changed too.

### 📄 [`gitops/apps/project-platform.yaml`](../gitops/apps/project-platform.yaml): a second fence

The Phase 6 project `taskapi` forbids cluster-wide objects. Monitoring software **needs** some: CRDs
(new object types), ClusterRoles (Prometheus reads pods in every namespace), webhooks (the operator checks
`PrometheusRule` objects before they are stored). So it gets its own project:

| Setting | Value | Meaning |
|---|---|---|
| `sourceRepos` | our repo, `prometheus-community.github.io/helm-charts`, `grafana.github.io/helm-charts` | charts only from these 3 places |
| `destinations` | namespaces `monitoring`, `kube-system` | nowhere else (`kube-system`: the chart adds Services there to find the kubelets) |
| `clusterResourceWhitelist` | CRD, ClusterRole, ClusterRoleBinding, Mutating/ValidatingWebhookConfiguration | the **only** cluster-wide kinds allowed |

Sync wave **-1**: the project exists before the Applications that use it.

### 📄 The 3 Applications: chart from its publisher, settings from our repo

[`monitoring-loki.yaml`](../gitops/apps/monitoring-loki.yaml) (the other two are the same shape):

```yaml
spec:
  project: platform
  sources:                                   # TWO sources ("multi-source Application")
    - repoURL: https://grafana.github.io/helm-charts
      chart: loki
      targetRevision: 7.7.0                  # the chart version, pinned. Upgrade = change this in a PR
      helm:
        releaseName: loki
        valueFiles:
          - $values/gitops/values/monitoring/loki.yaml   # "$values" = the source below
    - repoURL: https://github.com/valinfernanda/devops-project.git
      targetRevision: main
      ref: values                            # gives this source the name "values"
  destination: { namespace: monitoring }
  syncPolicy: { automated: { prune: true, selfHeal: true }, syncOptions: [FailOnSharedResource=true] }
```

Why two sources? Our app chart lives in our repo, but these charts are **someone else's**. We don't copy them
(we would have to update the copy by hand); we point at the publisher's Helm repository, pinned to one version,
and keep only **our differences** in our repo.

| Application | Chart (version) | Release name | Wave | Extra |
|---|---|---|---|---|
| `kube-prometheus-stack` | prometheus-community/kube-prometheus-stack **94.4.1** | `kps` (short: it prefixes every object name) | 0 | `ServerSideApply=true` (Step 7.4, problem #6) |
| `loki` | grafana/loki **7.7.0** | `loki` | 0 | — |
| `alloy` | grafana/alloy **1.16.0** | `alloy` | 1 | after Loki: it pushes to it |

> ❓ **Why 94.4.1 and not the newest?** On 4 Dec 2026 the chart released **94.4.2 and 94.5.0 on the same day**.
> A version released hours ago has had no users yet; its bugs are still unknown. We take the newest one that has
> been out for a while (a "cool-down" rule many teams use for dependencies) and upgrade later, by PR.

### 📄 [`gitops/values/monitoring/kube-prometheus-stack.yaml`](../gitops/values/monitoring/kube-prometheus-stack.yaml)

Only what differs from the chart's defaults:

| Setting | Value | Why |
|---|---|---|
| `prometheus.prometheusSpec.serviceMonitorSelectorNilUsesHelmValues` (+ `podMonitor…`, `rule…`) | `false` | by default this Prometheus only reads ServiceMonitors/rules labelled `release=kps` (its own). Ours live in the app namespaces → read **all** of them |
| `retention` / `retentionSize` | `3d` / `1500MB` | whatever is hit first. A laptop disk, and Docker's disk on D: filled up once (problem #2) |
| `storageSpec` … `storage: 2Gi` | a disk (PVC) | metrics survive a Prometheus restart (default: `emptyDir`, lost on restart) |
| `resources` | requests 200m CPU / 512Mi, limit 1536Mi | measured use: ~380 MiB |
| `route.main` (Prometheus, Alertmanager, Grafana) | `prometheus.localhost`, `alertmanager.localhost`, `grafana.localhost` on Gateway `main` | the UIs on <http://…localhost:8090>, like Argo CD |
| `grafana.admin.existingSecret` | `grafana-admin` | the Terraform-made Secret |
| `grafana.sidecar.dashboards.searchNamespace` | `ALL` | pick up dashboard ConfigMaps from **every** namespace (the app ships its own) |
| `grafana.additionalDataSources` | Loki, uid `loki`, `http://loki.monitoring.svc.cluster.local:3100` | Prometheus is added automatically (uid `prometheus`) |
| `kubeControllerManager`, `kubeScheduler`, `kubeEtcd`, `kubeProxy` | `enabled: false` | kind hides them (problem #7) |

> ⚠️ **Lab only:** Prometheus and Alertmanager have **no login**. Anyone who can reach
> `prometheus.localhost:8090` can query everything. On a real cluster they sit behind single sign-on
> (e.g. oauth2-proxy) or are not exposed at all.

### 📄 [`gitops/values/monitoring/loki.yaml`](../gitops/values/monitoring/loki.yaml)

- **`deploymentMode: SingleBinary`**: one process does everything (receive, store, query). The chart's default
  splits Loki into ~10 services for big clusters. `read/write/backend.replicas: 0` switches those off.
- **`storage.type: filesystem`**, `singleBinary.persistence.size: 2Gi`: logs on a disk. Production puts them in
  object storage (Azure Blob / S3), which is cheap and unlimited.
- **`schemaConfig` v13 / tsdb from 2024-04-01**: the index format. Required; the date only says "from when".
- **`retention_period: 72h`** + `compactor.retention_enabled: true`: 3 days, and the compactor actually
  **deletes** older logs (without it, retention is only a promise).
- **`auth_enabled: false`**: one tenant. (Multi-tenant Loki wants an `X-Scope-OrgID` header on every call.)
- Off because a laptop doesn't need them: `chunksCache` and `resultsCache` (memcached), `lokiCanary` (writes
  test logs), `test`, `gateway` (nginx in front of Loki).

### 📄 [`gitops/values/monitoring/alloy.yaml`](../gitops/values/monitoring/alloy.yaml)

One Alloy pod (**Deployment**, not one per node) that reads logs **through the Kubernetes API**, like
`kubectl logs`, so it needs no access to the nodes' disks. Its config, a small pipeline:

```
discovery.kubernetes "pods"      → find every pod (watches the API)
discovery.relabel "pods"         → keep 4 labels: namespace, pod, container, app
loki.source.kubernetes "pods"    → follow their logs
loki.write "default"             → push to http://loki.monitoring.svc.cluster.local:3100/loki/api/v1/push
```

Why only 4 labels? Loki indexes **labels only**; the text is searched at query time (`|= "error"`). Few labels
= small index = cheap. (Big clusters run Alloy as a **DaemonSet** reading `/var/log/pods` on each node; that
scales better than one pod pulling everything through the API server.)

### 📄 The app's part: chart 0.3.0, `monitoring:` in the values

```yaml
# helm/taskapi/values.yaml (defaults: everything OFF; a chart must install on a cluster without Prometheus)
monitoring:
  serviceMonitor: { enabled: false, interval: 30s }
  alerts:         { enabled: false, errorRatioPercent: 5, latencyP95Seconds: 0.5 }
  dashboard:      { enabled: false }
```

| Environment | serviceMonitor | alerts | dashboard |
|---|---|---|---|
| dev ([`values-dev.yaml`](../helm/taskapi/values-dev.yaml)) | ✅ | ✅ | ✅ |
| prod ([`values-prod.yaml`](../helm/taskapi/values-prod.yaml)) | ❌ for now | ❌ for now | ❌ (dev's dashboard shows prod too) |

- **Why off in prod for now?** prod runs an image from **before** this phase: it has no `/metrics`. A
  ServiceMonitor would find nothing and `TaskapiDown` would fire for prod all the time. Turn both on in the
  **same PR** that promotes an image with `/metrics` (Step 7.8).
- **Why only one dashboard?** It has a `namespace` drop-down (dev / prod). Two ConfigMaps with the same
  dashboard uid would fight inside Grafana.

[`templates/servicemonitor.yaml`](../helm/taskapi/templates/servicemonitor.yaml): selects the app's Service by
its labels, endpoint port `metrics`, path `/metrics`, `interval: 30s`. The annotation
`argocd.argoproj.io/sync-options: SkipDryRunOnMissingResource=true` lets Argo CD sync the app even on a cluster
where the `ServiceMonitor` type doesn't exist yet (otherwise the dry run fails: "no matches for kind
ServiceMonitor").

[`templates/grafana-dashboard.yaml`](../helm/taskapi/templates/grafana-dashboard.yaml): a ConfigMap with the
label **`grafana_dashboard: "1"`** and the JSON from
[`files/grafana-dashboard.json`](../helm/taskapi/files/grafana-dashboard.json). Grafana's **sidecar** (a helper
container in the Grafana pod) watches for that label in all namespaces and loads the dashboard. Dashboard =
code: reviewed in a PR, never lost when Grafana restarts.

The alert rules ([`templates/prometheusrule.yaml`](../helm/taskapi/templates/prometheusrule.yaml)) are Step 7.5.

---

## Step 7.4: Install it from a branch (8 real problems)

### 🎯 Objective
The whole stack Synced + Healthy, every scrape target up, no alert firing for no reason. Tested from the branch
`feat/phase7-monitoring` before merging, like Phase 6 (Step 6.4).

### ⌨️ Commands

```bash
# 1. the namespace + Grafana Secret (from a checkout of THIS branch: the state lives in that folder, see the warning)
terraform -chdir=terraform/local/platform init -upgrade      # new provider: random
terraform -chdir=terraform/local/platform apply -var gitops_revision=feat/phase7-monitoring

# 2. the Applications on the branch name the branch too (TEMPORARY lines, back to "main" before merging):
#    gitops/apps/monitoring-*.yaml and taskapi-dev.yaml: targetRevision: feat/phase7-monitoring

# 3. dev needs an image WITH /metrics, which isn't on GHCR before the merge → build it and copy it into kind
docker build -t ghcr.io/valinfernanda/taskapi:local-phase7 app
kind load docker-image ghcr.io/valinfernanda/taskapi:local-phase7 --name devops-lab
#    values-dev.yaml: tag: local-phase7  (TEMPORARY)
```

`kind load docker-image` copies an image from your Docker into the kind nodes' own image store, so pods can
start it **without a registry**. Handy for testing; never for anything others must reproduce (the image exists
only on your laptop).

### 📤 Output (real)

```
  # module.platform.kubernetes_namespace_v1.monitoring[0] will be created
  # module.platform.kubernetes_secret_v1.grafana_admin[0] will be created
  # module.platform.random_password.grafana_admin[0] will be created
Plan: 3 to add, 0 to change, 0 to destroy.
Apply complete! Resources: 3 added, 0 changed, 0 destroyed.
monitoring   Active   1s    app.kubernetes.io/managed-by=terraform,gateway-access=true,…,pod-security.kubernetes.io/enforce=privileged,pod-security.kubernetes.io/warn=baseline
```

Then root picked up the new files from the branch and Argo CD started installing. And then things broke, one
after another. In the order they happened:

### ⚠️ Real problem #2: drive D: full → Docker Desktop crashed

While Argo CD was installing the stack (its images add up to well over 1 GB; Grafana alone is 490 MB), Docker
Desktop died:

```
service containerd failed: panic detected in containerd: unexpected fault address 0x7caac4401040
fatal error: fault
[signal SIGBUS: bus error code=0x2 …]
```

`SIGBUS` while writing = the disk under it is **full**. Docker Desktop keeps everything (images, containers,
the whole kind cluster) in **one virtual disk file**,
`D:\DockerDesktop\DockerDesktopWSL\disk\docker_data.vhdx` (21.6 GB). That file **grows** when Docker needs
space, and drive D: had **0 bytes** left.

Fix, in order:
1. 👤 Free space on D: (you did: ~5 GB).
2. Restarting Docker Desktop failed: `Docker Desktop is unable to start`, and in its log
   `backend server is already running`. Half of the old Docker was still running. Clean restart:
   ```powershell
   Get-Process "Docker Desktop","com.docker.*" -ErrorAction SilentlyContinue | Stop-Process -Force
   wsl --shutdown                      # stops ALL WSL distros, Docker's included (Ubuntu too!)
   Start-Process "C:\Program Files\Docker\Docker\Docker Desktop.exe"
   ```
   → `engine up after 25s`.
3. Free space **inside** the virtual disk, so it stops growing:
   ```bash
   docker system df           # what uses space
   docker builder prune -f    # build cache: always safe, rebuilt on the next build → 2.66 GB freed
   ```
   We did **not** delete images or volumes: images are cheap to re-pull, but the volume list contains the
   Phase 1 database (`devops-lab_db-data`). Deleting is your decision (Step 7.8 lists the candidates).

> 💡 The `.vhdx` file **never shrinks by itself**: deleting inside Docker frees space *in* the file (reused for
> new data), not on D:. To give the space back to Windows you have to compact the file (Docker Desktop:
> *Troubleshoot → Clean / Purge data* deletes everything; or compact the `.vhdx` with Windows tools while
> Docker is stopped). Watch `Get-PSDrive D`: below ~5 GB free, stop and clean.

### ⚠️ Real problem #3: after the restart, the cluster's network was broken (2 causes)

kind's 3 "nodes" are Docker containers; they restarted with Docker. Every pod showed `Running`, but Argo CD
couldn't sync anything:

```
dns: A record lookup error: lookup argocd-repo-server on 10.96.0.10:53: read udp … i/o timeout
```

**Cause A: CoreDNS (the cluster's DNS server) was stuck.** It had started before the network was ready, and
never recovered:

```
[INFO] plugin/kubernetes: waiting for Kubernetes API before starting server
[WARNING] plugin/kubernetes: starting server with unsynced Kubernetes API
[INFO] plugin/ready: Plugins not ready: "kubernetes"         ← forever
```

```bash
kubectl -n kube-system rollout restart deploy/coredns       # new CoreDNS pods → names resolve again
```

**Cause B: pods on one node had addresses from another node's range.** DNS worked, connections still
timed out. Each node owns a range of pod IPs:

```
NAME                       CIDR
devops-lab-control-plane   10.244.0.0/24
devops-lab-worker          10.244.1.0/24
devops-lab-worker2         10.244.2.0/24
```

but the pods **on `devops-lab-worker`** had `10.244.0.x` addresses: the control-plane's range. The other
nodes send `10.244.0.x` traffic to the control-plane, so those pods could not be reached (two pods even had the
**same** IP as pods on the control-plane). The network config file on the node was correct again (rewritten at
the restart), but those pods had received their IP **in the seconds before** it was rewritten, and a pod keeps
its IP for its whole life. Fix: recreate exactly those pods (their Deployments/StatefulSets make new ones; data
on volumes stays):

```bash
kubectl get pods -A --field-selector spec.nodeName=devops-lab-worker \
  -o custom-columns=NS:.metadata.namespace,POD:.metadata.name,IP:.status.podIP
# delete the ones whose IP starts with 10.244.0. (9 pods: Argo CD, Envoy Gateway, Alloy, dev + prod API and DB)
```

→ all came back with `10.244.1.x`, and Argo CD could sync again.

Lesson: **"all pods Running" ≠ "the cluster works"**. Test a real path: a DNS lookup and a TCP connection from
inside a pod (`kubectl exec … getent hosts …`). Real clusters don't hard-restart all nodes at once; laptops do.

### ⚠️ Real problem #4: a StatefulSet's disk size can't be changed

```
StatefulSet.apps "loki" is invalid: spec.volumeClaimTemplates: … field is immutable
```

Loki was first installed with a 5Gi disk; then we lowered it to 2Gi in Git (problem #2 made disks a topic).
A StatefulSet's `volumeClaimTemplates` can **never** be changed after creation. Standard fix: delete the
StatefulSet object **but not its pods or disks**, and let Argo CD create it again with the new template:

```bash
kubectl -n monitoring delete sts loki --cascade=orphan     # orphan: keep the pod and the PVC
# Argo CD (self-heal / next sync) recreates the StatefulSet; it adopts the running pod and the existing PVC
```

The existing disk stays 5Gi (a PVC can grow, never shrink), the template now says 2Gi for any *new* one. No log
was lost.

### ⚠️ Real problem #5: the CRDs are too big for `kubectl apply`

```
CustomResourceDefinition.apiextensions.k8s.io "alertmanagers.monitoring.coreos.com" is invalid:
metadata.annotations: Too long: may not be more than 262144 bytes
```

Normal ("client-side") `kubectl apply` stores a full copy of every object in the annotation
`kubectl.kubernetes.io/last-applied-configuration`, to compute the next diff. The Prometheus CRDs are larger
than the 256 KB an annotation may hold. **Server-side apply** keeps no such copy: the API server itself
tracks which tool owns which field. One line in the Application:

```yaml
    syncOptions:
      - FailOnSharedResource=true
      - ServerSideApply=true      # ← the fix (comment in the file explains why)
```

This is the most common kube-prometheus-stack + Argo CD problem; you'll see it in every setup guide.

### ⚠️ Real problem #6: the operator started before its CRDs existed

After the fix: `Synced`, but no Prometheus pod and no Alertmanager pod, and their objects had an **empty
status**. The operator had started during the failed sync, when the `Prometheus` type didn't exist yet. At
startup it checks which types exist and **only starts controllers for those**. It never checks again.

```bash
kubectl -n monitoring delete pod -l app=kube-prometheus-stack-operator    # the Deployment starts a new one
```

→ within a minute: `alertmanager-…-0 2/2 Running`, `prometheus-…-0` with its 2Gi disk. Why delete the pod
and not `kubectl rollout restart`? A rollout restart **changes the Deployment** (an annotation in the pod
template), Argo CD sees a difference from Git, and self-heal undoes it. Deleting a pod changes nothing in Git's
objects.

The same sync also printed many `TLS handshake error … bad certificate` lines from the operator: the chart
regenerates its webhook certificate in a hook on every sync, and for a few seconds the API server still had
the old one. They stopped by themselves.

### ⚠️ Real problem #7: 4 targets down, 9 alerts about to fire, all false

`Synced Healthy` at last. The targets page (<http://prometheus.localhost:8090/targets>) said:

```
apiserver                                     default       up    x1
coredns                                       kube-system   up    x2
kube-controller-manager                       kube-system   down  x1
kube-etcd                                     kube-system   down  x1
kube-proxy                                    kube-system   down  x3
kube-scheduler                                kube-system   down  x1
kube-state-metrics                            monitoring    up    x1
kubelet                                       kube-system   up    x9
node-exporter                                 monitoring    up    x3
taskapi                                       taskapi-dev   up    x1      ← our ServiceMonitor works
  DOWN: kube-scheduler https://172.18.0.4:10259/metrics -> dial tcp 172.18.0.4:10259: connect: connection refused
```

and 9 alerts were **pending**: `KubeSchedulerDown`, `KubeControllerManagerDown`, `KubeProxyDown`,
`etcdMembersDown`, `etcdInsufficientMembers`, 4× `TargetDown`. kind runs those 4 control-plane parts so they
listen on **127.0.0.1 inside the node container only**; a pod can't reach them. They work fine, Prometheus
just can't see them.

An alert that is always red teaches people to **ignore red**. So these 4 scrapes are switched off
(`kubeControllerManager/kubeScheduler/kubeEtcd/kubeProxy: { enabled: false }`), which also removes their alert
rules. Managed clusters (AKS, EKS, GKE) hide the control plane too, so the same 4 lines are common there.
After the sync:

```
23 targets, 0 not up
```

### ⚠️ Real problem #8: two more alerts, caused by the laptop

| Alert | What it saw | Real cause | Action |
|---|---|---|---|
| `NodeSystemSaturation` (pending ×3) | load average ~30 on 12 CPUs (> 2 per CPU) | the 3 **Multipass VMs from Phase 5** were running (100 % + 58 % + 37 % CPU), plus the stack starting. WSL runs Ubuntu **and** Docker in **one** shared VM, so all 3 kind "nodes" see the same load | none: the alert was **right**. Stop the VMs when you don't need them ([FAQ Q17](faq.md)). Later: 0.7 per CPU |
| `AlertmanagerClusterCrashlooping` (pending) | Alertmanager "restarted" 14 times in 10 min | `restarts=0`. A process's start time is computed as *boot time + seconds after boot*; under that load, the WSL VM's boot time **drifted** backwards ~5 s per minute (`btime=1796417324 → …321 → …319` in 47 s of wall-clock time), so the start time "changed" at every scrape | none: with normal load the drift is ~1 s per 5 min, far below the threshold. Remember it if it fires on a busy laptop |

Lesson: when an alert fires, the first question is **"is it true?"**, the second **"does it matter?"**. Here:
the first was true (the laptop *was* overloaded), the second was a measuring artifact.

### ✅ Verify

```bash
kubectl -n argocd get applications
# alloy, kube-prometheus-stack, loki, root, taskapi-dev, taskapi-prod: Synced Healthy
kubectl -n monitoring get pods                  # 10 pods Running, see below
curl -s -o /dev/null -w "%{http_code}\n" http://grafana.localhost:8090/api/health      # 200
curl -s -o /dev/null -w "%{http_code}\n" http://alertmanager.localhost:8090/-/ready    # 200
```

What runs, and what it costs the laptop (measured, `kubectl top pods -n monitoring`):

| Pod | CPU | Memory | Job |
|---|---|---|---|
| `prometheus-kps-…-prometheus-0` | 56m | 384Mi | Prometheus (+ config-reloader) |
| `kps-grafana-…` | 47m | 526Mi | Grafana + 2 sidecars (dashboards, data sources) |
| `loki-0` | 19m | 180Mi | Loki |
| `alloy-…` | 15m | 89Mi | Alloy |
| `alertmanager-kps-…-0` | 1m | 36Mi | Alertmanager |
| `kps-kube-prometheus-stack-operator-…` | 10m | 43Mi | the operator |
| `kps-kube-state-metrics-…` | 4m | 36Mi | Kubernetes objects → metrics |
| `kps-prometheus-node-exporter-…` ×3 | 1–18m | 11–20Mi | one per node |
| **total** | **~0.2 CPU** | **~1.3 GB** | |

### 🧯 If you get stuck

| Symptom | Cause / fix |
|---|---|
| `metadata.annotations: Too long` | `ServerSideApply=true` missing on the Application (problem #5) |
| `Prometheus`/`Alertmanager` objects exist, no pods, empty status | operator started before the CRDs: delete the operator pod (problem #6) |
| `spec.volumeClaimTemplates: … field is immutable` | `kubectl delete sts <name> --cascade=orphan` (problem #4) |
| Argo CD: `lookup argocd-repo-server … i/o timeout` after a Docker restart | CoreDNS stuck / wrong pod IPs (problem #3) |
| Targets `kube-scheduler`, `kube-etcd`… down on kind | expected on kind; switched off (problem #7) |
| `TaskapiDown` fires for a namespace whose image has no `/metrics` | ServiceMonitor on, image too old: deploy a newer image or switch the ServiceMonitor off (Step 7.8) |
| Grafana pod `2/3` for minutes | first start: pulling a 490 MB image, then DB migrations. Wait |

---

## Step 7.5: Alerts: rules, unit tests, Alertmanager

### 🎯 Objective
The app ships its own alerts, they are **tested before merge**, and a firing alert arrives in Alertmanager with
a text that says what and where.

### 📄 [`helm/taskapi/templates/prometheusrule.yaml`](../helm/taskapi/templates/prometheusrule.yaml): the 4 rules

| Alert | Fires when | `for` | Severity |
|---|---|---|---|
| **TaskapiDown** | no pod can serve users: every scrape fails **or** 0 pods Ready **or** the series don't exist at all | 2m | critical |
| **TaskapiHighErrorRate** | > 5 % of real requests got a 5xx (5-min rate) | 2m | critical |
| **TaskapiHighLatency** | p95 of real requests > 0.5 s (5-min window) | 5m | warning |
| **TaskapiPodRestarting** | a container restarted > 2 times in 15 min (kube-state-metrics) | — | warning |

The error-rate rule, rendered for dev:

```yaml
- alert: TaskapiHighErrorRate
  expr: |
    100 * sum by (namespace) (rate(http_requests_total{namespace="taskapi-dev", job="taskapi", route!~"/health|/ready", status=~"5.."}[5m]))
        / sum by (namespace) (rate(http_requests_total{namespace="taskapi-dev", job="taskapi", route!~"/health|/ready"}[5m]))
      > 5
  for: 2m
  labels:
    severity: critical
  annotations:
    summary: "{{ $value | humanize }}% of requests fail in {{ $labels.namespace }}"
    description: More than 5% of requests got a 5xx answer for 2 minutes.
    runbook_url: https://github.com/valinfernanda/devops-project/blob/main/docs/07-monitoring.md#-runbook-taskapihigherrorrate
```

Every choice in it:
- **`namespace=…, job=…`**: the rule only looks at **this** release, so dev and prod alert separately.
- **`route!~"/health|/ready"`**: the kubelet calls the probes every few seconds. They would hide real traffic
  (thousands of fast 200s) or fake it (a failing `/ready` is a *symptom*, `TaskapiDown` covers it).
- **ratio, not count**: "50 errors" is a lot at 1 req/s and nothing at 10 000 req/s. A percentage scales.
- **`for: 2m`**: the condition must hold for 2 minutes. One bad scrape or a 10-second blip doesn't wake anyone.
- **`severity`**: `critical` = users are affected now; `warning` = look at it today. Alertmanager can route
  them differently (phone vs. chat).
- **`summary` with `{{ $value }}` / `{{ $labels.namespace }}`**: these are **Prometheus** templates, filled in
  when the alert fires. In the Helm template they are wrapped in `` {{` … `}} `` (a Helm raw string) so Helm
  leaves them alone.
- **`runbook_url`**: the page that says what to do (the runbooks are at the end of this guide).
- **`errorRatioPercent` / `latencyP95Seconds`** come from the values, so prod could be stricter than dev.

> `TaskapiDown` looked simpler at first (only "every scrape fails"). Incident B in Step 7.7 showed a case it
> **missed**, so it got a second condition. The full story is there.

### 📄 [`tests/alerts/taskapi-alerts.test.yaml`](../tests/alerts/taskapi-alerts.test.yaml): unit tests for alerts

**promtool** (part of Prometheus) can run alert rules against **fake** time series, without any cluster:

```yaml
- interval: 1m
  input_series:
    - series: 'http_requests_total{namespace="taskapi-dev", job="taskapi", route="/tasks", status="200"}'
      values: '0+54x20'   # a counter growing by 54 per minute = 0.9 req/s OK
    - series: 'http_requests_total{namespace="taskapi-dev", job="taskapi", route="/tasks", status="500"}'
      values: '0+6x20'    # 0.1 req/s failing → 10 %
  alert_rule_test:
    - eval_time: 2m
      alertname: TaskapiHighErrorRate
      exp_alerts: []      # true, but not for 2 minutes yet (pending)
    - eval_time: 10m
      alertname: TaskapiHighErrorRate
      exp_alerts:
        - exp_labels: { severity: critical, namespace: taskapi-dev }
          exp_annotations: { summary: "10% of requests fail in taskapi-dev", … }
```

4 test cases: 10 % errors fires (and not too early) · 2 % errors stays silent · scrapes failing fires
`TaskapiDown` · 0 pods Ready fires `TaskapiDown` (added after incident B).

How CI runs them (job `helm`, step *Alert rules*; locally `bash scripts/ci-local.sh helm`):

```bash
helm template taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml \
  --show-only templates/prometheusrule.yaml | yq '.spec' > tests/alerts/rendered-rules.yaml   # git-ignored
promtool check rules tests/alerts/rendered-rules.yaml      # syntax + PromQL valid?
promtool test rules  tests/alerts/taskapi-alerts.test.yaml # behaviour as expected?
```

`yq '.spec'`: promtool wants a plain rule file (`groups: …`), the chart renders a Kubernetes object around it.

### 📤 Output (real)

```
Checking rendered-rules.yaml
  SUCCESS: 4 rules found

Processing test file: taskapi-alerts.test.yaml
  SUCCESS
```

### ⚠️ Real problem #9: the alert text said "fail in " (the namespace was lost)

The first version used plain `sum(…)`. The test caught it:

```
  FAILED:
    alertname: TaskapiHighErrorRate, time: 10m,
        exp: Labels:{alertname="TaskapiHighErrorRate", namespace="taskapi-dev", severity="critical"}
             Annotations:{… summary="10% of requests fail in taskapi-dev"}
        got: Labels:{alertname="TaskapiHighErrorRate", severity="critical"}
exit=1
```

`sum()` adds everything up and **drops every label**, so `{{ $labels.namespace }}` was empty. With
`sum by (namespace)` the label survives. Without the test, the first real alert would have said "fail in "
and nobody would know which environment. **That's what alert unit tests are for**: an untested alert is
found broken during the incident it was written for.

### ⚠️ Real problem #10: a YAML line can't start with `{`

```
yaml: error converting YAML to JSON: yaml: line 39: found character that cannot start any token
```

The rendered `summary: {{ $value | humanize }}% of …` starts with `{`, which YAML reads as the start of a map.
Every summary is now in **quotes**: `summary: "{{`…`}}"`. `helm lint` + rendering in CI catches this before merge.

### 📄 Alertmanager: no receiver yet

Firing alerts arrive in Alertmanager (<http://alertmanager.localhost:8090>) and in Grafana (*Alerting → Alert
rules*), but nobody is **notified**: no **receiver** is configured. For a team you'd add one, for example Slack:

```yaml
# in gitops/values/monitoring/kube-prometheus-stack.yaml (NOT applied in this lab)
alertmanager:
  config:
    route:
      receiver: slack
      group_by: [alertname, namespace]    # one message per alert per environment
      routes:
        - matchers: [severity="critical"]
          receiver: slack                 # later: a phone/pager receiver
    receivers:
      - name: slack
        slack_configs:
          - api_url_file: /etc/alertmanager/secrets/slack-webhook/url   # a Secret, never the URL in Git
            channel: "#alerts"
            send_resolved: true
```

The **Watchdog** alert always fires on purpose: it proves the whole path Prometheus → Alertmanager works.
Real setups send it to a "dead man's switch" service that alerts you when Watchdog **stops** arriving.

**Silences:** in the Alertmanager UI, *New Silence* → matchers (e.g. `namespace="taskapi-dev"`) → duration →
comment. For planned work ("migrating the DB, 30 min"). A silence mutes notifications; the alert still shows.

---

## Step 7.6: Grafana: the dashboard, PromQL, LogQL

### 🎯 Objective
Open the app's dashboard, read it, and answer 5 questions yourself with PromQL and LogQL.

### 👤 Log in

Open <http://grafana.localhost:8090>, user **`admin`**, password:

```bash
kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

Then: *Dashboards* → **Task API**. (Also there: ~30 dashboards from the chart, e.g. *Kubernetes / Compute
Resources / Namespace (Pods)* and *Node Exporter / Nodes*.)

### 📄 The dashboard ([`files/grafana-dashboard.json`](../helm/taskapi/files/grafana-dashboard.json))

Drop-down at the top: **namespace** (filled from `label_values(taskapi_build_info, namespace)`: every namespace
where an API reports its version).

| Row | Panels | Question it answers |
|---|---|---|
| 1 (big numbers) | req/s · 5xx % · p95 · version per pod | "Is it OK right now, and which version runs?" |
| 2 | req/s by route · req/s by status | "Which endpoint is busy? Which status codes?" |
| 3 | latency p50/p95/p99 · error ratio over time | "Since when? Getting worse?" |
| 4 | pods available vs wanted · CPU · memory per pod | "Enough pods? Close to the limits?" |
| 5 | logs (Loki): `{namespace="$namespace", container="api"} != "GET /health" != "GET /ready"` | "What does the app say?", right under the graphs |

Values measured during the experiments (Step 7.7), as the panels show them:

```
req/s by route,status     /tasks 200: 2.429   /tasks/{task_id} 404: 0.607   /tasks 201: 0.067   /ready: 0.218   /health: 0.109
p95 seconds               0.361
5xx % (real routes)       (empty)          ← no 5xx series exist yet: "No data", not 0 (see below)
build info                {pod: taskapi-84f94ff54b-qk5fz, version: local-phase7} 1
```

> "No data" in the 5xx panel while everything is fine: the 5xx series don't exist until the first 5xx, and
> "nothing ÷ something" is nothing, not 0. Normal in PromQL. (`… or vector(0)` would show a 0.)

### ⌨️ PromQL you'll use (Grafana → *Explore* → data source *Prometheus*)

```promql
up{namespace="taskapi-dev"}                                                   # is every target scraped? 1 = yes
sum by (route) (rate(http_requests_total{namespace="taskapi-dev"}[5m]))       # req/s per route
100 * sum(rate(http_requests_total{namespace="taskapi-dev",status=~"5.."}[5m]))
    / sum(rate(http_requests_total{namespace="taskapi-dev"}[5m]))             # % of 5xx
histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{namespace="taskapi-dev"}[5m])))  # p95
kube_deployment_status_replicas_available{namespace="taskapi-dev"}            # pods Ready (kube-state-metrics)
```

The parts: `{…}` selects series by labels (`=`, `!=`, `=~` regex, `!~`) · `[5m]` = the last 5 minutes of
samples · `rate()` = per-second increase of a counter · `sum by (x)` = add up, keep label `x` · `le` = the
bucket label of a histogram ("less or equal").

### ⌨️ LogQL you'll use (Explore → data source *Loki*)

```logql
{namespace="taskapi-dev", container="api"}                                    # all API logs in dev
{namespace="taskapi-dev", container="api"} |= "500"                           # lines containing "500"
{namespace="taskapi-dev", container="api"} |~ "(?i)error|exception" != "GET /health"   # regex, minus noise
sum(count_over_time({namespace="taskapi-dev"} |= "500 Internal Server Error" [1m]))    # a NUMBER: 500s per minute
```

The part in `{}` picks streams by **label** (fast, indexed). `|=` / `!=` / `|~` then **scan** the text of
those streams. Always narrow by labels first.

### ✅ Verify (without the UI)

```bash
P=$(kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)
curl -s -u admin:$P "http://grafana.localhost:8090/api/search?query=Task"     # "uid": "taskapi", "title": "Task API"
curl -s -u admin:$P http://grafana.localhost:8090/api/datasources/uid/loki/health
# {"message":"Data source successfully connected.","status":"OK"}
```

---

## Step 7.7: 🧪 Two real incidents

### 🎯 Objective
Break dev on purpose, twice, and go through what an on-call engineer does: **alert → dashboard → logs → fix
→ resolved**. Only `taskapi-dev`; prod is never touched.

Background traffic during both: a loop sending ~3 requests per second to dev (`GET /tasks`, a few
`POST /tasks`, some `GET /tasks/999999` → 404).

### 🧪 Incident A: errors while the pods stay healthy (a "bad migration")

The break, like a migration that renamed a table the code still uses:

```bash
kubectl -n taskapi-dev exec taskapi-postgres-0 -- psql -U taskapi -d taskapi -c "ALTER TABLE tasks RENAME TO tasks_hidden"
curl -s -w " -> %{http_code}\n" http://taskapi-dev.localhost:8090/tasks        # Internal Server Error -> 500
curl -s -w " -> %{http_code}\n" http://taskapi-dev.localhost:8090/ready        # {"status":"ready"} -> 200
```

`/ready` only runs `SELECT 1`, so the pod stays **Ready** and keeps getting traffic: every request to `/tasks`
fails. What the monitoring did (real):

| Time | What happened | Error % (5-min rate) |
|---|---|---|
| 22:40:38 | table renamed: incident starts | — |
| 22:42:00 | `TaskapiHighErrorRate` **pending** (≈ 1 scrape + 1 evaluation later) | 39.5 |
| 22:43:46 | **firing**, after `for: 2m` (Alertmanager's start time; my 10-second poll saw it at 22:43:57) | 64.2 |
| | in Alertmanager: `62.77% of requests fail in taskapi-dev` | |

**Time to detect: ~3 ½ minutes.** Then the logs, to find **why** (Loki, through Grafana):

```logql
{namespace="taskapi-dev", container="api"} |~ "(?i)error|exception" != "GET /health"
```
```
21 x sqlalchemy.exc.ProgrammingError: (psycopg.errors.UndefinedTable) relation "tasks" does not exist
500s logged in the last minute: 196
```

The cause in one query. Fix, then watch it resolve:

```bash
kubectl -n taskapi-dev exec taskapi-postgres-0 -- psql -U taskapi -d taskapi -c "ALTER TABLE tasks_hidden RENAME TO tasks"
```
```
22:44:31  fixed, /tasks -> 200
22:44:40  error % 81.5        ← still high: the 5-minute window still holds the errors
22:46:45  error % 56.7
22:48:47  error % 5.7
22:49:28  error % 0.0
22:49:48  TaskapiHighErrorRate: inactive (resolved)       → 5 min after the fix
```

**The "all clear" comes 5 minutes late**, and that's by design: `rate(…[5m])` averages over 5 minutes. A
shorter window would resolve faster but also fire on short blips. Data: all 38 rows still there.

### 🧪 Incident B: the database becomes unreachable (and our alert stayed silent)

The break: a **NetworkPolicy** (a firewall rule inside the cluster) that allows **no** incoming traffic to
dev's postgres:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: { name: experiment-block-db, namespace: taskapi-dev }
spec:
  podSelector: { matchLabels: { app.kubernetes.io/component: database } }
  policyTypes: [Ingress]          # Ingress listed, no rules → nothing may connect
```

**Surprise 1: nothing happened.** `/tasks` kept answering 200. A **new** connection from the API pod timed
out (`NEW connection FAILED: TimeoutError timed out`), but the app kept using its **already-open** connections
from the pool. Like most firewalls, a NetworkPolicy checks a connection when it is **opened**, not every packet
of an existing one. To get a clean outage the API pod was deleted, so the new pod had to connect fresh:

```
22:51:36 /tasks 200  pods=…kckxh:false …qk5fz:true    up=1
22:51:47 /tasks 503  pods=…kckxh:false …qk5fz:false   up=1
22:52:11 /tasks 503  pods=…kckxh:false                up=1      ← and so on for minutes
```

**Surprise 2: no Taskapi alert.** Users got **503** for minutes, and:

```
pending KubePodNotReady taskapi-…-kckxh            ← the chart's generic alerts, for: 15m
pending KubeDeploymentReplicasMismatch taskapi
available replicas        0
app sees real req/s       (empty)
```

Why our two alerts missed it:
- **`up` stayed 1**: port 9000 doesn't need the database, so scraping worked.
- **The error rate saw nothing**: `/ready` failed → the pod left the Service → the **Gateway** answered 503
  itself. The requests never reached the app, so the app counted none.

For a user, "the API is down" means **no pod can serve**, not "Prometheus can't scrape it". So `TaskapiDown`
got a second condition from kube-state-metrics:

```yaml
expr: |
  (sum by (namespace) (up{namespace="taskapi-dev", job="taskapi"}) == 0)
  or (sum by (namespace) (kube_deployment_status_replicas_available{namespace="taskapi-dev", deployment="taskapi"}) == 0)
  or absent(up{namespace="taskapi-dev", job="taskapi"})
```

…and a 4th promtool test case (`up` stays 1, available drops to 0 → must fire). `promtool test rules`:
`SUCCESS`. Commit, push, and Argo CD would deploy the new rule. **Would.**

### ⚠️ Real problem #11: during a DB outage you can't deploy (not even a monitoring fix)

```
Job/taskapi-migrate Failed Synced: Job was active longer than specified deadline
```

Every sync of `taskapi-dev` runs the **migration Job** first (sync wave -1, Phase 6), and the migration needs
the database, which was still blocked. So the whole sync failed and the **new alert rule never arrived**.
Lessons:
- Changes to *monitoring* shouldn't depend on the health of the thing they monitor. Bigger setups keep alert
  rules in a separate Application (or repo) from the app.
- Here: end the outage first (`kubectl delete networkpolicy experiment-block-db`), then sync.

### ⚠️ Real problem #12: a manual sync replaced the database password (my mistake, recovered)

After the outage, the migration failed differently:

```
FATAL:  password authentication failed for user "taskapi"
```

The Secret `taskapi-db` had a **new random password**, changed by Argo CD at 22:08:40 UTC. This is the Phase 6
trap (Step 6.4, problem #1), back again. Phase 6 protects that Secret with `ignoreDifferences` +
**`RespectIgnoreDifferences=true`** in the Application's `syncPolicy.syncOptions`. But the sync had been started **by
hand** with a raw `kubectl patch … operation`, and **a manual sync operation carries its own sync options**: none
were given, so `RespectIgnoreDifferences` was off for that one sync, and Argo CD applied the freshly rendered
random password. The evidence: the automated syncs just before it (which copy the app's options into their
operation) applied the same Secret and left it alone. (The UI's *Sync* dialog shows these options as
checkboxes; look at them before clicking. With the CLI: `argocd app sync … --sync-option RespectIgnoreDifferences=true`.)

Recovery, without data loss: the **running** API pod still had the old password in its environment (it reads it
once, at start). Copied back, never printed:

```bash
old=$(kubectl -n taskapi-dev exec deploy/taskapi -- printenv DB_PASSWORD)
kubectl -n taskapi-dev exec taskapi-postgres-0 -- env PGPASSWORD="$old" psql -h 127.0.0.1 -U taskapi -d taskapi -tc "select 'old password still valid in postgres'"
kubectl -n taskapi-dev patch secret taskapi-db --type merge \
  -p "{\"data\":{\"password\":\"$(printf %s "$old" | base64 -w0)\"}}"
unset old
```

Then a manual sync **with** the app's options, and a check that the password stayed the same (by its hash):

```bash
kubectl -n argocd patch application taskapi-dev --type merge -p '{"operation":{"initiatedBy":{"username":"admin"},
  "sync":{"syncStrategy":{"hook":{}},"syncOptions":["RespectIgnoreDifferences=true","FailOnSharedResource=true","PruneLast=true"]}}}'
```
```
23:20:08 Succeeded|successfully synced (no more tasks)
password fingerprint before=83ac25d39865 after=83ac25d39865
taskapi-dev   Synced        Healthy
```

prod's Secret was not touched (its last change is still the Phase 6 adoption). Lesson: **a manual sync must
carry the app's `syncOptions`** (UI checkboxes, CLI `--sync-option`, or listed in a hand-made operation).
Better still: let auto-sync do it, and only *refresh* by hand.

### 🧪 Incident B again, with the fixed alert

Same NetworkPolicy, same pod deletion. (The laptop went to sleep in the middle; after waking up, the alert
started again from *pending*, which is why the times jump to the next day.)

```
13:04:58 TaskapiDown: pending (users get 503)
13:06:59 TaskapiDown: firing (users get 503)
Alertmanager: taskapi-dev critical | Task API is down in taskapi-dev | No API pod could serve requests for 2 minutes (none answers Prometheus, or none is Ready).

13:07:11 DB unblocked (NetworkPolicy deleted)
13:08:01 TaskapiDown: inactive (users get 200, pod ready=true)
```

Caught, and resolved within a minute: this condition reads a **current** value (pods Ready now), not a 5-minute
rate.

### 📚 What the two incidents teach

| | Incident A (bad migration) | Incident B (DB unreachable) |
|---|---|---|
| What users saw | 500 on `/tasks` | 503 on everything |
| Pods Ready? | yes | no |
| Who answered the user | the **app** (so it counted the errors) | the **Gateway** (the app saw nothing) |
| Caught by | `TaskapiHighErrorRate` (app metrics) | `TaskapiDown`, after adding "0 pods Ready" (Kubernetes metrics) |
| Cause found in | Loki: `relation "tasks" does not exist` | `kubectl get pods` (0/1 Ready) + the pod's `/ready` answer `database unreachable` |

The general rule: **measure from the user's side too.** App metrics only see requests that reach the app. The
"real" fix is a probe from outside (a *blackbox* exporter or synthetic check calling the public URL every 30 s),
or Envoy's own metrics at the Gateway. That's a good next step after this course.

---

## Step 7.8: 👤 Merge, then check

### What was switched before the PR (so `main` is the source of truth again)

1. `targetRevision: feat/phase7-monitoring` → **`main`** in `taskapi-dev.yaml` and the 3 `monitoring-*.yaml`.
2. `values-dev.yaml`: `tag: local-phase7` → back to **`sha-98895cb`** (the kind-loaded image is not in GHCR).
3. **Not** switched yet: root still follows the branch. Unlike Phase 6, `main` already **has** a `gitops/apps`
   folder, but **without** `project-platform.yaml` and the 3 monitoring Applications. Root (with `prune: true`)
   following `main` before the merge would delete those Applications. (They have no finalizer, so the stack
   would keep running unmanaged, but it's messy.) So root moves to `main` **after** the merge (your step 2).

Until the merge, dev runs what `main` says (chart 0.2.0, no ServiceMonitor), and the monitoring Applications show
`ComparisonError` (their values files aren't on `main` yet). Harmless: nothing is deleted, the stack keeps running.

### 👤 Your steps

1. **Merge the PR** (all checks green).
2. **Point root back at `main`.** Terraform must run from a checkout that **contains `argocd.tf` and
   `monitoring.tf`**, in the folder where the state lives:
   ```bash
   cd /mnt/c/Users/Valin/Downloads/devops-project
   git switch main && git pull                 # the folder must be on main WITH the Phase 6 + 7 files
   ls terraform/modules/k8s-platform/          # must list argocd.tf and monitoring.tf
   terraform -chdir=terraform/local/platform plan    # read it: expect "0 to add, 1 to change, 0 to destroy"
   terraform -chdir=terraform/local/platform apply
   ```
   > ⚠️ **Read the plan.** On 5 Dec this folder was on `ci/rebuild-runtime-stage` (another session's branch,
   > from before Phase 6): no `argocd.tf`, no `monitoring.tf`. A plan from there wants to **destroy Argo CD and
   > the `monitoring` namespace** (with everything in it). Any `to destroy` → stop.
3. Within ~2 min:
   ```bash
   kubectl -n argocd get applications          # all 6: Synced Healthy
   ```
4. **Expect `TaskapiDown` to fire for dev** after a few minutes. dev now has the ServiceMonitor, but still
   the image `sha-98895cb` from before this phase, which has no `/metrics` → `up == 0`. It's **correct**,
   and a free test that the alert works. It resolves when dev gets an image built from the merged code:
   - if you did the Step 6.7 GitHub setup: CI's `deploy-dev` job sets the new tag by itself (~5 min after the
     merge);
   - if not: a small PR that sets `image.tag` in `values-dev.yaml` to the new `sha-…` tag (see GHCR →
     Packages → taskapi).
5. **prod, in your next promotion PR** (`bash scripts/promote.sh`, Step 6.8): in the **same** PR also set in
   `values-prod.yaml`:
   ```yaml
   monitoring:
     serviceMonitor:
       enabled: true
     alerts:
       enabled: true
   ```
   Then pick `taskapi-prod` in the dashboard's namespace drop-down.
6. Open Grafana (Step 7.6), find the dashboard, run the 5 PromQL and 4 LogQL queries yourself.
7. Optional cleanup of Docker's disk (problem #2). Unused images, all re-downloadable or rebuildable, ~5.7 GB
   inside Docker's disk:
   ```bash
   docker image ls                              # e.g. taskapi:naive (1.81 GB, Phase 1 demo), old kindest/node, tool images
   docker image prune -a                        # removes every image no container uses (asks first)
   ```
   Volumes are different: `devops-lab_db-data` is the Phase 1 Compose database. Only delete a volume when you
   know what's in it.

---

## 🚑 Runbook: TaskapiDown

**Means:** for 2 minutes, no API pod could serve requests in `<namespace>`: none answered Prometheus, **or**
none was Ready, **or** there are no pods/series at all. Users get errors (503 from the Gateway).

**Check, in this order:**
```bash
kubectl -n <namespace> get pods -l app.kubernetes.io/component=api      # Running? READY 0/1? CrashLoopBackOff?
kubectl -n <namespace> describe pod <pod> | tail -20                     # events: probe failures, OOMKilled, image pull
kubectl -n <namespace> exec deploy/taskapi -- python -c "import urllib.request as u; print(u.urlopen('http://127.0.0.1:8000/ready').read())"
kubectl -n <namespace> logs deploy/taskapi --tail=50
kubectl -n argocd get application taskapi-<env>                          # a bad sync/deploy just happened?
```

| You see | Likely cause | Fix |
|---|---|---|
| READY 0/1, `/ready` → `database unreachable` | DB down or unreachable (incident B) | `kubectl -n <ns> get pods` (postgres?), NetworkPolicies (`kubectl -n <ns> get netpol`), DB logs |
| `CrashLoopBackOff`, `OOMKilled` | the app crashes / runs out of memory | `kubectl logs --previous`; raise the memory limit in values by PR |
| `ImagePullBackOff` | the tag doesn't exist | revert the tag change (Phase 6, Step 6.6 D) |
| pods fine, `up == 0` only | `/metrics` broken or the image has no `/metrics` (Step 7.8 step 4) | deploy an image with `/metrics`, or switch the ServiceMonitor off |
| no pods at all | Deployment deleted / scaled to 0 | check Argo CD: the app should restore it (self-heal) |

## 🚑 Runbook: TaskapiHighErrorRate

**Means:** for 2 minutes, more than 5 % of real requests (not probes) in `<namespace>` got a 5xx answer **from
the app**. The pods are up; something they depend on, or the code, is broken.

**Check, in this order:**
1. Grafana → **Task API** dashboard → namespace: which **route**? which **status**? Since **when**? Did the
   **version** panel change at that moment (a deploy)?
2. The logs, in the same dashboard or Explore:
   ```logql
   {namespace="<namespace>", container="api"} |~ "(?i)error|exception" != "GET /health"
   ```
3. Decide:

| You see | Likely cause | Fix |
|---|---|---|
| errors started with a new version | bad release | roll back: revert the PR (Phase 6, Step 6.6 D) |
| `UndefinedTable`, `UndefinedColumn` | schema and code don't match (incident A) | fix the migration / revert the release |
| `OperationalError`, `password authentication failed` | DB credentials changed | Phase 6 Step 6.4 problem #1 / this phase problem #12 |
| timeouts, `too many connections` | DB overloaded | DB metrics, connection pool settings |

The alert resolves **~5 minutes after the fix** (it averages over 5 minutes). That's expected, not a sign the fix
didn't work: check the error % going down on the dashboard.

---

## 🧯 Troubleshooting (Phase 7)

| Symptom | Look at | Cause / fix |
|---|---|---|
| A target is `down` | <http://prometheus.localhost:8090/targets>, the error text | `connection refused` → nothing listens on that port (image without `/metrics`?, kind control plane) |
| My app isn't a target at all | `kubectl -n <ns> get servicemonitor`; its selector vs the Service's labels | ServiceMonitor off in values, or labels don't match, or `serviceMonitorSelectorNilUsesHelmValues` not `false` |
| Alert rule not in Prometheus | <http://prometheus.localhost:8090/rules> | `kubectl get prometheusrule -A`; did the Argo CD sync **succeed**? (problem #11) |
| PrometheusRule in the cluster, Prometheus has the old version | `kubectl -n monitoring get cm prometheus-kps-…-rulefiles-0 --show-managed-fields` | operator not reconciling: delete the operator pod |
| Dashboard missing in Grafana | `kubectl get cm -A -l grafana_dashboard=1` | label missing, or `searchNamespace` not `ALL`; sidecar logs: `kubectl -n monitoring logs deploy/kps-grafana -c grafana-sc-dashboard` |
| Panel "No data" | Explore, run the panel's query | no such series yet (no 5xx = no 5xx series), wrong namespace in the drop-down, time range |
| Loki: no logs | `kubectl -n monitoring logs deploy/alloy -c alloy --tail=20` | Alloy can't reach Loki, or the query's labels are wrong (`{namespace="…"}`) |
| `NodeSystemSaturation` | `uptime` in WSL, `ps -C qemu-system-x86_64` | the laptop is busy (Phase 5 VMs running?) |
| Alerts all jump after the laptop slept | — | Prometheus restarts `for:` counts after a time jump; wait a few minutes |
| Docker Desktop crashes, `SIGBUS` | `Get-PSDrive D` | disk full (problem #2) |
| After a Docker restart: DNS timeouts in the cluster | `kubectl exec … getent hosts kubernetes.default` | problem #3: restart CoreDNS, recreate pods with wrong IPs |
| `docker run prom/prometheus…` → `denied` | `DOCKER_CONFIG=/tmp/empty docker pull …` works? | old GHCR login in Docker Desktop (Phase 6 troubleshooting) |

---

## ✅ Phase 7 summary

**What you have now**
- The API exposes **RED metrics** (`http_requests_total`, `http_request_duration_seconds`, `taskapi_build_info`)
  on an **internal** port 9000, with route templates (no cardinality explosion). 3 new unit tests.
- **Prometheus v3.16 + Alertmanager + Grafana 13 + Loki 3.6 + Alloy**, installed **by Argo CD** from 3
  multi-source Applications in a dedicated AppProject; namespace and Grafana password by Terraform. 3 days of
  metrics and logs, on disks. ~1.3 GB RAM.
- **23 scrape targets, all up**: the API, Kubernetes (API server, kubelets, CoreDNS, kube-state-metrics),
  every node (node-exporter), the stack itself. ~150 ready-made Kubernetes alerts + 4 of our own.
- The app ships its **own** ServiceMonitor, alert rules and dashboard in its chart (0.3.0), on in dev, ready
  for prod.
- **Alert rules unit-tested** with promtool, in CI and `ci-local.sh helm`.
- **Proven by incidents:** a 500-error incident detected in ~3 ½ min with its cause found in Loki in one query;
  a DB outage that our alerts **missed**, fixed, and then caught.

**Concepts you met**
metrics vs logs vs alerts (vs traces) · pull model, scrape, target, `up` · exporters (node-exporter,
kube-state-metrics) · time series, labels, cardinality · counter, gauge, histogram, buckets, percentiles
(p50/p95/p99) · RED method · PromQL (`rate`, `sum by`, `histogram_quantile`, regex matchers, `absent`) · LogQL
(stream selectors, line filters, `count_over_time`) · operator + CRDs (Prometheus, ServiceMonitor,
PrometheusRule) · alert states (inactive/pending/firing/resolved), `for:`, severity, annotations, runbooks ·
Alertmanager (grouping, routing, receivers, silences, Watchdog) · promtool unit tests · Grafana data sources,
dashboards as code (sidecar) · multi-source Applications · server-side apply · `--cascade=orphan` · Pod Security
`privileged` for node agents · retention · `kind load docker-image` · NetworkPolicy · connection pools vs
firewalls · measuring from the user's side

**Real problems we found and fixed**
1. **Tests ran against a stale image** (12 of 15): `compose run --build` (Step 7.2).
2. **Drive D: full → Docker Desktop crashed**, then wouldn't restart: free space, kill + `wsl --shutdown`,
   prune build cache (Step 7.4).
3. **Cluster network broken after the restart**: stuck CoreDNS + 9 pods with IPs from the wrong node's range
   (Step 7.4).
4. **Immutable StatefulSet disk size**: `--cascade=orphan` (Step 7.4).
5. **CRDs too big for client-side apply**: `ServerSideApply=true` (Step 7.4).
6. **Operator started before its CRDs**: delete the operator pod (Step 7.4).
7. **4 targets down / 9 false alerts on kind**: control-plane scrapes off (Step 7.4).
8. **Laptop-made alerts**: real CPU saturation (Phase 5 VMs), and a fake "crashloop" from WSL clock drift
   (Step 7.4).
9. **Alert text lost the namespace** (`sum` vs `sum by`): caught by a promtool test (Step 7.5).
10. **YAML can't start with `{`**: quoted summaries (Step 7.5).
11. **A DB outage blocked every deploy**, including the alert fix (migration Job) (Step 7.7).
12. **A hand-made sync replaced the DB password** (no `RespectIgnoreDifferences`): recovered from the running pod
    (Step 7.7).
13. And the design flaw the incidents exposed: **`TaskapiDown` missed "0 pods Ready"** → fixed + tested (Step 7.7).

**Redo-it-yourself checklist** (without looking at the steps)
1. Explain metrics vs logs vs alerts, and pull vs push, in your own words.
2. `curl` the API's port 9000 from inside the cluster (`kubectl port-forward deploy/taskapi -n taskapi-dev 19000:9000`);
   find the 3 metrics; explain why `/tasks/17` is not a label value.
3. Find our app on the Prometheus targets page; break it on purpose (scale to 0 in Git) and predict which alert
   fires, and when.
4. Write the PromQL for "req/s of POST /tasks in dev" and "p99 latency"; check them in Explore.
5. Find the last 500 error's stack trace in Loki in under a minute.
6. Add a 5th promtool test (latency 1 s for 10 min → `TaskapiHighLatency`), run `bash scripts/ci-local.sh helm`.
7. Explain the alert states, and why incident A resolved 5 minutes after the fix but incident B in 1.
8. Explain why incident B was invisible to the app's own metrics.
9. Create a silence for dev in Alertmanager; re-run incident A; see the alert firing but silenced.
10. Explain why Grafana's password is made by Terraform and not by the chart.
11. Explain `ServerSideApply=true`, and when `--cascade=orphan` is the right tool.

**Clean up / start again**

```bash
# everything lives in the kind cluster; deleting the cluster removes the stack and its data
terraform -chdir=terraform/local/platform destroy && terraform -chdir=terraform/local/cluster destroy
# rebuild: cluster → platform (namespace, Grafana secret, Argo CD + root) → Argo CD installs apps + monitoring
terraform -chdir=terraform/local/cluster apply && terraform -chdir=terraform/local/platform apply
```

> ⚠️ A fresh install pulls ~2 GB of images. Check `Get-PSDrive D` first (problem #2).

**Next → Phase 8: Azure.** Everything so far runs on a laptop. Phase 8 moves it to the cloud: AKS instead of
kind, a managed database, Key Vault for secrets, built with the same Terraform module, and the same Argo CD and
monitoring on top.
