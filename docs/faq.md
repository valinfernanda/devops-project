# Questions & Answers from the Journey

The questions asked while building this project, and the answers, kept here so nothing lives only in a chat.
Newest at the bottom. Terms: see the [glossary](glossary.md).

---

## Q1. Do I need Azure (or any paid cloud) to learn DevOps?

**No.** Kubernetes, Terraform, Ansible, Helm, CI/CD and monitoring can all be learned **free, on a laptop**.
AKS/EKS/GKE are "just Kubernetes"; once you master Kubernetes locally, moving to a cloud mostly means
learning how that cloud *creates* the cluster and its networking.

| Need | Free local replacement | Paid cloud equivalent |
|---|---|---|
| Kubernetes | **kind** (or minikube, k3d) | AKS / EKS / GKE |
| Infrastructure as Code | Terraform with `kind`, `kubernetes`, `helm`, `docker` providers; **LocalStack** for AWS-like APIs | Terraform → Azure |
| VMs for Ansible | **Multipass** (KVM inside WSL, see Q5) | Azure VMs |
| Container registry | **GHCR** | ACR |
| CI/CD | **GitHub Actions** + **ArgoCD** | Azure DevOps |
| Monitoring | **Prometheus + Grafana + Loki** | Azure Monitor |

Free real-cloud options for later: **Oracle Cloud Always Free** (ARM VMs up to ~4 cores/24 GB, VCN,
load balancer), and an **Azure free trial** (see Q3).

---

## Q2. Is "cloud" only ~10% of DevOps?

**No, that was too small.** The *Kubernetes/CI/IaC skills* you practice locally transfer almost
entirely (~80–90%) to the cloud. But in **DevOps/Cloud Engineer jobs**, cloud-specific work is often
**30–50%** of the role.

| Learnable locally, transfers to cloud | Cloud-specific (needs a real cloud) |
|---|---|
| Linux, shell, Git | **Networking**: VNet/VPC, subnets, NSG/security groups, load balancers, DNS, private endpoints, peering |
| Docker / containers | **IAM / identity**: roles, service principals, managed identities, least privilege |
| Kubernetes, Helm | **Managed services**: Azure SQL/RDS, Blob/S3, Key Vault, queues |
| Terraform (thinking, state, modules) | **Cost management**: budgets, alerts, right-sizing |
| Ansible, CI/CD, monitoring | **Security & governance**: policies, audit logs, subscription structure |

**Strategy:** build the foundation locally (Phases 0–7), then do cloud seriously in Phase 8.
Read **AZ-900 → AZ-104** material on Microsoft Learn (free) in parallel.

---

## Q3. Azure free trial: when should I sign up?

**Not now; right before Phase 8.** Official terms (checked Nov 2026):
- **$200 credit, usable only within the first 30 days** after sign-up; unused credit expires.
- Needs a phone number + credit/debit card (non-prepaid) for verification; card isn't charged except a temporary authorization hold.
- There's a spending limit; when the 30 days end or the credit runs out, it stops unless **you** upgrade to pay-as-you-go.
- **One free account per eligible customer**; 12-month free services only for new customers who never had an Azure account.
- Free-trial vCPU quota is limited: enough for a small AKS (1–2 nodes).

If you sign up today, the 30 days expire while you're still doing local phases. So: finish Phases 0–7,
**prepare the Azure Terraform code in advance**, then sign up and run a focused **30-day sprint**
(VNet, AKS, ACR, Key Vault, budget alert), and `terraform destroy` at the end.
You fill in the sign-up form yourself (card and phone details).

---

## Q4. How does the "local system" fit together?

Your laptop becomes a mini data center:

