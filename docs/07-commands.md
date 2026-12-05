# Phase 7 commands: Monitoring & logging (cheat sheet)

Short version of [07-monitoring.md](07-monitoring.md): only the commands, grouped by what you want to do. Run
everything **inside Ubuntu (WSL)**, in the **project root**. Docker Desktop must be running.

> 🔑 Like Phase 6, the monitoring stack is installed by **Argo CD from Git**. You change
> `gitops/values/monitoring/*.yaml` or the app's `monitoring:` values in a PR; you don't `helm install` anything.

## ▶️ Start

```bash
Get-PSDrive D                     # (PowerShell) Docker's disk lives on D:. Below ~5 GB free: clean first
terraform -chdir=terraform/local/cluster  apply
terraform -chdir=terraform/local/platform apply   # namespace monitoring + Grafana secret + Argo CD + root
kubectl -n argocd get applications                # wait: kube-prometheus-stack, loki, alloy Synced Healthy (~5–10 min first time)
kubectl -n monitoring get pods
```

## 🖥️ The UIs (all on the Gateway, port 8090)

| UI | URL | Login |
|---|---|---|
| Grafana | <http://grafana.localhost:8090> | `admin` + the command below |
| Prometheus | <http://prometheus.localhost:8090> (`/targets`, `/alerts`, `/rules`) | none (lab only!) |
| Alertmanager | <http://alertmanager.localhost:8090> | none (lab only!) |

```bash
kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

## ✅ Is everything scraped and healthy?

```bash
curl -s 'http://prometheus.localhost:8090/api/v1/targets?state=active' \
  | python3 -c 'import json,sys; d=json.load(sys.stdin)["data"]["activeTargets"]; print(len(d),"targets,",sum(t["health"]!="up" for t in d),"not up")'
curl -s http://prometheus.localhost:8090/api/v1/alerts \
  | python3 -c 'import json,sys; [print(a["state"],a["labels"]["alertname"],a["labels"].get("namespace","")) for a in json.load(sys.stdin)["data"]["alerts"]]'
kubectl top pods -n monitoring                    # what the stack costs (~1.3 GB RAM)
```

## 📈 Ask Prometheus (PromQL) from the shell

```bash
q(){ curl -s http://prometheus.localhost:8090/api/v1/query --data-urlencode "query=$1" | python3 -m json.tool; }
q 'up{namespace="taskapi-dev"}'
q 'sum by (route,status) (rate(http_requests_total{namespace="taskapi-dev"}[5m]))'
q 'histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{namespace="taskapi-dev",route!~"/health|/ready"}[5m])))'
q 'kube_deployment_status_replicas_available{namespace="taskapi-dev"}'
```

## 📜 Ask Loki (LogQL) from the shell (through Grafana)

```bash
P=$(kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)
L=http://admin:$P@grafana.localhost:8090/api/datasources/proxy/uid/loki/loki/api/v1
curl -s $L/label/namespace/values; echo
curl -s -G $L/query_range --data-urlencode 'query={namespace="taskapi-dev",container="api"} |= "500"' --data-urlencode limit=20 | python3 -m json.tool | less
```

## 🔢 The app's raw metrics

```bash
kubectl -n taskapi-dev port-forward deploy/taskapi 19000:9000 &     # port 9000 is NOT public
curl -s localhost:19000/metrics | grep -E '^(http_requests_total|taskapi_build_info)'
kill %1
```

## 🧪 Checks before pushing (same as CI)

```bash
bash scripts/ci-local.sh helm      # chart lint + kubeconform + alert rules: promtool check + promtool test
cd app && docker compose run --build --rm tests     # app tests (incl. the 3 metrics tests)
```

## 🚨 An alert fired

| Alert | First command | Runbook |
|---|---|---|
| `TaskapiDown` | `kubectl -n <ns> get pods -l app.kubernetes.io/component=api` | [07-monitoring.md#-runbook-taskapidown](07-monitoring.md#-runbook-taskapidown) |
| `TaskapiHighErrorRate` | Grafana → Task API dashboard → logs panel | [07-monitoring.md#-runbook-taskapihigherrorrate](07-monitoring.md#-runbook-taskapihigherrorrate) |
| `TaskapiHighLatency` | dashboard: which route? CPU at the limit? | — |
| `TaskapiPodRestarting` | `kubectl -n <ns> describe pod <pod>` (OOMKilled?), `kubectl logs --previous` | — |

## 🔧 Fixes that came up in this phase

```bash
kubectl -n monitoring delete pod -l app=kube-prometheus-stack-operator   # Prometheus objects without pods / rules not reloaded
kubectl -n monitoring delete sts loki --cascade=orphan                   # "volumeClaimTemplates: field is immutable"
kubectl -n kube-system rollout restart deploy/coredns                    # DNS timeouts after a Docker restart
docker builder prune -f                                                  # free space inside Docker's disk (cache only)
```

## ⛔ Don't

```bash
kubectl rollout restart deploy/kps-…       # changes the Deployment → Argo CD self-heal fights it; delete the pod instead
kubectl -n argocd patch application … '{"operation":{"sync":{}}}'   # without syncOptions: RespectIgnoreDifferences is OFF
                                                                    # (it replaced dev's DB password once, Step 7.7)
helm install prometheus …                  # Argo CD owns the stack
```

## 🧹 Clean up

```bash
terraform -chdir=terraform/local/platform destroy && terraform -chdir=terraform/local/cluster destroy
docker image prune -a                      # optional: unused images (all re-downloadable); asks first
```
