# Phase 3 commands: Kubernetes (kind) + Helm (cheat sheet)

Every command from [03-kubernetes-helm.md](03-kubernetes-helm.md), step by step. Each line has a comment that says
what it does, and each step ends with **✅ Expect**: what you should see if it worked.
Run everything **inside Ubuntu (WSL)**, in the **project root**. Docker Desktop must be running.

## ⚡ Quick: everything with one command

```bash
docker compose stop              # free RAM: the Phase 1 stack isn't needed (data kept)
bash scripts/k8s-up.sh           # cluster + Envoy Gateway + metrics-server + platform + dev release (Helm)
bash scripts/k8s-up.sh prod      # the same, plus the prod release
```

✅ Expect: `curl -s http://taskapi-dev.localhost:8090/health` → `{"status":"ok",...}`. Safe to re-run any time.

The steps below are the **manual** way (plain YAML, namespace `taskapi`), in the order the doc uses them.

---

## Step 3.2: Create the cluster

```bash
docker compose stop                                  # free RAM; the Phase 1 stack isn't needed now (data kept)
kind create cluster --config k8s/kind-cluster.yaml   # make 3 node containers (~45 s)
kubectl get nodes -o wide                            # list the nodes
kubectl get pods -A                                  # list every pod in every namespace (-A = all)
```

✅ Expect: 3 nodes (`devops-lab-control-plane`, `devops-lab-worker`, `devops-lab-worker2`), all `Ready`.
All system pods `Running`.

If `kind create` says a port is already taken, find out who uses it (in **PowerShell**, not Ubuntu):

```powershell
netsh int ipv4 show excludedportrange protocol=tcp     # ports Windows reserves for itself
Get-NetTCPConnection -LocalPort 8080 -State Listen     # which process listens on port 8080?
Get-Process -Id 7392                                   # the name of that process (use the OwningProcess number)
```

## Step 3.3: Namespace, ConfigMap, Secret

```bash
kubectl apply -f k8s/manifests/00-namespace.yaml -f k8s/manifests/10-configmap.yaml   # create the namespace + settings
kubectl -n taskapi create secret generic taskapi-db --from-literal=password="$(openssl rand -hex 24)"   # random DB password
kubectl -n taskapi get configmap,secret              # list both
kubectl -n taskapi describe secret taskapi-db        # show the Secret's keys and SIZES (never the value)
```

✅ Expect: `taskapi-config` and `taskapi-db` are listed. `describe` shows `password:  48 bytes`.

## Step 3.4: PostgreSQL (StatefulSet + disk)

```bash
kubectl apply -f k8s/manifests/20-postgres.yaml                         # create the database
kubectl -n taskapi rollout status statefulset/postgres --timeout=180s   # wait until it's ready
kubectl -n taskapi get pods,pvc -o wide                                 # the pod and its disk claim
kubectl get pv                                                          # the real disk (cluster-wide, no -n)
```

✅ Expect: `postgres-0` is `1/1 Running`. PVC `data-postgres-0` is `Bound`, `1Gi`.

## Step 3.5: The migration (Job)

```bash
kubectl apply -f k8s/manifests/30-migrate-job.yaml                                  # start the migration Job
kubectl -n taskapi wait --for=condition=complete job/taskapi-migrate --timeout=240s  # wait until it's done
kubectl -n taskapi get job,pods -l app.kubernetes.io/component=migrate               # the Job and its pod (-l = filter by label)
kubectl -n taskapi logs job/taskapi-migrate -c wait-for-db                           # log of the init container (-c = which container)
# Proof the tables exist: run psql INSIDE the database pod
kubectl -n taskapi exec postgres-0 -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "\dt" -c "select * from alembic_version"'
```

✅ Expect: `wait` prints `condition met`. Job `Complete 1/1`, pod `Completed`. `psql` lists the tables `tasks` and
`alembic_version`, and the version is `0001`.

## Step 3.6: The API (Deployment + Service)

