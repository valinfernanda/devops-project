# Phase 6: CD / GitOps with Argo CD

> 🎯 **Phase objective:** stop deploying by typing commands. From now on **Git is the deploy button**: a tool
> inside the cluster, **Argo CD**, watches this repository and keeps the cluster equal to what `main` says,
> all the time. Deploying = merging a pull request. Rolling back = reverting one. A change made by hand
> with `kubectl` is undone within a minute.

**Status:** ✅ built and verified on the kind cluster (4 Dec 2026): Argo CD installed by Terraform, dev and prod
taken over from Helm **without downtime**, 5 experiments, 6 real problems found and fixed · 👤 still yours:
the GitHub setup for automatic dev deploys (Step 6.7), merging the PR, and your first promotion to prod (Step 6.8)

**Legend:** ✅ done · ⏳ waiting · ⚠️ problem found · 👤 you must do this · 🧪 experiment

> New words (GitOps, reconcile, Application, AppProject, sync, health, self-heal, prune, sync wave, hook,
> app of apps, deploy key, promotion…) are explained in **Step 6.1**, and all of them are in the
> [glossary](glossary.md). Owner of this phase: **🤝 shared**: the platform team installs Argo CD, the app team
> owns its `values-*.yaml` and decides what runs where.

---

## 🧭 Programmer or DevOps? How to read this phase

This is the phase where the two jobs meet. A programmer's daily life changes the most: **you never run
`helm upgrade` again**. You merge, and the cluster follows.

| Step | Owner | What a programmer should know | What a DevOps engineer takes from it |
|---|---|---|---|
| 6.1 GitOps in plain words | 🤝 Shared | ⭐ "Merge = deploy. Revert = rollback." | Push vs pull deploys, every Argo CD word |
| 6.2 Install Argo CD with Terraform | 🛠️ DevOps | Where the UI is | Platform software as code, app of apps bootstrap |
| 6.3 The `gitops/` folder, file by file | 🤝 Shared | ⭐ Which line decides the version in dev/prod | AppProject fences, sync policy, ignoreDifferences |
| 6.4 Test from a branch, take over dev | 🛠️ DevOps | — | ⭐ 3 real problems: lost DB password, a deadlocked install, a stuck sync |
| 6.5 Take over prod without downtime | 🛠️ DevOps | — | Adopting Helm releases, why `helm uninstall` would have been a disaster |
| 6.6 🧪 Experiments | 🤝 Shared | ⭐ Deploy by commit, rollback by revert | Self-heal, prune, a bad release that never reached users |
| 6.7 CI deploys to dev | 🤝 Shared | Your merge reaches dev by itself | Deploy key, environment, ruleset bypass, `[skip ci]`, chart checks |
| 6.8 Promote to prod | 🤝 Shared | ⭐ Prod changes only through a reviewed PR | Promotion, why yq reformatted our YAML |
| 6.9 Merge, then check | 👤 You | What to look at after merging | Switching from a test branch to `main` safely |

**Fast reading path:** 6.1 → 6.3 → 6.6 → 6.8. Then 6.4 for the war stories.

---

## Where are we now?

```mermaid
flowchart TD
    P5(["Phase 5: Ansible ✅<br/>(VMs + k3s)"]) --> A
    A["6.1 GitOps in plain words"] --> B["6.2 Argo CD installed by Terraform"]
    B --> C["6.3 gitops/ folder: 1 project + 2 Applications"]
    C --> D["6.4 Branch test + dev taken over<br/>⚠️ 3 real problems → chart 0.2.0"]
    D --> E["6.5 prod taken over, 0 errors"]
    E --> F["6.6 🧪 self-heal, deploy, bad release, revert, prune"]
    F --> G["6.7 CI: chart checks + deploy-dev job"]
    G --> H["6.8 promote.sh: dev → prod by PR"]
    H --> I["6.9 👤 merge, GitHub setup, first promotion"]
    I --> P7(["Phase 7: Monitoring"])

    classDef done fill:#2e7d32,color:#fff
    classDef you fill:#f9a825,color:#000
    class A,B,C,D,E,F,G,H,P5 done
    class I you
```

### What we end up with

```mermaid
flowchart LR
    dev["you"] -- "PR → review → merge" --> main["GitHub: main<br/>helm/taskapi + values-*.yaml<br/>gitops/apps/"]
    main -- "push to main" --> ci["CI: test, scan, build"]
    ci -- "image sha-abc1234" --> ghcr["GHCR"]
    ci -- "deploy-dev job:<br/>commit image.tag = sha-abc1234<br/>into values-dev.yaml" --> main
    subgraph kind["kind cluster (laptop)"]
        argo["Argo CD<br/>(namespace argocd)"]
        d["taskapi-dev"]
        p["taskapi-prod"]
    end
    argo -- "polls every ~60 s<br/>(pull, not push)" --> main
    argo -- "apply + keep equal" --> d & p
    ghcr -- "image pulled by" --> d & p
    dev -. "promote.sh → PR<br/>(values-prod.yaml)" .-> main
```

| Who | Does what | Never does |
|---|---|---|
| **CI** (GitHub Actions) | tests, builds, scans, pushes the image; writes the new **tag** into `values-dev.yaml` | talk to the cluster (it has **no** cluster credentials) |
| **Argo CD** (in the cluster) | reads Git, renders the chart, applies it, keeps it equal, shows status | build anything, or decide versions |
| **You** | review + merge PRs; promote to prod with a PR | `kubectl apply` / `helm upgrade` by hand |
| **Terraform** | installs Argo CD itself + the one "root" Application | deploy the app |

### New files in this phase

```
gitops/
└── apps/                          ← what the "root" Application reads (app of apps)
    ├── project-taskapi.yaml       ← AppProject: the fence (this repo only, 2 namespaces, no cluster-wide objects)
    ├── taskapi-dev.yaml           ← Application: helm/taskapi + values-dev.yaml → namespace taskapi-dev
    └── taskapi-prod.yaml          ← Application: helm/taskapi + values-prod.yaml → namespace taskapi-prod
terraform/modules/k8s-platform/
└── argocd.tf                      ← namespace argocd + Argo CD (Helm chart) + the root Application
scripts/
└── promote.sh                     ← dev → prod: makes a branch + commit that sets the prod tag
docs/
├── 06-argocd.md                   ← this guide
└── 06-commands.md                 ← one-page command cheat sheet for this phase
```

Changed files:
[`helm/taskapi/`](../helm/taskapi/) chart **0.2.0** (sync waves + Argo CD hooks; `image.tag` now set in `values-dev.yaml`
and `values-prod.yaml`) ·
[`terraform/local/platform/`](../terraform/local/platform/) (turns Argo CD on, new variables `gitops_repo_url`,
`gitops_revision`) ·
[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) (new jobs `helm` and `deploy-dev`) ·
[`scripts/ci-local.sh`](../scripts/ci-local.sh) (step 11 + `helm` mode) ·
[`scripts/k8s-up.sh`](../scripts/k8s-up.sh) (warning: Phase 3 only).

---

## Step 6.1: GitOps and Argo CD in plain words

### 🎯 Objective
Understand what changes, and every new word, before touching anything.

### 📚 Concept: how we deployed until now ("push")

Phases 3–5: **someone with cluster credentials runs a command** (`helm upgrade --install …`), from a laptop or
from Ansible. That has three problems you already met:

