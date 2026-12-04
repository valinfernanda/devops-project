# Phase 6 commands: Argo CD / GitOps (cheat sheet)

Short version of [06-argocd.md](06-argocd.md): only the commands, grouped by what you want to do. Run
everything **inside Ubuntu (WSL)**, in the **project root**. Docker Desktop must be running.

> 🔑 The big change: you **don't** run `helm upgrade` or `kubectl apply` for the app anymore. You change Git
> (a PR), and Argo CD applies it. The commands below are for **looking**, and for the rare emergency.

## ▶️ Start: cluster + platform + Argo CD (the app follows by itself)

```bash
terraform -chdir=terraform/local/cluster  init && terraform -chdir=terraform/local/cluster  apply
terraform -chdir=terraform/local/platform init && terraform -chdir=terraform/local/platform apply   # incl. Argo CD + root app
kubectl -n argocd get applications            # wait until root, taskapi-dev, taskapi-prod are Synced Healthy
```

Test a branch before merging (root follows it instead of `main`; the Application files must name it too):

```bash
terraform -chdir=terraform/local/platform apply -var gitops_revision=my-branch
terraform -chdir=terraform/local/platform apply                  # back to main
```

## 🖥️ The UI

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```
Open <http://argocd.localhost:8090>, user `admin`.

## ✅ Look at the state

```bash
kubectl -n argocd get applications                                   # SYNC STATUS + HEALTH STATUS
kubectl -n argocd get application taskapi-dev -o jsonpath='{.status.sync.revision}{"\n"}'   # Git commit running
kubectl -n argocd get application taskapi-dev \
  -o jsonpath='{.status.operationState.phase}: {.status.operationState.message}{"\n"}'     # last/current sync
kubectl -n argocd get application taskapi-dev \
  -o jsonpath='{range .status.history[*]}{.id}  {.revision}  {.deployedAt}{"\n"}{end}'      # deploy history = commits
kubectl -n taskapi-dev get deploy taskapi -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
curl http://taskapi-dev.localhost:8090/health ; curl http://taskapi.localhost:8090/health
```

## 🚀 Deploy

| What | How |
|---|---|
| New version to **dev** | merge any PR to `main` → CI's `deploy-dev` job commits the new tag → Argo CD deploys (~2–3 min) |
| Change dev settings | PR that edits `helm/taskapi/values-dev.yaml` |
| New version to **prod** | `bash scripts/promote.sh` → `git push -u origin promote/prod-<tag>` → PR → merge |
| Don't wait for the poll (~60 s) | `kubectl -n argocd annotate application taskapi-dev argocd.argoproj.io/refresh=normal --overwrite` |

## ↩️ Roll back

```bash
# on GitHub: open the merged PR → "Revert" → merge the revert PR. Locally, on a branch:
git revert <commit> && git push
# if the bad sync is still running/retrying, stop it, so the revert gets applied:
kubectl -n argocd patch application taskapi-dev --type merge -p '{"status":{"operationState":{"phase":"Terminating"}}}'
```

## 🔍 Something's wrong

```bash
kubectl -n taskapi-dev get pods                                       # ImagePullBackOff? Init:0/1?
kubectl -n taskapi-dev logs job/taskapi-migrate --all-containers      # the migration hook (wave -1)
kubectl -n taskapi-dev logs pod/taskapi-test-health                   # the PostSync smoke test
kubectl -n argocd get application taskapi-dev -o yaml | less          # conditions, operationState, resources
kubectl -n argocd logs statefulset/argocd-application-controller --tail=50
```

## ✅ Checks before pushing (same as CI)

```bash
bash scripts/ci-local.sh helm        # helm lint + render + kubeconform for dev/prod/k3s, and gitops/
bash scripts/ci-local.sh terraform   # after changing terraform/ (argocd.tf…)
```

## ⛔ Don't

```bash
helm upgrade/uninstall taskapi …     # Argo CD owns the app now; uninstall would delete it
kubectl edit/scale … taskapi-dev     # undone within ~30 s (self-heal). Change Git instead
bash scripts/k8s-up.sh               # Phase 3 script: its Helm step fights with Argo CD
```

## 🧹 Clean up

```bash
terraform -chdir=terraform/local/platform destroy && terraform -chdir=terraform/local/cluster destroy
```