```bash
kubectl apply -f k8s/manifests/40-api.yaml                            # create the API Deployment + Service
kubectl -n taskapi rollout status deployment/taskapi --timeout=180s   # wait until all API pods are ready
kubectl -n taskapi get deploy,rs,pods,svc,endpointslices -o wide      # the whole chain in one list
kubectl -n taskapi logs deploy/taskapi --tail=5                       # last 5 log lines of one API pod
```

✅ Expect: deployment `2/2`, 2 API pods `1/1 Running` (on different nodes), Service `taskapi` with port `80`,
and the EndpointSlice lists 2 pod IPs. The log shows `GET /ready ... 200 OK` and `GET /health ... 200 OK`
(the kubelet's probes, every 5 s).

Talk to it through a temporary tunnel:

```bash
kubectl -n taskapi port-forward svc/taskapi 8001:80 &     # tunnel: laptop 8001 → Service 80 → pod 8000 (& = in background)
curl -s localhost:8001/health                             # is it alive?
curl -s -X POST localhost:8001/tasks -H 'Content-Type: application/json' -d '{"title":"Learn Kubernetes"}'   # save a task
curl -s localhost:8001/tasks                              # list the tasks
kill %1                                                   # stop the tunnel (%1 = background job number 1)
```

✅ Expect: `{"status":"ok",...}`, then the new task, then a list that contains it.

## Step 3.7: The front door (Gateway API + Envoy Gateway)

```bash
# 1) Install Envoy Gateway (the program that receives outside traffic) with Helm
helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 \
  -n envoy-gateway-system --create-namespace --wait --timeout 5m
kubectl get crd | grep gateway        # the new object types it added (Gateway, HTTPRoute, ...)

# 2) The front door (platform) and the route (app)
kubectl apply -f k8s/manifests/00-namespace.yaml        # re-apply: adds the gateway-access label
kubectl apply -f k8s/platform/gateway.yaml              # create the Gateway (listens for outside traffic)
kubectl -n envoy-gateway-system wait --for=condition=Programmed gateway/main --timeout=180s   # wait until it's live
kubectl apply -f k8s/manifests/50-httproute.yaml        # the rule: taskapi.localhost → Service taskapi

# 3) Check and call it
kubectl -n envoy-gateway-system get gateway,svc,pods -o wide   # the Gateway, its Service and the Envoy pods
kubectl -n taskapi get httproute taskapi -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status}{"\n"}{end}'   # did the Gateway accept the route?
curl -s http://taskapi.localhost:8090/health            # call the API from the laptop, through the front door
curl.exe -s http://taskapi.localhost:8090/tasks         # the same from Windows PowerShell (curl.exe, not curl)
```

✅ Expect: the route status prints `Accepted=True` and `ResolvedRefs=True`. `/health` → `{"status":"ok",...}`.
You can also open `http://taskapi.localhost:8090/tasks` in your browser.

## Experiments A–G (Step 3.8)

### A: Self-healing (delete a pod)

```bash
kubectl -n taskapi get pods -l app.kubernetes.io/component=api -o wide   # the API pods now
kubectl -n taskapi delete pod <one-api-pod-name> --wait=false            # kill one (don't wait for it)
kubectl -n taskapi get pods -l app.kubernetes.io/component=api -o wide   # look again right away
kubectl -n taskapi rollout status deploy/taskapi                         # wait until it's back to full
```

✅ Expect: a **new** pod with a new name appears within seconds. Back to 2 ready pods.

### B: Routing by hostname

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://taskapi.localhost:8090/health   # our host (print only the status code)
curl -s -o /dev/null -w "%{http_code}\n" http://other.localhost:8090/health     # a host without a route
```

✅ Expect: `200` for `taskapi.localhost`, `404` for `other.localhost` (Envoy has no rule for it).

### C: Zero-downtime rolling update

```bash
# Background load: send requests for 75 s and save only the status codes to /tmp/codes.txt
( end=$((SECONDS+75)); while [ $SECONDS -lt $end ]; do
    curl -s -m 2 -o /dev/null -w "%{http_code}\n" http://taskapi.localhost:8090/health; sleep 0.1
  done ) > /tmp/codes.txt &

# The update: new image + matching APP_VERSION, in one change
kubectl -n taskapi patch deployment taskapi -p '{"spec":{"template":{"spec":{"containers":[{"name":"api","image":"ghcr.io/valinfernanda/taskapi:sha-5618b63","env":[{"name":"APP_VERSION","value":"sha-5618b63"}]}]}}}}'
kubectl -n taskapi annotate deployment taskapi kubernetes.io/change-cause="image sha-5618b63 (PR #5)" --overwrite   # note WHY (shows in history)
kubectl -n taskapi rollout status deploy/taskapi     # watch the update finish
kubectl -n taskapi get rs -o wide                    # old ReplicaSet → 0 pods, new one → 2 pods
kubectl -n taskapi rollout history deploy/taskapi    # list of versions (revisions)
wait; sort /tmp/codes.txt | uniq -c                  # wait for the load to end, then count each status code
```

✅ Expect: only `200` in the count (no `502`/`503`) = zero downtime.

### D: A broken release, and rollback

```bash
kubectl -n taskapi set image deployment/taskapi api=ghcr.io/valinfernanda/taskapi:sha-doesnotexist   # deploy a tag that doesn't exist
kubectl -n taskapi annotate deployment taskapi kubernetes.io/change-cause="typo: image tag does not exist" --overwrite   # note why
kubectl -n taskapi get pods -l app.kubernetes.io/component=api          # ~25 s later: see the new pod fail
kubectl -n taskapi describe pod <the-new-pod> | sed -n '/^Events:/,$p'   # only the Events part: WHY it fails
curl -s http://taskapi.localhost:8090/health                             # is the site down?

kubectl -n taskapi rollout history deploy/taskapi    # list the versions
kubectl -n taskapi rollout undo deploy/taskapi       # go back to the previous version
kubectl -n taskapi rollout status deploy/taskapi     # wait until it's done
kubectl -n taskapi rollout history deploy/taskapi    # the undo is a new revision at the bottom
```

✅ Expect: the new pod is `ImagePullBackOff`, Events say `not found`, but `/health` still answers (the old pods
keep running). After `undo`: 2 healthy pods, no failing pod.

### E: The database dies (liveness vs readiness) ⚠️

```bash
kubectl -n taskapi scale statefulset postgres --replicas=0                  # "turn the database off"
kubectl -n taskapi get pods                                                 # API pods: Running but 0/1 (not ready)
curl -s -w " [HTTP %{http_code}]\n" http://taskapi.localhost:8090/tasks     # what does the user get?
kubectl -n taskapi get events --field-selector reason=Unhealthy | tail -3   # the failed probe messages

# How long does /ready take when the DB is gone? (run inside an API pod)
kubectl -n taskapi exec <api-pod> -- python -c "import time,urllib.request as u
t=time.time()
try: u.urlopen('http://127.0.0.1:8000/ready')
except Exception as e: print('ready', e.code)
print('took %.1f s' % (time.time()-t))"

# Why was it slow? Look at the DNS settings and time two lookups
kubectl -n taskapi exec <api-pod> -- cat /etc/resolv.conf
kubectl -n taskapi exec <api-pod> -- python -c "import socket,time
for h in ('postgres','postgres.taskapi.svc.cluster.local.'):
    t=time.time()
    try: socket.getaddrinfo(h,5432); r='found'
    except Exception as e: r=type(e).__name__
    print('%-40s %-10s %.2f s' % (h, r, time.time()-t))"

# Which pods does the Service think are ready? And what does Envoy think?
kubectl -n taskapi get endpointslice -l kubernetes.io/service-name=taskapi \
  -o jsonpath='{range .items[*].endpoints[*]}{.addresses[0]} ready={.conditions.ready}{"\n"}{end}'
kubectl -n envoy-gateway-system port-forward <envoy-pod> 19000:19000 &      # tunnel to Envoy's admin page
curl -s localhost:19000/clusters | grep taskapi | grep health_flags        # health of each backend pod

# The fix: re-apply the 2 changed files, then restart the API pods so they read the new env
kubectl apply -f k8s/manifests/10-configmap.yaml -f k8s/manifests/50-httproute.yaml
kubectl -n taskapi rollout restart deployment/taskapi     # needed: env vars are only read at start
kubectl -n taskapi exec <api-pod> -- printenv DB_HOST     # check the pod got the new value

kubectl -n taskapi scale statefulset postgres --replicas=1   # turn the database back on
```

✅ Expect: the API pods stay `Running` (liveness OK) but go `0/1` (not ready). With the fix, the curl gets
`no healthy upstream [HTTP 503]`; without it you saw `[HTTP 500]`. `printenv DB_HOST` →
`postgres.taskapi.svc.cluster.local.`. After the DB is back, `/tasks` is `[HTTP 200]` again by itself.

### F: Does the data survive a database pod delete?

```bash
curl -s -X POST http://taskapi.localhost:8090/tasks -H 'Content-Type: application/json' -d '{"title":"Survive a pod delete"}'   # save a task
kubectl -n taskapi delete pod postgres-0                # kill the database pod
kubectl -n taskapi rollout status statefulset/postgres  # wait until the new postgres-0 is ready
kubectl -n taskapi get pod postgres-0 -o wide           # the new pod (look at AGE)
kubectl -n taskapi get pvc                              # the same disk as before?
curl -s http://taskapi.localhost:8090/tasks             # is the task still there?
```

✅ Expect: `postgres-0` has a new AGE, the PVC is the **same** volume as in Step 3.4, and `Survive a pod delete`
is still in the list.

### G: Autoscaling under load (HPA)

```bash
# Install metrics-server (measures CPU/RAM; the HPA needs it)
helm install metrics-server metrics-server --repo https://kubernetes-sigs.github.io/metrics-server/ \
  --version 3.14.0 -n kube-system --set "args={--kubelet-insecure-tls}" --wait --timeout 3m
kubectl top nodes                 # CPU/RAM per node (works ~45 s after the install)
kubectl -n taskapi top pods       # CPU/RAM per pod

kubectl apply -f k8s/manifests/40-api.yaml     # undo the hand changes from C/D: back to what the file says
kubectl apply -f k8s/manifests/60-hpa.yaml     # create the autoscaler
kubectl -n taskapi get hpa                     # its target and current CPU

# Make load: a busybox pod with 8 loops calling the API non-stop for 180 s
kubectl create namespace load
kubectl -n load run load --image=busybox:1.37 --restart=Never -- sh -c \
  'for i in 1 2 3 4 5 6 7 8; do (while true; do wget -q -O /dev/null http://taskapi.taskapi.svc.cluster.local/tasks; done) & done; sleep 180'
watch -n 5 kubectl -n taskapi get hpa        # refresh every 5 s (Ctrl+C to stop); or: kubectl -n taskapi get hpa -w
```

✅ Expect: `kubectl top` prints numbers (not `metrics not available`). HPA `TARGETS` shows a % (not `<unknown>`).
Under load: REPLICAS goes `2 → 6`; a few minutes after the load ends it goes back to `2`.
Clean up: `kubectl delete namespace load`.

## Step 3.9: Helm (the same app as a chart)

### Check the chart without installing

```bash
helm lint helm/taskapi -f helm/taskapi/values-prod.yaml                               # syntax + best practices
helm template taskapi helm/taskapi -n taskapi-prod -f helm/taskapi/values-prod.yaml   # print all the YAML it would make
helm template taskapi helm/taskapi -f helm/taskapi/values-dev.yaml -s templates/deployment.yaml   # print only one file
helm template taskapi helm/taskapi --set postgres.enabled=false                       # a wrong setting on purpose
```

✅ Expect: `lint` → `1 chart(s) linted, 0 chart(s) failed`. The last command fails with
`database.externalHost is required when postgres.enabled=false` (the chart catches the mistake).

### Install dev, then prod

```bash
kubectl delete namespace taskapi               # ⚠️ remove the plain-YAML install (incl. its database disk)
kubectl apply -f k8s/platform/namespaces.yaml  # create taskapi-dev + taskapi-prod

helm upgrade --install taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --wait --timeout 5m   # install dev
helm list -A                                     # all Helm releases
helm test taskapi -n taskapi-dev                 # run the chart's own test pod
kubectl -n taskapi-dev logs taskapi-test-health  # what the test pod printed
curl -s http://taskapi-dev.localhost:8090/health # call dev through the front door

helm upgrade --install taskapi helm/taskapi -n taskapi-prod -f helm/taskapi/values-prod.yaml --wait --timeout 6m   # install prod
kubectl -n taskapi-prod get pods -o wide         # prod pods and their nodes
kubectl -n taskapi-prod get hpa,pdb              # prod's autoscaler + disruption budget

# Dev and prod are separate: each has its own database
curl -s -X POST http://taskapi.localhost:8090/tasks     -H 'Content-Type: application/json' -d '{"title":"Hello from prod"}'
curl -s -X POST http://taskapi-dev.localhost:8090/tasks -H 'Content-Type: application/json' -d '{"title":"Hello from dev"}'
curl -s http://taskapi.localhost:8090/tasks      # prod list
curl -s http://taskapi-dev.localhost:8090/tasks  # dev list
```

✅ Expect: `helm list -A` shows `taskapi` in `taskapi-dev` and `taskapi-prod`, both `deployed`. `helm test` →
`Phase: Succeeded`. Each list has **only its own** task (prod doesn't see dev's).

### Upgrade, history, rollback

```bash
helm upgrade taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --set image.tag=sha-5618b63 --wait   # new image
kubectl -n taskapi-dev get jobs                  # the hook ran a NEW migrate Job
curl -s http://taskapi-dev.localhost:8090/health # version is now sha-5618b63
helm history taskapi -n taskapi-dev              # list the revisions
helm rollback taskapi 1 -n taskapi-dev --wait    # back to revision 1
helm history taskapi -n taskapi-dev              # the rollback is a new revision
curl -s http://taskapi-dev.localhost:8090/health # version is the old one again
```

✅ Expect: `/health` shows `"version":"sha-5618b63"` after the upgrade and the previous version after the rollback.
`helm history` grows by one line each time.

### Config change → automatic rollout

```bash
helm upgrade taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --set app.logLevel=warning --wait   # change one setting
kubectl -n taskapi-dev get pods -l app.kubernetes.io/component=api          # are the API pods new?
kubectl -n taskapi-dev get configmap taskapi-config -o jsonpath='{.data}'   # the settings now in the ConfigMap
helm get values taskapi -n taskapi-dev                                      # what was passed to this release
```

✅ Expect: the API pods have a fresh AGE (restarted by themselves, no `rollout restart` needed), and the ConfigMap
shows `"APP_LOG_LEVEL":"warning"`.

---

## 🔍 Debug: status → first command

| Status | First command |
|---|---|
| `Pending` | `kubectl -n <ns> describe pod <pod>` → Events |
| `ImagePullBackOff` / `CreateContainerConfigError` | `describe pod` → Events (no logs: it never ran) |
| `CrashLoopBackOff` | `kubectl -n <ns> logs <pod> --previous` |
| `Running` but `0/1` | `describe pod` → *Readiness probe failed* |
| Gateway URL → 404 | `kubectl get httproute -A` + its status |
| `kubectl top` → metrics not available | `kubectl -n kube-system get pods \| grep metrics` |

## ⏹️ Stop / delete

```bash
kind delete cluster --name devops-lab    # ⚠️ remove the whole cluster (3 node containers + everything inside)
bash scripts/k8s-up.sh prod              # rebuild everything (cluster + platform + dev + prod) in ~3 min
docker compose start                     # bring the Phase 1 stack back on http://localhost:8000
```

| Command | What disappears |
|---|---|
| `kubectl delete -f k8s/manifests/40-api.yaml` | Only the API (Deployment + Service) |
| `helm uninstall taskapi -n taskapi-dev` | The dev release (the database disk/PVC may stay) |
| `kubectl delete namespace taskapi` | ⚠️ Everything in it: app, Secret, **database disk** |
| `kind delete cluster --name devops-lab` | ⚠️ The whole cluster |

To only free RAM for a while, stop the 3 node containers and start them again later:

```bash
docker stop devops-lab-control-plane devops-lab-worker devops-lab-worker2    # pause the cluster
docker start devops-lab-control-plane devops-lab-worker devops-lab-worker2   # resume it (~1 min to be ready)
```