| Problem | Where you saw it |
|---|---|
| Nobody knows what really runs: `helm list` says "revision 2", but which commit was that? | Phase 3, Exp. D (`rollout undo`) |
| A hand change (`kubectl scale`, `kubectl edit`) stays forever, silently different from the files: **drift** | Phase 3, Exp. D; Phase 5, Step 5.8 |
| To deploy from CI, CI would need admin access to the cluster: a juicy secret to steal | — |

And one you'll see in Step 6.4 for real: **dev was running chart 0.1.0 while Git said 0.1.1**. Nobody had
noticed, because nothing compares the two.

### 📚 Concept: GitOps ("pull")

**GitOps** = four rules:
1. The **desired state** of the cluster is written in **Git** (our chart + values files).
2. Git is the **only** way to change it (PRs, review, CI), so Git history *is* the deployment history.
3. A program **inside** the cluster **pulls** from Git (the cluster reaches out; nothing reaches in).
4. That program **reconciles** continuously: compare Git with the cluster, fix any difference.

Rule 4 is the same idea as Ansible's idempotency (Phase 5), but **every minute, forever**, instead of when
you run a playbook.

```mermaid
flowchart LR
    subgraph push["Before (push)"]
        h["laptop / Ansible / CI<br/>(has cluster admin)"] -- "helm upgrade" --> c1["cluster"]
    end
    subgraph pull["Now (pull = GitOps)"]
        g["Git"] -- "read every ~60 s" --> a["Argo CD (inside)"] -- "apply, fix drift" --> c2["cluster"]
    end
```

### 📚 Concept: the Argo CD words you need

| Word | Meaning | Ours |
|---|---|---|
| **Application** | A Kubernetes object (type made by Argo CD) saying: "take *this path* in *this repo* at *this branch*, render it, and keep *this namespace* equal to it" | `taskapi-dev`, `taskapi-prod`, `root` |
| **AppProject** | A fence around Applications: which repos, which namespaces, which kinds of object are allowed | `taskapi` |
| **Sync status** | **Synced** = cluster equals Git. **OutOfSync** = something differs | |
| **Health status** | Is it *working*? **Healthy**, **Progressing** (rolling out), **Degraded** (broken), **Missing** (not created yet) | |
| **Sync** (operation) | Argo CD applying Git to the cluster (like `kubectl apply`), in a defined order | |
| **Auto-sync** | Sync by itself when Git changes (no button) | on for dev and prod |
| **Self-heal** | Also sync when the *cluster* changes (someone edited it) | on |
| **Prune** | Delete objects that were removed from Git | on |
| **Sync wave** | Order number on an object (`argocd.argoproj.io/sync-wave`). Lower first; Argo CD waits for each wave to be healthy | Secret+DB = -2, migration = -1, app = 0 |
| **Hook** | A one-off object run at a moment of the sync: `PreSync`, `Sync`, `PostSync` | migration Job, smoke-test Pod |
| **App of apps** | One Application whose files are… other Applications | `root` → `gitops/apps/` |
| **Refresh** | Argo CD re-reading Git now instead of waiting for the next poll | |

> 💡 **Argo CD renders Helm charts but doesn't use Helm releases.** It runs `helm template` (text out) and
> applies the result itself. So `helm list` shows nothing for our app, and `helm rollback` doesn't exist
> anymore. That's intended: Git is the history. This difference causes 2 of our 6 real problems.