```
┌──────────────────────── LAPTOP (Windows 11) ─────────────────────────┐
│  VS Code / browser  ←── code, open Grafana / ArgoCD / the app        │
│  ┌───────────────── WSL2 Ubuntu (Linux) ─────────────────────────┐   │
│  │  you work here: git, terraform, kubectl, helm, ansible        │   │
│  └───────────────────────────────┬───────────────────────────────┘   │
│  ┌───────────────── Docker Desktop (disk on D:) ─────────────────┐   │
│  │  kind cluster = 3 containers acting as nodes                  │   │
│  │  [control-plane] [worker 1: app, argo] [worker 2: db, grafana]│   │
│  └───────────────────────────────────────────────────────────────┘   │
│  ┌──── Multipass + KVM, INSIDE WSL Ubuntu (Phase 5 only) ────────┐   │
│  │  VM-1 Ubuntu   VM-2 Ubuntu   VM-3 Ubuntu  ← "real servers"    │   │
│  └───────────────────────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────────────────────┘
        ▲ ArgoCD pulls config + images          │ git push
        │                                       ▼
   GitHub repo → GitHub Actions (CI) → GHCR (images)       (internet, free)
```

**Final flow (after Phase 7):** you push code → CI tests, builds, scans, pushes the image to GHCR and
updates the image tag in Git → ArgoCD sees the change and deploys to kind → Prometheus/Grafana watch it
→ you open `http://localhost`. Daily use: `kind create cluster` / `terraform apply` to start,
`kind delete cluster` / `terraform destroy` to clean up. Everything is code, so a broken cluster is rebuilt in minutes.

---

## Q5. Which free VM tool for Ansible practice?

**Multipass** (by Canonical, free). On Windows 11 Pro it uses **Hyper-V**, which coexists with WSL2 and Docker.

| Tool | Verdict | Why |
|---|---|---|
| **Multipass** | ✅ chosen | one command per Ubuntu VM, supports **cloud-init** (same as cloud VMs), light |
| Hyper-V Manager | backup | built in, but manual GUI + OS install |
| VirtualBox + Vagrant | ❌ | conflicts / slow alongside WSL2 + Docker |
| VMware Workstation Pro | ❌ | free for personal use, but heavy for this |

```bash
multipass launch 22.04 --name node1 --cpus 2 --memory 2G --disk 10G --cloud-init cloud-init.yaml
multipass list           # VMs + IPs
multipass shell node1    # log in
multipass stop --all / delete --all / purge
```

3 VMs × 2 GB = 6 GB RAM (fine with 31 GB). Storage will be redirected to D:. Installed in Phase 5.

