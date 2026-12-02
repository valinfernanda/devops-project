# Phase 3 commands: Kubernetes (kind) + Helm (cheat sheet)

Short version of [03-kubernetes-helm.md](03-kubernetes-helm.md): only the commands, grouped by what you want
to do. Run everything **inside Ubuntu (WSL)**, in the **project root**. Docker Desktop must be running.

## ▶️ Start: everything with one command

```bash
docker compose stop                   # free RAM: the Phase 1 stack isn't needed (data kept)
bash scripts/k8s-up.sh                # cluster + Envoy Gateway + metrics-server + platform + dev (Helm)
bash scripts/k8s-up.sh prod           # ... + the prod release too
```

Safe to re-run any time: it skips or upgrades what already exists.

## ▶️ Start: by hand, plain YAML, no Helm (namespace `taskapi`)

```bash
kind create cluster --config k8s/kind-cluster.yaml
kubectl apply -f k8s/manifests/00-namespace.yaml -f k8s/manifests/10-configmap.yaml
kubectl -n taskapi create secret generic taskapi-db --from-literal=password="$(openssl rand -hex 24)"
kubectl apply -f k8s/manifests/20-postgres.yaml
kubectl -n taskapi rollout status statefulset/postgres --timeout=180s
kubectl apply -f k8s/manifests/30-migrate-job.yaml
kubectl -n taskapi wait --for=condition=complete job/taskapi-migrate --timeout=240s
kubectl apply -f k8s/manifests/40-api.yaml
kubectl -n taskapi rollout status deployment/taskapi --timeout=180s
helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 \
  -n envoy-gateway-system --create-namespace --wait --timeout 5m     # the front-door software
kubectl apply -f k8s/platform/gateway.yaml
kubectl -n envoy-gateway-system wait --for=condition=Programmed gateway/main --timeout=180s
kubectl apply -f k8s/manifests/50-httproute.yaml
```

Order matters: the Secret before any pod that reads it; the database before the migration.
Full explanation: the "Quick path" section in [03-kubernetes-helm.md](03-kubernetes-helm.md).

## ✅ Check it works

```bash
kubectl get nodes                                   # 3 nodes, all Ready
kubectl get pods -A                                 # everything, all namespaces
kubectl -n taskapi get pods -o wide                 # READY 1/1, which NODE
curl -s http://taskapi.localhost:8090/health        # plain-YAML install (namespace taskapi)
curl -s http://taskapi-dev.localhost:8090/health    # Helm dev release
curl -s http://taskapi.localhost:8090/tasks
helm list -A                                        # Helm releases
helm test taskapi -n taskapi-dev                    # the chart's own test
```

Tunnel straight to a Service (skips the Gateway):

```bash
kubectl -n taskapi port-forward svc/taskapi 8001:80     # laptop 8001 → Service 80 (Ctrl+C to stop)
curl -s localhost:8001/health                           # in a second terminal
```

## 🔍 Look inside / debug

```bash
kubectl -n taskapi describe pod <pod>               # Events at the bottom: Pending, ImagePull, probes
kubectl -n taskapi logs <pod>                       # app output
kubectl -n taskapi logs <pod> --previous            # output of the LAST CRASH (CrashLoopBackOff)
kubectl -n taskapi logs job/taskapi-migrate         # the migration
kubectl -n taskapi exec -it <pod> -- sh             # a shell inside the container
kubectl get events -A --sort-by=.metadata.creationTimestamp | tail -30
kubectl top pods -A                                 # CPU/RAM (needs metrics-server)
```

| Status | First command |
|---|---|
| `Pending` | `describe pod` → Events |
| `ImagePullBackOff` / `CreateContainerConfigError` | `describe pod` → Events (no logs: it never ran) |
| `CrashLoopBackOff` | `logs <pod> --previous` |
| `Running` but `0/1` | `describe pod` → *Readiness probe failed* |

## 🔁 Change something

```bash
# Plain YAML: edit the file, then
kubectl apply -f k8s/manifests/40-api.yaml          # Deployment → rolling update by itself
kubectl -n taskapi rollout status deployment/taskapi
kubectl -n taskapi rollout undo deployment/taskapi  # back to the previous version
kubectl -n taskapi rollout restart deployment/taskapi   # after a ConfigMap change (env is read at start)

# A Job can't be changed: delete it, then apply again
kubectl -n taskapi delete job taskapi-migrate --ignore-not-found
kubectl apply -f k8s/manifests/30-migrate-job.yaml

# Helm: one command, migration runs automatically (hook)
helm upgrade taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --set image.tag=sha-<7 chars> --wait
helm history taskapi -n taskapi-dev
helm rollback taskapi <revision> -n taskapi-dev --wait
```

## ⏹️ Stop / delete

| Command | What disappears |
|---|---|
| `kubectl delete -f k8s/manifests/40-api.yaml` | Only the API (Deployment + Service) |
| `helm uninstall taskapi -n taskapi-dev` | The dev release (the database disk/PVC may stay) |
| `kubectl delete namespace taskapi` | ⚠️ Everything in it: app, Secret, **database disk** |
| `kind delete cluster --name devops-lab` | ⚠️ The whole cluster. Rebuild with `bash scripts/k8s-up.sh` |

To only free RAM for a while, stop the 3 node containers and start them again later (the cluster usually
comes back within a minute; if it doesn't, `kind delete cluster` + `bash scripts/k8s-up.sh`):

```bash
docker stop devops-lab-control-plane devops-lab-worker devops-lab-worker2
docker start devops-lab-control-plane devops-lab-worker devops-lab-worker2
```