### 🛠️ Tool
**Argo CD v3.6.4** (CNCF graduated project), installed from its official Helm chart **argo-cd 10.20.4**, plus the
tiny **argocd-apps 2.0.10** chart for the first Application. Alternatives you'll hear about: **Flux** (same idea,
no UI by default), Argo CD **Image Updater** (another way to bump tags, Step 6.7 explains why we didn't).

---

## Step 6.2: Install Argo CD with Terraform

### 🎯 Objective
Argo CD running in namespace `argocd`, its UI at <http://argocd.localhost:8090>, and **one** Application
(`root`) that points it at `gitops/apps/` in this repository.

### ❓ Why Terraform (and not `kubectl apply -f install.yaml`)?
Argo CD is **platform software**: one per cluster, shared by every team, like the Gateway and metrics-server
that Terraform already installs (Phase 4). Same owner, same tool, same review process. The apps themselves
are **not** in Terraform (Step 4.2's rule): they change many times a day and now belong to Argo CD.

### 📄 File: [`terraform/modules/k8s-platform/argocd.tf`](../terraform/modules/k8s-platform/argocd.tf)

Three resources, all behind `install_argocd` (`count = 0` → not created; AKS in Phase 8 can choose):

| Resource | What | Important lines |
|---|---|---|
| `kubernetes_namespace_v1.argocd` | namespace `argocd` | labels: Pod Security **restricted** (Argo CD's pods comply: they started without a single rejection) + `gateway-access=true` (may attach the UI route to our Gateway) |
| `helm_release.argocd` | Argo CD itself | `server.insecure = true` (see below) · `timeout.reconciliation = 60s` · `dex` and `notifications` off · `server.httproute` → `argocd.localhost` on Gateway `main` |
| `helm_release.argocd_root_app` | the **root** Application | source `gitops/apps` @ `var.gitops_revision` · project `default` · auto-sync + prune + self-heal |

Every setting explained:

- **`server.insecure = true`**: the Argo CD server normally only speaks HTTPS and redirects plain HTTP to
  HTTPS. Our Gateway listens on plain HTTP (`127.0.0.1:8090`), so the browser would bounce forever between
  the two. On a real cluster you'd put TLS on the Gateway (cert-manager, Phase 8) and keep this.
- **`timeout.reconciliation = 60s` (+10 s jitter)**: how often Argo CD asks Git "anything new?". Default
  120 s + up to 60 s. GitHub can't send a **webhook** to a laptop, so polling is all we have; 60 s makes the
  demos quicker. With a webhook (real cluster), keep the default.
- **`dex` off**: Dex = single sign-on (log in with GitHub/Entra ID). We log in as `admin`. **`notifications`
  off**: Slack/e-mail on sync events; alerting is Phase 7's topic. Each is one pod less on the laptop.
- **Why the `argocd-apps` chart for the root Application?** Same trap as the Gateway in Phase 4 (Step 4.7):
  `kubernetes_manifest` asks the cluster about the type **during plan**, and the type `Application` only
  exists after Argo CD is installed. `helm_release` only talks to the cluster at apply time.
- **Why project `default` for root?** Root creates AppProjects, so it can't live inside one of them.

And in [`terraform/local/platform/main.tf`](../terraform/local/platform/main.tf) the kind settings:

```hcl
  install_argocd            = true
  argocd_chart_version      = "10.20.4" # Argo CD v3.6.4
  argocd_apps_chart_version = "2.0.10"
  argocd_hostname           = "argocd.localhost" # http://argocd.localhost:8090
  gitops_repo_url           = var.gitops_repo_url  # https://github.com/valinfernanda/devops-project.git
  gitops_revision           = var.gitops_revision  # "main"
```

> ⚠️ The repository is **public**, so Argo CD clones it without credentials. A private repo needs a
> read-only **deploy key** or token stored as an Argo CD repository secret.

### ⌨️ Commands

```bash
cd /mnt/c/Users/Valin/Downloads/devops-project        # the checkout where terraform.tfstate lives
terraform -chdir=terraform/local/platform init
terraform -chdir=terraform/local/platform plan -out=tfplan -var gitops_revision=feat/phase6-argocd
terraform -chdir=terraform/local/platform apply tfplan
```

`-var gitops_revision=feat/phase6-argocd`: only while testing the branch, before it is merged (Step 6.4).
Normally you leave it out (default `main`).

### 📤 Output (real, shortened)

```
  # module.platform.helm_release.argocd[0] will be created
  # module.platform.helm_release.argocd_root_app[0] will be created
  # module.platform.kubernetes_namespace_v1.argocd[0] will be created
Plan: 3 to add, 0 to change, 0 to destroy.
...
Apply complete! Resources: 3 added, 0 changed, 0 destroyed.
releases = {
  "argocd" = "10.20.4"
  "argocd-root-app" = "2.0.10"
  "eg" = "v1.10.0"
  "metrics-server" = "3.14.0"
  "platform-gateway" = "0.1.0"
}
real	5m20.206s
```

```
$ kubectl -n argocd get pods
NAME                                                READY   STATUS    RESTARTS   AGE
argocd-application-controller-0                     1/1     Running   0          2m57s
argocd-applicationset-controller-847dfbb46b-xm9q5   1/1     Running   0          2m58s
argocd-redis-78585bd56d-l57c7                       1/1     Running   0          2m58s
argocd-repo-server-7dd4d8d977-5xl9l                 1/1     Running   0          2m58s
argocd-server-5c995dc969-6jnqk                      1/1     Running   0          2m58s
```

| Pod | Job |
|---|---|
| `application-controller` | the brain: compares Git vs cluster, runs syncs, computes health |
| `repo-server` | clones Git, runs `helm template`, caches the result |
| `server` | the UI + API (what your browser and the `argocd` CLI talk to) |
| `redis` | cache shared by the others |
| `applicationset-controller` | generates many Applications from a template (not used by us yet; on by default) |

### ✅ Verify

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://argocd.localhost:8090/       # 200
curl -s http://argocd.localhost:8090/api/version                              # {"Version":"v3.6.4",...}
kubectl -n argocd get httproute                                               # argocd-server  ["argocd.localhost"]
```

👤 **Log in to the UI:** open <http://argocd.localhost:8090>, user **`admin`**, password:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```

The password is random, made by Argo CD at install. On a real cluster you'd log in once, set your own
password or SSO, then delete that secret.

### 🧯 If you get stuck
| Symptom | Cause / fix |
|---|---|
| Browser: "too many redirects" | `server.insecure` not applied → `terraform apply` again, then `kubectl -n argocd rollout restart deploy argocd-server` |
| `argocd.localhost` → 404 from Envoy | the namespace `argocd` lacks the label `gateway-access=true` (the Gateway only accepts routes from labelled namespaces) |
| Plan wants to **destroy** Argo CD | you ran Terraform from a checkout/branch **without** `argocd.tf` (see Real problem #6 in Step 6.4) |

---

## Step 6.3: The `gitops/` folder, file by file

### 🎯 Objective
Know exactly which file decides what runs where.

### 📄 [`gitops/apps/project-taskapi.yaml`](../gitops/apps/project-taskapi.yaml): the fence

```yaml
spec:
  sourceRepos: [https://github.com/valinfernanda/devops-project.git]   # only this repo
  destinations:                                                         # only these 2 namespaces
    - { server: https://kubernetes.default.svc, namespace: taskapi-dev }
    - { server: https://kubernetes.default.svc, namespace: taskapi-prod }
  clusterResourceWhitelist: []        # cluster-wide kinds allowed: NONE (no Namespace, ClusterRole, CRD…)
  namespaceResourceBlacklist: [ResourceQuota, LimitRange]               # set by the platform, not the app
```

Why: Argo CD itself runs with broad rights. Without a project, a bad (or malicious) change to the chart could
create a `ClusterRoleBinding` that makes someone cluster admin, or deploy into `kube-system`. With the project,
Argo CD refuses. The **namespaces** stay the platform's (Terraform creates them with Pod Security labels;
the Application has no `CreateNamespace=true`).

`argocd.argoproj.io/sync-wave: "-1"` on the project: root creates it **before** the Applications that use
it; otherwise the first sync could fail with "project taskapi not found".

### 📄 [`gitops/apps/taskapi-dev.yaml`](../gitops/apps/taskapi-dev.yaml) (prod is the same with `prod`)

```yaml
spec:
  project: taskapi
  source:
    repoURL: https://github.com/valinfernanda/devops-project.git
    targetRevision: main                     # follow the protected branch
    path: helm/taskapi                       # the chart
    helm:
      releaseName: taskapi                   # same name as the old "helm install taskapi" → same object names
      valueFiles: [values-dev.yaml]          # relative to path:
  destination: { server: https://kubernetes.default.svc, namespace: taskapi-dev }
  syncPolicy:
    automated: { prune: true, selfHeal: true }
    syncOptions:
      - RespectIgnoreDifferences=true        # see ignoreDifferences
      - FailOnSharedResource=true            # never steal an object another Application manages
      - PruneLast=true                       # delete removed objects only at the very end
    retry: { limit: 5, backoff: { duration: 10s, factor: 2, maxDuration: 3m } }
  ignoreDifferences:
    - { group: "", kind: Secret, name: taskapi-db, jsonPointers: [/data] }   # Real problem #1
  info: [{ name: url, value: "http://taskapi-dev.localhost:8090" }]          # clickable link in the UI
```

- **`releaseName: taskapi`**: Argo CD defaults the release name to the Application name (`taskapi-dev`),
  which would rename every object (`taskapi-dev-postgres`…) → a *new* database next to the old one. Keeping
  `taskapi` makes Argo CD **adopt** the existing objects (Step 6.4/6.5).
- **No `resources-finalizer`**: with that finalizer, deleting the Application deletes the whole app, database
  included. Without it (Argo CD's default), deleting the Application leaves everything running. Removing a
  workload should be a separate, deliberate act. (It also keeps `terraform destroy` from hanging: a finalizer
  needs a running Argo CD to complete.)
- **`retry`**: a failed sync is retried 5× (10 s, 20 s, 40 s… max 3 min apart). Real problem #3 shows the
  downside.

### 📄 The version lines (the most important two lines of the phase)

[`helm/taskapi/values-dev.yaml`](../helm/taskapi/values-dev.yaml):
```yaml
image:
  # The version running in dev. Since Phase 6 Git decides what runs: change this line
  # (CI does it after every push to main, Step 6.7) and Argo CD deploys it.
  tag: sha-98895cb
```
[`helm/taskapi/values-prod.yaml`](../helm/taskapi/values-prod.yaml):
```yaml
image:
  # The version running in prod. Changed ONLY by a reviewed pull request ("promotion", Step 6.8)
  tag: sha-2273a31
```

Before Phase 6 the tag came from `appVersion` in `Chart.yaml` or a `--set image.tag=…` typed by hand
(Phase 3, Step 3.9: `helm history` even showed the wrong APP VERSION because of that). Now each
environment's version is **one line in Git**, reviewable and revertable.

---

## Step 6.4: Test from a branch, then take over dev (3 real problems)

### 🎯 Objective
Let Argo CD take over `taskapi-dev` (currently a Helm release) **before** merging anything, find what breaks,
fix it.

### ❓ Why test from a branch?
Argo CD reads from GitHub, not from your laptop, and `main` is protected. So: push the work branch, point
Argo CD at it (`-var gitops_revision=feat/phase6-argocd` for root, `targetRevision: feat/phase6-argocd` in the
Application files), test, and switch both back to `main` before merging (Step 6.9). We started with **dev only**,
the chart unchanged, and no special settings, to see the honest result.

Before: a task written into dev, to prove later that the data survives.

```
$ curl -s -X POST http://taskapi-dev.localhost:8090/tasks -H 'content-type: application/json' -d '{"title":"written by helm-era dev, before Argo CD"}'
{"id":2,"title":"written by helm-era dev, before Argo CD","done":false,...}
```

### 📤 Round 1: root creates dev, dev never finishes

```
$ kubectl -n argocd get applications
NAME          SYNC STATUS   HEALTH STATUS
root          Synced        Healthy
taskapi-dev   Synced        Progressing          ← for minutes
$ kubectl -n taskapi-dev get pods
taskapi-5c6c4cf759-xmjfc   0/1     Running     0               2m34s    ← new pod, never Ready
taskapi-c554787cf-p2989    1/1     Running     1 (2d18h ago)   4d19h    ← old pod, still serving
```

Two separate things were going on:

**(a) Why a new pod at all?** We compared the two ReplicaSets' pod templates:
```
/spec/topologySpreadConstraints/0/matchLabelKeys/0 | pod-template-hash => None
/metadata/annotations/checksum/config | 2934c1eb… => 0d8d5ab5…
```
dev was running chart **0.1.0** (installed by hand on 29 Nov); Git had **0.1.1** (Phase 5's `matchLabelKeys`
fix). Nobody had redeployed dev since. **That's drift, found the moment GitOps was switched on**, and
Argo CD did what it's for: made dev equal to Git.

**(b) Why is the new pod never Ready?** Its log: `GET /ready … 503`. `/ready` checks the database.

### ⚠️ Real problem #1: Argo CD replaced the database password

```
$ kubectl -n taskapi-dev get secret taskapi-db -o jsonpath='{.metadata.managedFields[*].manager}'
helm argocd-controller
```
Argo CD had **written** the Secret. Our chart makes the password like this (Phase 3, Step 3.9):

```
{{- $existing := lookup "v1" "Secret" .Release.Namespace $name }}
password: {{ if $existing }}<reuse it>{{ else }}{{ randAlphaNum 40 | b64enc }}{{ end }}
```

`lookup` asks the **cluster**. `helm install/upgrade` has cluster access; Argo CD's `helm template` does not
(by design: rendering must depend on Git only). So `lookup` returned nothing, the chart produced a **new
random password**, and Argo CD applied it. PostgreSQL still had the **old** password in its data (a database
sets its password once, at first start), so every **new** pod failed to log in.

**Why there was no outage:** the old pod had read the old password when it started (env vars are fixed at
start). Plus `maxUnavailable: 0` + the readiness probe (Phase 3): a new pod that isn't Ready never replaces an
old one. dev kept serving throughout.

**Recovery, step by step (real):**
1. The only copy of the old password left was **inside the old pod's environment**. Saved it without
   printing it:
   ```bash
   umask 077
   kubectl -n taskapi-dev exec taskapi-c554787cf-p2989 -- printenv DB_PASSWORD > /tmp/dev-old-db-pw
   ```
   ```
   41                                         ← 40 characters + newline
   secret != old password (overwritten)       ← confirmed
   ```
2. **Fixed the cause first** (otherwise Argo CD would overwrite the restored value again), committed and
   pushed. In the Application:
   ```yaml
   syncOptions: [RespectIgnoreDifferences=true, …]
   ignoreDifferences:
     - { group: "", kind: Secret, name: taskapi-db, jsonPointers: [/data] }
   ```
   `ignoreDifferences` = "don't call it OutOfSync if only `/data` differs". `RespectIgnoreDifferences=true` =
   "and when you sync, don't overwrite those fields either". Result: Argo CD creates the Secret once (with a
   random password) and never touches its value again.
3. Asked Argo CD to re-read Git now (a **refresh**) instead of waiting for the next poll:
   ```bash
   kubectl -n argocd annotate application root argocd.argoproj.io/refresh=normal --overwrite
   ```
4. Put the old password back into the Secret (from the file, never on screen), deleted the stuck pod:
   ```
   secret/taskapi-db patched
   pod "taskapi-5c6c4cf759-xmjfc" deleted
   deployment "taskapi" successfully rolled out
   NAME          SYNC STATUS   HEALTH STATUS
   taskapi-dev   Synced        Healthy
   secret == old password (kept after 40 s)
   [{"id":1,"title":"dev works",...},{"id":2,"title":"written by helm-era dev, before Argo CD",...}]
   ```

> 💡 **Lesson:** never generate a secret inside a chart that GitOps renders. Real setups get it from a vault
> (External Secrets + Azure Key Vault in Phase 8) and set `database.existingSecret`. `ignoreDifferences` is the
> honest stop-gap until then. And: had this been **prod**, the same recovery would have worked only because
> an old pod was still alive. If all pods had restarted, the password would have been gone.

### ⚠️ Real problem #2: a fresh install deadlocks

Our migration Job has the Helm hooks `post-install,pre-upgrade`. Argo CD translates Helm hooks to its own:
`pre-upgrade` → **PreSync** (before anything else is applied). On dev that went fine because the database
already existed. But on a **brand-new** environment? We tested for real. Our first try was deleting all of
dev, and the safety check of this assistant blocked it because it would have destroyed dev's data. That was the
right call. So we used a **throwaway namespace** `taskapi-scratch` with a temporary Application instead (not in
Git, deleted afterwards):

```
--- 14:41:35 OutOfSync Missing | Running: waiting for completion of hook batch/Job/taskapi-migrate
...  (3½ minutes, unchanged)
--- 14:45:01 OutOfSync Missing | Running: waiting for completion of hook batch/Job/taskapi-migrate
NAME                        READY   STATUS     RESTARTS   AGE
pod/taskapi-migrate-8swgd   0/1     Init:0/1   0          3m39s
$ kubectl -n taskapi-scratch logs job/taskapi-migrate -c wait-for-db
waiting for db
taskapi-postgres.taskapi-scratch.svc.cluster.local.:5432 - no response
```

A **deadlock**: PreSync runs *before* the Secret and the database are created, and the migration waits for a
database that will only be created *after* the migration finishes. With Helm it worked because `post-install`
runs after everything on the first install.

**Fix: chart 0.2.0, with sync waves + Argo CD's own hook annotations.** When an object has an
`argocd.argoproj.io/hook` annotation, Argo CD ignores its `helm.sh/hook` ones, and Helm ignores every
`argocd.*` annotation. So **one chart works with both tools**:

| Object | Annotation(s) added | Effect under Argo CD |
|---|---|---|
| Secret `taskapi-db` | `sync-wave: "-2"`, `sync-options: Delete=false` | first wave; never deleted (Argo CD's version of `resource-policy: keep`) |
| PostgreSQL Service + StatefulSet | `sync-wave: "-2"` | first wave; Argo CD waits until the DB pod is **Ready** |
| migration Job | `hook: Sync`, `sync-wave: "-1"`, `hook-delete-policy: BeforeHookCreation` | runs after the DB, before the app, on **every** sync |
| everything else (ConfigMap, API Deployment, Service, HTTPRoute…) | none (= wave 0) | after the migration succeeded |
| test Pod `taskapi-test-health` | `hook: PostSync` | Argo CD skips Helm `test` hooks; as PostSync it becomes an **automatic smoke test** after every sync. If `/ready` fails, the sync is marked Failed |

Rendered and checked locally (`helm template … | grep`):
```
kind: Secret            argocd.argoproj.io/sync-wave: "-2"
kind: Service           argocd.argoproj.io/sync-wave: "-2"      ← postgres
kind: StatefulSet       argocd.argoproj.io/sync-wave: "-2"
kind: Pod               helm.sh/hook: test             argocd.argoproj.io/hook: PostSync
kind: Job               helm.sh/hook: post-install,pre-upgrade   argocd.argoproj.io/hook: Sync   sync-wave: "-1"
```

### ⚠️ Real problem #3: a new commit does **not** stop a running sync

We pushed chart 0.2.0 and waited… and the scratch install kept showing the **old** PreSync Job, retrying, for
another 4 minutes:

```
--- 14:46:13 OutOfSync Missing rev=f30be5a… | Running: waiting for completion of hook batch/Job/taskapi-migrate
--- 14:46:34 … | Running: one or more synchronization tasks completed unsuccessfully. Retrying attempt #1
...
PreSync	Job/taskapi-migrate	Running
```

A sync **operation** is pinned to the commit it started with. Argo CD had already seen the new commit
(`rev=f30be5a`), but it won't start a new operation while one is running, and the running one keeps retrying.
**You must terminate it**: in the UI, the app → **Sync status → Terminate**; with kubectl:

```bash
kubectl -n argocd patch application scratch-fresh-install --type merge -p '{"status":{"operationState":{"phase":"Terminating"}}}'
```

Then auto-sync started over on the new commit, and the waves worked exactly as designed:

```
--- 14:51:07 OutOfSync Progressing | Running: waiting for healthy state of apps/StatefulSet/taskapi-postgres   ← wave -2
--- 14:51:32 OutOfSync Healthy     | Running: waiting for completion of hook batch/Job/taskapi-migrate         ← wave -1
--- 14:51:54 Synced Progressing    | Running: waiting for healthy state of apps/Deployment/taskapi             ← wave 0
--- 14:52:05 Synced Healthy        | Running: waiting for completion of hook /Pod/taskapi-test-health          ← PostSync
--- 14:52:16 Synced Healthy        | Succeeded: successfully synced (no more tasks)
Sync	Secret/taskapi-db	Succeeded
Sync	StatefulSet/taskapi-postgres	Succeeded
Sync	Job/taskapi-migrate	Succeeded
Sync	Deployment/taskapi	Succeeded
PostSync	Pod/taskapi-test-health	Succeeded
$ curl -s http://taskapi-scratch.localhost:8090/ready
{"status":"ready"}
```

From nothing to a working app, database included, in **~70 seconds**, in the right order. Then:
```bash
kubectl -n argocd delete application scratch-fresh-install
kubectl delete namespace taskapi-scratch
```

> 💡 You'll meet problem #3 again in Experiment D: it's the most important thing to know about rolling back.

---

## Step 6.5: Take over prod without downtime

### 🎯 Objective
`taskapi-prod` (3 pods, HPA, PDB, real data) managed by Argo CD, with **zero failed requests** during the
takeover.

### ❓ Why not "`helm uninstall`, then let Argo CD install"?
Because uninstall **deletes the running app** (minutes of downtime) and a fresh install would hit problems #1
and #2 in prod. Instead Argo CD **adopts**: it applies the rendered objects over the existing ones (same names
thanks to `releaseName: taskapi`), and marks each with its tracking annotation `argocd.argoproj.io/tracking-id`.

### ⌨️ What we did
1. A task written into prod (to check the data afterwards).
2. Added `gitops/apps/taskapi-prod.yaml` and `image.tag: sha-2273a31` (exactly what prod was running) to
   `values-prod.yaml`; pushed.
3. While Argo CD took over: one request to prod's `/ready` every 0.5 s in the background.

### 📤 Output (real)

```
--- 14:58:48 OutOfSync Healthy | Running: waiting for completion of hook batch/Job/taskapi-migrate
--- 14:59:09 Synced Progressing | Running: waiting for healthy state of apps/Deployment/taskapi
--- 14:59:34 Synced Healthy | Running: waiting for completion of hook /Pod/taskapi-test-health
--- 14:59:44 Synced Degraded | Succeeded: successfully synced (no more tasks)
--- 14:59:55 Synced Healthy | Succeeded: successfully synced (no more tasks)
prod probe: 407 x 200, 0 errors
NAME           SYNC STATUS   HEALTH STATUS
root           Synced        Healthy
taskapi-dev    Synced        Healthy
taskapi-prod   Synced        Healthy
[{"id":1,"title":"prod task written before Argo CD took over",...},{"id":2,...}]
```

- **0 errors** in 407 requests: the rolling update (chart 0.1.0 → 0.2.0) replaced the 3 pods one by one.
- Data kept, and the password untouched (`ignoreDifferences` was in place from the start this time).
- **`Degraded` for ~10 s?** The HPA's events explain it:
  `failed to get cpu utilization: did not receive metrics for targeted pods (pods might be unready)`.
  Brand-new pods have no CPU numbers for the first ~15 s; Argo CD reports an HPA that can't compute as
  Degraded. Harmless, but now you know what you're looking at.

### ⚠️ The leftover: Helm still believes it owns the app

```
$ helm list -n taskapi-prod
NAME   	NAMESPACE   	REVISION	STATUS  	CHART        	APP VERSION
taskapi	taskapi-prod	1       	deployed	taskapi-0.1.0	sha-2273a31     ← a lie now
```

Helm keeps its release history in Secrets of type `helm.sh/release.v1`. **Dangerous**: someone running
`helm uninstall taskapi` would delete the app that Argo CD now manages. We deleted **only those records**.
The app's own objects are untouched:

```
$ for ns in taskapi-dev taskapi-prod; do kubectl -n $ns delete secret -l owner=helm,name=taskapi; done
secret "sh.helm.release.v1.taskapi.v1" deleted from taskapi-dev namespace
secret "sh.helm.release.v1.taskapi.v2" deleted from taskapi-dev namespace
secret "sh.helm.release.v1.taskapi.v1" deleted from taskapi-prod namespace
$ helm list -A            ← only the platform releases (Terraform's) remain
argocd, argocd-root-app, eg, metrics-server, platform-gateway
prod /ready 200
dev  /ready 200
```

---

## Step 6.6: 🧪 Experiments

### 🧪 Experiment B: self-heal (a hand change is undone)

```bash
kubectl -n taskapi-dev scale deployment taskapi --replicas=4
kubectl -n taskapi-dev patch configmap taskapi-config --type merge -p '{"data":{"APP_LOG_LEVEL":"warning"}}'
```
```
+7s replicas=4 logLevel=warning app=OutOfSync
...
+33s replicas=1 logLevel=debug app=Synced
{"automated":true}
```
Argo CD noticed in seconds (it **watches** the cluster; only *Git* is polled) and put both back after ~30 s
(self-heal waits a little between attempts on purpose). Side effect: a self-heal is a full sync, so the
migration Job and the smoke test ran again. That's harmless, because migrations are idempotent.

> **Phase 3, Experiment D** asked "who wins, the file or the hand change?". Then: the hand change, until
> someone re-applied. Now: the file, automatically, within a minute.

### 🧪 Experiment C: deploy a new version with a commit

```diff
-  tag: sha-2273a31
+  tag: sha-98895cb          ← values-dev.yaml, committed + pushed at 15:04:10
```
```
+1s   sha-2273a31 | Synced Healthy d66d819      ← before
+77s  sha-2273a31 | OutOfSync Healthy 63f9c80   ← next poll saw the commit
+126s sha-98895cb | Synced Progressing          ← migration done, new pod starting
+155s sha-98895cb | Synced Healthy
dev probe: 347 x 200, 0 errors
```
And the history Argo CD keeps (UI: **History and rollback**) is a list of **Git commits**:
```
0  88f0a2bb…  2026-12-04T13:40:12Z
1  f30be5a4…  2026-12-04T13:47:19Z
2  d66d8194…  2026-12-04T14:03:59Z
3  63f9c801…  2026-12-04T14:06:53Z
```

### 🧪 Experiment D: a bad release, then rollback with `git revert`

Pushed `tag: sha-doesnotexist` (the "typo" of Phase 3, Experiment D, this time through Git):

```
+46s deploy=sha-98895cb | OutOfSync Healthy | Running: waiting for healthy state of /Secret/taskapi-db and 2 more resources
+51s deploy=sha-98895cb | OutOfSync Healthy | Running: waiting for completion of hook batch/Job/taskapi-migrate
dev probe: 410 x 200, 0 errors
taskapi-migrate-w4lnl      0/1     ImagePullBackOff   0               4m10s
```

Better than in Phase 3: the **migration Job runs first (wave -1) with the new image**. It can't pull it, so the
sync never reaches the Deployment (`deploy=` stays `sha-98895cb`). **The broken version never touched a
single API pod.** A free "canary" from the sync waves.

Rollback, the GitOps way:
```bash
git revert --no-commit HEAD && git commit -m 'Revert "deploy(dev): taskapi sha-doesnotexist"' && git push
```
(on `main` you'd click **Revert** on the merged PR and merge the revert PR.)

```
+11s  OutOfSync Healthy target=a443b46… | op=b6eca6f… Running: waiting for completion of hook batch/Job/taskapi-migrate
+36s  … op=b6eca6f… Running: one or more synchronization tasks completed unsuccessfully. Retrying
+54s  … op=b6eca6f… Running: Retrying operation. Attempt #1
```
**Real problem #3 again:** Argo CD knows the target is the revert (`target=a443b46`), but the running operation
is pinned to the bad commit (`op=b6eca6f`) and retries (5 attempts × up to 5 min of Job deadline ≈ half an
hour). **Revert, then terminate:**

```bash
kubectl -n argocd patch application taskapi-dev --type merge -p '{"status":{"operationState":{"phase":"Terminating"}}}'
```
```
+5s  Synced Healthy | op=a443b46… Running
+35s Synced Healthy | op=a443b46… Succeeded: successfully synced (no more tasks)
{"status":"ready"}
```

### 🧪 Experiment E: prune (removed from Git → removed from the cluster)

Added `podDisruptionBudget.enabled: true` to `values-dev.yaml` → push → refresh:
```
NAME      MIN AVAILABLE   MAX UNAVAILABLE   ALLOWED DISRUPTIONS   AGE
taskapi   1               N/A               0                     3s
```
Removed those 2 lines again → push → refresh:
```
No resources found in taskapi-dev namespace.
PodDisruptionBudget/taskapi: Pruned pruned
```
Without `prune: true`, the PDB would have stayed in the cluster forever, invisible in Git: drift again.

---

## Step 6.7: CI deploys to dev (and checks the chart before every merge)

### 🎯 Objective
1. A new **CI job `helm`**: since a merge *is* a deploy now, the chart and `gitops/` files get checked like code.
2. A new **CI job `deploy-dev`**: after every push to `main`, write the new image tag into `values-dev.yaml`.

### 📄 Job `helm` ([`.github/workflows/ci.yml`](../.github/workflows/ci.yml))

| Step | Tool | Catches |
|---|---|---|
| `helm lint --strict` × dev, prod, k3s | `alpine/helm:4.3.2` | template errors, missing values |
| `helm template … \| kubeconform -strict` × 3 | `ghcr.io/yannh/kubeconform:v0.8.0` | invalid objects, unknown fields (a `replica:` typo) |
| `kubeconform gitops/` | same | broken Application/AppProject files |

`-schema-location default` = Kubernetes' own types; the second location (`datreeio/CRDs-catalog`) has schemas
for CRD types (HTTPRoute, BackendTrafficPolicy, Application…). Real output:
```
values-dev:  Summary: 10 resources found parsing stdin - Valid: 10, Invalid: 0, Errors: 0, Skipped: 0
values-prod: Summary: 12 resources found parsing stdin - Valid: 12, Invalid: 0, Errors: 0, Skipped: 0
values-k3s:  Summary: 10 resources found parsing stdin - Valid: 10, Invalid: 0, Errors: 0, Skipped: 0
gitops/:     Summary: 3 resources found in 3 files - Valid: 3, Invalid: 0, Errors: 0, Skipped: 0
```
And a typo on purpose (`replicas:` → `replica:`) fails, exit code 1:
```
Deployment taskapi is invalid: … at '/spec': additional properties 'replica' not allowed
HTTPRoute taskapi failed validation: could not find schema for HTTPRoute     ← (this run had no CRD catalog: why it's needed)
Summary: 10 resources found parsing stdin - Valid: 6, Invalid: 2, Errors: 2, Skipped: 0
```
Locally: `bash scripts/ci-local.sh helm` (~20 s).

### 📄 Job `deploy-dev`

```
build (image pushed to GHCR) ──> deploy-dev:
   checkout main with the DEPLOY KEY
   yq: image.tag = sha-<first 7 chars of the commit>  in values-dev.yaml
   git commit -m "deploy(dev): taskapi sha-abc1234 [skip ci]"
   git push origin main        (retry ×3 if main moved meanwhile)
──> Argo CD sees the commit within ~1 min → dev runs it
```

Every design choice:

| Choice | Why |
|---|---|
| CI writes to **Git**, not to the cluster | CI holds **no cluster credentials** at all. A stolen CI secret can't touch the cluster. |
| **Deploy key** (SSH key for this one repo) instead of `GITHUB_TOKEN` | `main` is protected; only actors on the ruleset's **bypass list** may push to it directly, and `GITHUB_TOKEN` can't be added there. A deploy key can, and it only works for this repository. |
| `[skip ci]` in the message | the bump commit only changes a tag; without it: push → build → bump → push → build… forever |
| `environment: dev` | the key is stored in the **environment** "dev", which only the `main` branch may use: a workflow on a PR branch can't read it. GitHub also lists each deployment on the repo page. |
| `concurrency: deploy-dev` | two merges close together → bumps run one after the other, never racing |
| skip with a notice if `DEPLOY_KEY` is empty | merging this PR before the setup below doesn't turn CI red |
| yq (not sed) | edits exactly one YAML key and keeps the comments |
| **dev only** | prod changes only through a reviewed PR (Step 6.8) |

Why not **Argo CD Image Updater** (a controller that watches GHCR and bumps tags itself)? It's one more
component with its own credentials, and it either writes to Git (same deploy-key question) or keeps the tag
*outside* Git (breaking rule 2). CI already knows exactly which image it just built and scanned.

> ⚠️ **Known trade-off:** our ruleset says "branches must be up to date before merging". Every bump commit
> moves `main`, so an open PR may need **Update branch** once more. Bigger teams avoid this by keeping the
> deploy files in a **separate config repository**. For one person, one repo is simpler.

### 👤 GitHub setup (once, about 10 minutes). Until you do this, `deploy-dev` just prints a notice.

**1. Make the key pair** (in WSL; no passphrase, because a robot uses it):
```bash
ssh-keygen -t ed25519 -N '' -C 'taskapi-deploy-bot' -f ~/.ssh/taskapi_deploy_key
cat ~/.ssh/taskapi_deploy_key.pub      # the PUBLIC half → step 2
cat ~/.ssh/taskapi_deploy_key          # the PRIVATE half → step 3 (never commit or paste it anywhere else)
```

**2. Repository → Settings → Deploy keys → Add deploy key**
- Title: `ci-deploy-dev` · Key: the `.pub` line · ✅ **Allow write access** → **Add key**.

**3. Settings → Environments → New environment** → name `dev` → **Configure environment**
- **Deployment branches and tags** → *Selected branches and tags* → **Add deployment branch or tag rule** →
  `main` → Add.
- **Environment secrets → Add environment secret** → Name `DEPLOY_KEY`, Value: the **whole** private key
  (from `-----BEGIN OPENSSH PRIVATE KEY-----` to `-----END OPENSSH PRIVATE KEY-----`) → Add secret.
- Then delete the private key file from your laptop: `rm ~/.ssh/taskapi_deploy_key` (GitHub has it now; if
  ever lost, make a new pair).

**4. Settings → Rules → Rulesets → `protect-main`**
- **Bypass list → Add bypass → Deploy keys** → mode *Always allow* → **Save changes**.
- Same page, **Require status checks to pass → Add checks**: add
  **`Helm chart + GitOps manifests (lint, kubeconform)`** (search "Helm"). → **Save changes**.

**Verify** (after the PR is merged, Step 6.9): Actions → the CI run on `main` → job **Deploy to dev** is green
and its summary says `Deployed to dev: sha-…`; `git log origin/main -1` shows
`deploy(dev): taskapi sha-… [skip ci]` by `taskapi-deploy-bot`.

---

## Step 6.8: Promote to prod (a reviewed PR)

### 🎯 Objective
Prod gets **the exact image that already works in dev**, through a PR someone approves.

### 📄 [`scripts/promote.sh`](../scripts/promote.sh)

1. reads dev's tag from `origin/main` (what CI deployed and you tested)
2. checks the image **exists in GHCR** (HTTP 200 for the tag's manifest; a typo stops here, not in the cluster)
3. new branch `promote/prod-<tag>` from `origin/main`, sets `image.tag` in `values-prod.yaml` with yq, commits
4. prints the next steps: push, open the PR. **Merge = deploy to prod.** Rollback = **Revert** the PR.

### 📤 Output (real, run in a throwaway clone where "main" = the Phase 6 branch)

```
dev runs:  sha-98895cb
prod runs: sha-2273a31
image ghcr.io/valinfernanda/taskapi:sha-98895cb exists ✓
-  tag: sha-2273a31
+  tag: sha-98895cb
Branch promote/prod-sha-98895cb is ready. Next:
  git push -u origin promote/prod-sha-98895cb
  then open a PR on GitHub. Merging it deploys sha-98895cb to prod.
```

### ⚠️ Real problem #5: yq rewrote lines we didn't touch

The first test's diff had **two extra changed lines**:
```diff
-  requests: { cpu: 200m, memory: 192Mi }
-  limits: { memory: 384Mi }
+  requests: {cpu: 200m, memory: 192Mi}
+  limits: {memory: 384Mi}
```
yq re-prints "flow style" maps (`{ … }`) its own way. A prod PR must show **only** the version change;
noise lines hide what really changes and get waved through in review. Fix: those two maps in
`values-prod.yaml` are now written in block style (one key per line), which yq leaves byte-for-byte alone.
Second test: a one-line diff (above).

---

## Step 6.9: 👤 Merge, then check

### What was switched before the PR (so `main` is the source of truth again)

1. `targetRevision: feat/phase6-argocd` → **`main`** in both Application files.
2. The root Application back to `main` (Terraform's default), **before** the PR was merged:
   ```
   Apply complete! Resources: 0 added, 1 changed, 0 destroyed.
   root           Unknown       Healthy
   taskapi-dev    Synced        Healthy
   taskapi-prod   Synced        Healthy
   main: ComparisonError … gitops/apps: app path does not exist
   ```
   Expected and harmless: `main` has no `gitops/apps` until the merge, so root shows an error and does
   **nothing** (no folder ≠ "delete everything"). dev and prod keep running. The moment the PR is merged, root
   finds the folder and the Applications switch to `main` by themselves.

### ⚠️ Real problem #6: two sessions, one folder

Halfway through, a `git commit` here landed on a **different branch** (`ci/rebuild-runtime-stage`). Another
Claude session had been working in the **same folder** at the same time and had switched branches. Nothing was
lost (all Phase 6 work was already committed and pushed), and the work continued in a separate **git
worktree** (`.claude/worktrees/phase6`, a second folder with its own checked-out branch, sharing the same
repository). Lessons:
- One folder = one checked-out branch. Two people (or tools) working in parallel need two worktrees or
  two clones.
- **Terraform state lives in the folder you run it from** (`terraform/local/*/terraform.tfstate`, git-ignored).
  Running `terraform apply` from a checkout of a branch **without** `argocd.tf` would plan to **destroy Argo
  CD**. Always read the plan: `Plan: 0 to add, 0 to change, 3 to destroy` means stop.

### ⚠️ A merge conflict in `scripts/ci-local.sh` (before the PR could merge)

While Phase 6 was being built, PR #25 landed in `main` and changed the **same line** of `scripts/ci-local.sh`:

```
<<<<<<< feat/phase6-argocd
step "7/11 Build runtime image"                        ← Phase 6: renumbered (a step 11 was added)
docker build -q -t taskapi:ci app >/dev/null && echo "built taskapi:ci"
=======
step "7/10 Build runtime image"
# --no-cache-filter runtime: re-run the runtime stage's `apt-get upgrade` every time (same as CI),
# so a cached layer can't hide new Debian security fixes from the Trivy scan below.
docker build -q --no-cache-filter runtime -t taskapi:ci app >/dev/null && echo "built taskapi:ci"
>>>>>>> main                                            ← PR #25: always rebuild the runtime stage
```

Neither side is "the right one": each changed something different on the same lines. The resolution **keeps
both**: the number `7/11` from our branch, the comment and `--no-cache-filter runtime` from `main`:

```bash
git fetch && git merge origin/main        # in the branch's folder; Git stops at the conflict
# edit scripts/ci-local.sh: one block, "7/11" + the --no-cache-filter line, all markers removed
bash -n scripts/ci-local.sh               # bash syntax check: a leftover <<<<<<< would fail here
git add scripts/ci-local.sh && git commit --no-edit && git push
```

`.github/workflows/ci.yml` was changed by both sides too, but in **different places**, so Git merged it on its
own (checked afterwards with actionlint: no findings). GitHub's web editor would have worked as well (the PR's
**Resolve conflicts** button); doing it locally lets you run the checks before pushing. More on conflicts:
[git-github-basics.md](git-github-basics.md), §9.

### 👤 Your steps

1. **Merge the PR** (all checks green).
2. Within ~1–2 min:
   ```bash
   kubectl -n argocd get applications
   # root, taskapi-dev, taskapi-prod: Synced Healthy
   kubectl -n argocd get application taskapi-dev -o jsonpath='{.spec.source.targetRevision}{"\n"}'   # main
   ```
3. Do the **GitHub setup** of Step 6.7. Then the *next* merge to `main` deploys to dev by itself.
4. **Your first promotion:** `bash scripts/promote.sh` → push → PR → merge → watch prod roll to the dev version:
   ```bash
   kubectl -n taskapi-prod get pods -w
   curl -s http://taskapi.localhost:8090/tasks
   ```
5. Optional: open the UI, click `taskapi-prod`, and find the tree: Application → Deployment → ReplicaSet → Pods.

---

## 🧯 Troubleshooting (Phase 6)

| Symptom | Look at | Cause / fix |
|---|---|---|
| App stuck `Progressing`, new pod `/ready` 503 | `kubectl get secret taskapi-db -o jsonpath='{.metadata.managedFields[*].manager}'` | Secret overwritten (problem #1): `ignoreDifferences` + `RespectIgnoreDifferences=true` |
| `waiting for completion of hook … taskapi-migrate` + `Init:0/1 waiting for db` | `kubectl logs job/taskapi-migrate -c wait-for-db` | PreSync deadlock (problem #2): chart ≥ 0.2.0 |
| Pushed a fix, but the app still runs the old sync | `.status.operationState.operation.sync.revision` vs `.status.sync.revision` | running operation pinned to the old commit (problem #3): **Terminate** |
| `OutOfSync` for a minute after a push | — | normal: Git is polled every ~60 s. Impatient: `kubectl -n argocd annotate application <app> argocd.argoproj.io/refresh=normal --overwrite` |
| My `kubectl edit` disappears | — | self-heal working as designed. Change Git instead |
| `Degraded` for a few seconds after a rollout (prod) | `kubectl get events --field-selector involvedObject.kind=HorizontalPodAutoscaler` | new pods have no CPU metrics yet |
| `helm list` shows nothing for taskapi | — | expected: Argo CD uses `helm template`, not releases |
| root: `app path does not exist` | `.spec.source.targetRevision` | the branch it follows has no `gitops/apps` (e.g. `main` before the merge) |
| `docker run ghcr.io/yannh/kubeconform…` → `denied` | `DOCKER_CONFIG=/tmp/empty docker pull …` works? | an old GHCR login in Docker Desktop's credential store is sent with the pull; public images need none: `docker logout ghcr.io` |
| CI `deploy-dev`: `DEPLOY_KEY secret missing` notice | Settings → Environments → dev | Step 6.7 setup not done yet |
| CI `deploy-dev`: push rejected `protected branch` | ruleset bypass list | "Deploy keys" not on the bypass list |
| Terraform plan wants to destroy Argo CD | which branch is checked out | folder on a branch without `argocd.tf` (problem #6) |

---

## ✅ Phase 6 summary

**What you have now**
- **Argo CD v3.6.4** installed by Terraform as platform software, UI at <http://argocd.localhost:8090>, pods
  under the *restricted* Pod Security Standard.
- **App of apps**: Terraform creates one `root` Application; root reads `gitops/apps/` and creates an
  **AppProject** (repo + namespaces + no cluster-wide objects) and **two Applications**, dev and prod.
- dev and prod **taken over from Helm without downtime** (407 + 410 requests, 0 errors), data kept, Helm's
  stale records removed.
- **Chart 0.2.0** works with Helm *and* Argo CD: sync waves (DB → migration → app), migration as a `Sync`
  hook, the Helm test as a `PostSync` smoke test, the DB secret never overwritten or deleted.
- **Proven by experiments:** self-heal (~30 s), deploy by commit (~2½ min end to end), a bad release that never
  reached the API pods, rollback by `git revert` (+ terminate), prune.
- **CI**: a `helm` job (lint + kubeconform for 3 environments + `gitops/`) and a `deploy-dev` job (tag bump
  via deploy key, `[skip ci]`, environment `dev`); `ci-local.sh helm`.
- **Promotion to prod by PR** with `scripts/promote.sh` (checks the image exists, one-line diff).

**Concepts you met**
push vs pull deployment · GitOps (desired state in Git, reconcile loop) · drift · Argo CD components
(application-controller, repo-server, server, redis) · Application, AppProject, root/app of apps · sync vs
health status · auto-sync, self-heal, prune · refresh, polling vs webhook · sync operation, terminate, retry
with backoff · sync waves · hooks (PreSync/Sync/PostSync, delete policies) and how Helm hooks are translated ·
`helm template` vs `helm install`, why `lookup` doesn't work · `ignoreDifferences` +
`RespectIgnoreDifferences` · resource tracking (annotation), adopting existing objects · finalizers, cascading
delete · `FailOnSharedResource`, `PruneLast`, `Delete=false` · kubeconform, JSON schemas, CRD catalog · deploy
keys, ruleset bypass, GitHub environments + environment secrets · `[skip ci]` · promotion · yq · git worktree

**Real problems we found and fixed**
1. **Dev was silently running an old chart** (0.1.0 vs Git's 0.1.1): drift, found as soon as GitOps was on
   (Step 6.4).
2. **Argo CD replaced the database password** (Helm's `lookup` returns nothing in `helm template`); new pods
   couldn't log in, old ones kept serving. Recovered the old password from a running pod; fixed with
   `ignoreDifferences` (Step 6.4).
3. **Fresh installs deadlocked**: `pre-upgrade` became PreSync, before the DB existed. Chart 0.2.0: sync waves +
   `Sync` hook (Step 6.4).
4. **A new commit doesn't stop a running sync**: terminate, then it re-syncs (Step 6.4, Experiment D).
5. **yq reformatted unrelated lines** in a prod PR: block-style YAML (Step 6.8).
6. **Two sessions in one folder** switched the branch under our feet → worktree; and the Terraform-state
   warning that comes with it (Step 6.9).
7. Smaller: a stale GHCR login made Docker refuse a **public** image (`denied`); an HPA showing `Degraded` for
   seconds after a rollout (explained, harmless).

**Redo-it-yourself checklist** (without looking at the steps)
1. Explain push vs pull deployment, and the 4 GitOps rules, in your own words.
2. Name what each of Argo CD's 5 pods does.
3. Find the admin password and log in to the UI; find dev's history and match it to `git log`.
4. Scale `taskapi-dev` to 3 by hand; predict what happens and when; check.
5. Change `app.logLevel` in `values-dev.yaml` through a PR; watch the ConfigMap and the pod roll.
6. Explain why `helm list` is empty and why `helm uninstall` would now be dangerous.
7. Explain the order of a sync of our chart (waves -2, -1, 0, PostSync) and what would happen with PreSync.
8. Push a non-existing tag to dev; explain why no API pod broke; roll back with a revert, and terminate.
9. Run `bash scripts/ci-local.sh helm`; break the chart on purpose (`replica:`) and watch it fail.
10. Promote dev's version to prod with `promote.sh` and a PR.
11. Explain why CI has no cluster credentials, and what the deploy key is allowed to do.

**Clean up / start again**

```bash
# Argo CD and the apps live in the kind cluster; deleting the cluster removes everything (data too):
terraform -chdir=terraform/local/platform destroy && terraform -chdir=terraform/local/cluster destroy
# rebuild: cluster → platform (Argo CD + root) → Argo CD deploys dev + prod from main by itself
# (not timed end to end here; the app part alone took ~70 s in the fresh-install test of Step 6.4)
terraform -chdir=terraform/local/cluster apply && terraform -chdir=terraform/local/platform apply
```

> ⚠️ A rebuild creates **new** random DB passwords and empty databases: fine for this lab. With real data you
> would back up first (`pg_dump`), which is where Phase 8's managed database helps.

**Next → Phase 7: Monitoring & logging.** Argo CD tells us whether the cluster *equals Git*. It doesn't tell
us whether the app is *fast*, *erroring*, or *about to run out of memory*. Prometheus, Grafana and Loki will,
and they'll be installed… by Argo CD.