> **Update after Phase 5 (what really happened, [docs/05 Step 5.2](05-ansible.md#step-52-real-vms-on-a-windows-laptop)):**
> - **VirtualBox + Vagrant really didn't work**: the VM hung at boot (`rcu_sched detected stalls`), because with
>   WSL2/Docker, Hyper-V owns the CPU's virtualization and VirtualBox has to run on top of it ("NEM" mode).
> - **Multipass is the tool, but installed _inside WSL Ubuntu_** (`sudo snap install multipass`), not on Windows.
>   There it uses **KVM** (nested virtualization: `/dev/kvm` exists in WSL), and the VMs sit on a bridge that WSL
>   reaches directly. (Installed on Windows, it would need admin rights and put the VMs on a Hyper-V network
>   outside WSL; we didn't need to try that.)
> - Ubuntu **24.04** images (not 22.04), and the VMs live in WSL's virtual disk, not on D:.

---

## Q6. What is kind?

**kind = Kubernetes IN Docker.** Each Kubernetes **node** runs as a **Docker container** (instead of a VM),
with the real Kubernetes components inside. `kubectl` can't tell the difference: the same YAML and Helm
charts work on AKS.

```yaml
# kind-config.yaml
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
  - role: control-plane
    extraPortMappings: [{ containerPort: 80, hostPort: 80 }]
  - role: worker
  - role: worker
```

| Tool | How | Note |
|---|---|---|
| **kind** ✅ | node = Docker container | easy multi-node, "vanilla" Kubernetes, Terraform provider, used in CI |
| minikube | usually 1 node (VM or container) | single-node focus, many minikube-specific add-ons |
| k3d | like kind, but runs k3s | we'll learn k3s directly on VMs in Phase 5 |
| AKS/EKS/GKE | node = cloud VM | production, paid |

Limits: not for production; `LoadBalancer` services get no IP by default (we use Ingress + port mapping);
data is gone when the cluster is deleted; node images are ~1 GB (one reason Docker moved to D:).

---

## Q7. Will ArgoCD sync automatically or manually?

**Both, in that order** (Phase 6):
1. **Manual first**, to learn: push → app shows **OutOfSync** → read the diff → click **Sync**.
2. **Then automatic**, with two switches:
   ```yaml
   syncPolicy:
     automated:
       prune: true      # deleted from Git → deleted from the cluster
       selfHeal: true   # changed by hand in the cluster → reverted to match Git
   ```
3. A **drift experiment**: `kubectl scale` by hand, watch `selfHeal` undo it.
4. **dev** = auto-sync on every merge; **prod** = also auto-sync, but changes only enter prod's folder via a
   **PR you approve**. In real GitOps the human gate is the **PR merge**, not the Sync button.

Locally, GitHub can't send webhooks to your laptop, so ArgoCD **polls Git**: every 2–3 minutes by default, every
~60 s in our setup (`timeout.reconciliation`, [docs/06 Step 6.2](06-argocd.md)).

> **What we actually did (Phase 6):** we skipped the manual stage and went straight to auto-sync + prune + self-heal
> for both environments, because the experiments (Step 6.6) show each switch at work. The gate for prod is the
> **promotion PR** (Step 6.8). Measured: a hand `kubectl scale` was undone after ~30 s; a pushed tag was live
> ~2½ minutes later.

---

## Q8. With auto-sync, what tests protect production?

Whatever is merged goes live, so the checks run **before** the merge, in layers:

| Layer | Checks | Phase |
|---|---|---|
| ① PR / CI | lint · unit tests · integration tests (real DB) · gitleaks · dependency scan · CodeQL · hadolint · image scan · K8s manifest checks (`helm lint`, `kubeconform`, `kube-linter`) · Terraform checks · ansible-lint · **test deploy to a throwaway kind cluster in CI + smoke tests** | 2, 3, 4, 5, 6 |
| ② Deploy | readiness/liveness probes · rolling update with `maxUnavailable: 0` (a bad version gets stuck, old pods keep serving) · resource limits · Argo CD hooks: migration as a `Sync` hook in wave -1 (not PreSync: that deadlocked a fresh install, docs/06 Step 6.4) and a PostSync smoke test | 3, 6 |
| ③ After deploy | alerts on errors/latency/restarts · synthetic checks (blackbox-exporter) · rollback = `git revert` · *(stretch)* Argo Rollouts canary with automatic rollback | 7 |

Two principles: **shift left** (catch problems as early as possible) and **fail fast** (cheap checks first).
**Branch protection** (Phase 2, done) is what makes this a gate instead of advice.

---

## Q9. Will we use Helm?

**Yes, from Phase 3**, in two ways:
1. **Packaging our own app**: templates + `values-dev.yaml` / `values-prod.yaml`, so one chart serves every environment.
   We write **plain YAML first** (to learn each Kubernetes object), then convert it, and use `helm template` to see what Helm generates.
2. **Installing other software**: ingress-nginx (3), ArgoCD (6), kube-prometheus-stack + Loki (7), Sealed/External Secrets + cert-manager (8).

Helm connects to everything: CI validates the chart (`helm lint`, schema checks, test install),
Terraform's `helm` provider installs platform pieces (4), ArgoCD renders the chart per environment (6).
We'll also compare Helm with **Kustomize** in Phase 3.

---

## Q10. Are the database and the API built by DevOps or by developers?

**Mostly developers.** In a real company you wouldn't write the Task API; it was written here because
DevOps needs a realistic workload.

| Area | Usually owned by |
|---|---|
| Business logic, endpoints, validation, DB schema + migration files, tests | 👩‍💻 Developers |
| The database **server** (provisioning, sizing, backups, HA, network access, upgrades) | 🛠️ DevOps / Platform (sometimes a DBA) |
| Secrets and config delivery (Key Vault, K8s Secrets) | 🛠️ DevOps |
| *When/how* migrations run (Job, PreSync hook) | 🛠️ DevOps (devs write them) |
| Pipelines, deployment, monitoring, alerts | 🛠️ DevOps / SRE |
| Dockerfile, compose, `/health` + `/ready`, log format, metrics | 🤝 **Shared**: DevOps sets the requirements and reviews |

As a DevOps engineer you should **read** the app well enough to know its contract (port 8000, `APP_*` env
vars, `/health`, `/ready`, needs PostgreSQL, `alembic upgrade head`), containerize it well, and debug it.
You don't need to write FastAPI from scratch. In startups the lines blur ("you build it, you run it").

---

## Q11. I followed the steps but didn't really understand them. What now?

That's normal; following along and understanding are different things. Everything is written down so you can
re-learn it at your own pace:
1. Start with [git-github-basics.md](git-github-basics.md) and the [glossary](glossary.md).
2. Re-read each phase guide, **running every command yourself** and comparing outputs.
3. Do each phase's **"Redo-it-yourself checklist"** and the exercises in the Git guide.
4. Ask about anything unclear; the answer gets added to the docs (like this file).

---

## Q12. Claude says it added a new section, but I don't see it on GitHub. Why?

Because the change is on a **branch**, not on `main` yet. GitHub shows `main` by default.
Real case: Steps 2.13/2.14 were pushed to `docs/pr-workflow`, but **no PR had been created**, so `main` didn't have them.

| Where you look | Shows the new section? |
|---|---|
| GitHub repo page (default = `main`) | ❌ until the PR is merged |
| GitHub with the branch selected | ✅ |
| Your laptop folder | ✅ only if your folder is switched to that branch (`git branch --show-current`) |

**How to see a branch on GitHub:** on the repo's **Code** tab, click the branch dropdown (it says `main`,
top-left above the file list) → pick the branch. Or open a URL with the branch name in it:
`https://github.com/<you>/<repo>/blob/<branch>/docs/02-ci.md`

**How to get it into `main`:** create the PR (the link printed by `git push`, or `/pull/new/<branch>`),
wait for green, **Squash and merge**. See [02-ci.md Step 2.13](02-ci.md#step-213-working-with-pull-requests-day-to-day-)
and [git-github-basics.md §4–6](git-github-basics.md).

**Check from the terminal** whether `main` on GitHub already has something:

```bash
curl -s https://raw.githubusercontent.com/<you>/<repo>/main/docs/02-ci.md | grep "^## Step 2.13"
```
No output = not on `main` yet.

---

## Q13. I opened the "Pull requests" tab and my branch isn't there. Why?

Because **pushing a branch does NOT create a pull request.** The *Pull requests* tab only lists PRs that
someone has **created**. A pushed branch with no PR is just a branch: it's on GitHub, but it isn't in that list.
Real case: `docs/github-handbook` was pushed, but the list showed only Dependabot's PR #1.

```mermaid
flowchart LR
    A["git push -u origin my-branch"] --> B["Branch exists on GitHub<br/>(Code tab → branch dropdown)"]
    B -->|"YOU click 'Create pull request'"| C["PR #N exists<br/>(now visible in Pull requests tab)"]
    C --> D["CI runs → green → Squash and merge"]
```

| What you did | Branch on GitHub? | In *Pull requests* tab? |
|---|---|---|
| `git push -u origin my-branch` | ✅ | ❌ |
| Opened `/pull/new/my-branch` (the compare page) | ✅ | ❌ still a preview, no `#number` |
| Clicked the green **Create pull request** button | ✅ | ✅ gets a `#number` |

**How to create it** (any of these):
1. Open `https://github.com/<you>/<repo>/pull/new/<branch>` → fill the title → click **Create pull request**.
2. Or: repo page → yellow banner *"my-branch had recent pushes"* → **Compare & pull request** → **Create pull request**.
3. Or: *Pull requests* tab → **New pull request** → set **base: `main`**, **compare: `my-branch`** → **Create pull request**.

**Check from the terminal:**

```bash
git ls-remote --heads origin my-branch     # prints a line → the branch IS on GitHub
curl -s "https://api.github.com/repos/<you>/<repo>/pulls?head=<you>:my-branch" | grep '"number"'
                                            # prints nothing → no PR yet
```

---

## Q16. Why does Ansible run from a virtualenv in WSL and not from a Docker container like the other tools?

We tried the container first (an "execution environment": same image locally and in CI). It **couldn't reach the
VMs**: `ssh: connect to host 10.97.0.6 port 22: Connection timed out`, also with `--network host`. Docker
Desktop's engine runs in its own small VM with its own network; the Multipass bridge exists only inside WSL
Ubuntu. So:

| Job | Runs where | Why |
|---|---|---|
| Real runs (`ansible-playbook site.yml`) | Python 3.13 **virtualenv in WSL** (`scripts/ansible-setup.sh`) | needs the VM network |
| Checks (ansible-lint, syntax check) | **Docker image** `ansible/Dockerfile` (CI + `ci-local.sh`) | no network needed, identical on every machine |

Both are built from the **same lock files** (`ansible/requirements.txt` + `requirements.yml`), so the versions
match. Details: [docs/05 Step 5.3](05-ansible.md#step-53-the-control-node).

---

## Q17. Do the 3 VMs have to keep running? What do they cost my laptop?

About **6 GB RAM** (3 × 2 GB) and ~3 × 12 GB of (thin) disk inside WSL's virtual disk. Stop them when you're done:

```bash
bash scripts/lab-vms.sh stop       # power off, keep everything (resume: bash scripts/lab-vms.sh up)
bash scripts/lab-vms.sh destroy    # delete them for good (asks first); rebuild = up + ansible-playbook site.yml
```

After `up`, check that the IPs didn't change (`lab-ips.yml` is rewritten every time) and re-run
`ansible-playbook site.yml`: on a healthy lab it reports `changed=0`.

---

## Q18. Terraform or Ansible: which one do I use for what?

**Terraform creates, Ansible configures.** Terraform talks to APIs (Azure, kind, Helm) and keeps a **state** of
what it made; Ansible logs into machines over SSH and makes them look like the playbook says, without a state file.
Typical pairing in a company: Terraform creates 10 Azure VMs + network + firewall rules; Ansible installs and
hardens what runs inside them. With managed Kubernetes (AKS), there are no VMs to configure, so Ansible's share
shrinks, but it stays the tool for "servers you log into" (databases, bastions, build agents, on-prem).

---

## Q19. Since Phase 6, `helm list` shows nothing for taskapi. Is the app gone?

No. Argo CD renders the chart with `helm template` and applies the result itself; it never creates a Helm
**release**, so Helm has nothing to list. Check the app with `kubectl -n argocd get applications` or the UI. The
old Helm release records were deleted on purpose ([docs/06 Step 6.5](06-argocd.md)): with them, a `helm uninstall
taskapi` would have deleted the live app. Deployment history is now `git log` (and the Application's
**History** tab, which lists commits).

---

## Q20. May I still use `kubectl` and `helm` on the cluster?

**Reading: always** (`get`, `describe`, `logs`, `top`, `exec` for debugging). **Changing the app: no.** Argo
CD's self-heal undoes it within ~30 s, and even if it didn't, the change would be invisible in Git. Change the
`values-*.yaml` through a PR instead. Exceptions, on purpose and written down: emergencies like terminating a stuck
sync, or the password recovery in [docs/06 Step 6.4](06-argocd.md). The **platform** (Argo CD itself, Envoy
Gateway, metrics-server, namespaces) stays Terraform's job.

---

## Q21. Why Prometheus + Grafana + Loki, and not Azure Monitor?

Three reasons: they're **free** and run on the laptop now; they're the **most common** open-source monitoring
stack, so the skills apply in any company and any cloud; and the app's side (`/metrics`, ServiceMonitor, alert
rules, dashboard JSON) **doesn't change** when the cluster moves. On AKS (Phase 8) you can keep running this exact
stack, or switch to Azure's **managed** versions (Azure Monitor managed service for Prometheus + Azure Managed
Grafana), which read the same `/metrics` and the same PromQL. What changes is who runs the servers, not what
you learned. Details: [docs/07 Step 7.1](07-monitoring.md).

---

## Q22. Right after merging Phase 7, `TaskapiDown` fires for dev. Is something broken?

Probably not. dev now has a ServiceMonitor, but until CI deploys a **new** image, dev still runs `sha-98895cb`,
which was built before `/metrics` existed. Prometheus finds nothing on port 9000 → `up == 0` → the alert fires
after 2 minutes. That's the alert doing its job. It resolves once dev runs an image built from the merged code
(CI's `deploy-dev` job, or a small PR that sets the new tag). See [docs/07 Step 7.8](07-monitoring.md).

---

## Q23. Does the monitoring stack slow down my laptop?

It needs ~**1.3 GB RAM** and ~0.2 CPU at rest (measured in [docs/07 Step 7.4](07-monitoring.md)), plus a few
GB on Docker's disk (images, 3 days of metrics and logs). What really slowed things down during Phase 7 was
something else: the **3 Phase 5 VMs** were still running and used ~2 CPUs and ~4 GB, in the same WSL VM as
Docker. Stop them when you don't need them ([Q17](#q17-do-the-3-vms-have-to-keep-running-what-do-they-cost-my-laptop)).
And keep an eye on free space on D: (`Get-PSDrive D` in PowerShell): when it reached 0, Docker crashed.

---

## Q24. Why write all the Azure code before having an Azure account?

Because the free trial is **$200 for 30 days, counted from sign-up**. Everything that can be checked offline
(syntax, the provider's schema, formatting, tflint, Trivy, the chart for every environment) costs nothing and
found 5 real problems ([docs/08 Step 8.2](08-azure.md)), including 3 resources whose arguments changed in
azurerm 5.x. On sprint day the trial days go to running and learning, not to fixing typos. What can't be checked
offline (names taken, quota, timings) is marked 🔮 in the guide.

---

## Q25. Where is the database password on Azure, and who can read it?

In **Key Vault** (`kv-devopslab-vf8a2`, secret `taskapi-db-password`), put there by Terraform. Inside AKS, the
**External Secrets Operator** copies it into the Kubernetes Secret `taskapi-db`, logging in with **workload
identity** (no stored key). Readers: you (Secrets Officer, from Terraform), ESO's identity (Secrets User, this vault
only), and only for the namespaces `taskapi-dev` / `taskapi-prod` (the ClusterSecretStore's `conditions`).
It is **never in Git**: Git only holds the *order* (an ExternalSecret). It is in the Terraform state of layer 1,
which is why that state lives in a Storage Account with no keys and Entra ID logins only.

---

## Q26. Does GitHub get an Azure password to push images into ACR?

**No.** The CI job asks GitHub for a short-lived OIDC token ("repo valinfernanda/devops-project, branch main") and
trades it at Entra ID for an Azure token, because the identity `id-devopslab-github-ci` has a **federated
credential** for exactly that subject. The 4 repository *variables* (client id, tenant id, subscription id,
registry name) are not secrets: without a valid token they're useless. A pull request or a fork gets a different
subject and is refused. See [docs/08 Step 8.7](08-azure.md).

---

## Q27. Will Phase 8 break my kind cluster, and what happens after the 30 days?

**kind:** no. Its root Application reads `gitops/apps`, which didn't change. The AKS-only files
(`gitops/aks/`, `values-aks-*.yaml`) are only read by the AKS cluster. One visible difference: the next
`terraform plan` in `terraform/local/platform` shows 1 in-place update (the gateway chart's version number).

**After 30 days:** destroy in the order platform → infra → bootstrap ([docs/08 Step 8.8](08-azure.md)) and delete
the GitHub variable `ACR_NAME`; CI then skips `acr-import` and works exactly like Phase 6–7. The code stays in the
repo, validated on every PR, ready for the next subscription.
