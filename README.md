# DevOps Project: Learning Full DevOps From Zero (Free, Local-First)

[![CI](https://github.com/valinfernanda/devops-project/actions/workflows/ci.yml/badge.svg)](https://github.com/valinfernanda/devops-project/actions/workflows/ci.yml)
[![CodeQL](https://github.com/valinfernanda/devops-project/actions/workflows/codeql.yml/badge.svg)](https://github.com/valinfernanda/devops-project/actions/workflows/codeql.yml)

This project is built **one step at a time**. Every phase has its own guide in [`docs/`](docs/).
Each guide is written so you can **redo everything on your own** and understand *why* each step exists,
not just *what* to type.

## 📖 How to study this repo on your own

Everything we did is written down: concepts, every command, every click on GitHub, and every mistake
we made along the way. Suggested order:

| # | Read | Why |
|---|---|---|
| 1 | [docs/glossary.md](docs/glossary.md) | Keep it open in a second tab: every technical word, in plain English |
| 2 | [docs/git-github-basics.md](docs/git-github-basics.md) | Git, branches, pull requests, merging, from zero (+ 4 practice exercises) |
| 2b | [docs/github-handbook.md](docs/github-handbook.md) | Real outputs (fetch vs pull, conflicts, undo…), every GitHub feature, programmer + DevOps cases |
| 🗺️ | [docs/roadmap.md](docs/roadmap.md) | The whole build order on one page: Phase 0 → 8, 33 steps, one picture |
| 3 | [docs/00-setup.md](docs/00-setup.md) | Phase 0: prepare the laptop |
| 4 | [docs/01-app-docker.md](docs/01-app-docker.md) | Phase 1: the app, Docker, Compose |
| 5 | [docs/02-ci.md](docs/02-ci.md) | Phase 2: CI, security scans, branch protection, PR workflow |
| 6 | [docs/03-kubernetes-helm.md](docs/03-kubernetes-helm.md) | Phase 3: Kubernetes by hand, 7 experiments, then a Helm chart |
| 7 | [docs/04-terraform.md](docs/04-terraform.md) | Phase 4: the cluster and its add-ons as Terraform code (2 layers + 1 module), Terraform in CI |
| 8 | [docs/05-ansible.md](docs/05-ansible.md) | Phase 5: 3 real VMs (Multipass + KVM in WSL), hardened and turned into a k3s cluster by Ansible, app deployed on top |
| 9 | [docs/06-argocd.md](docs/06-argocd.md) | Phase 6: GitOps with Argo CD: merge = deploy, revert = rollback, CI bumps dev, prod by promotion PR |
| 10 | [docs/07-monitoring.md](docs/07-monitoring.md) | Phase 7: metrics in the app, Prometheus + Grafana + Loki + Alertmanager installed by Argo CD, tested alerts, 2 real incidents |
| 11 | [docs/08-azure.md](docs/08-azure.md) | Phase 8: Azure as Terraform (state, VNet, AKS, ACR, Key Vault, managed PostgreSQL), secret-less logins (OIDC), the same platform module + Argo CD on AKS; code ready, 30-day sprint next |
| ➕ | [docs/faq.md](docs/faq.md) | Every question asked along the way (Azure or not? what is kind? who owns the DB? …) |

**How to use each guide:**
1. Read a step's 🎯 Objective and 📚 Concepts **before** looking at commands.
2. Run the commands yourself, and compare your output with the 📤 Output section.
3. Read the 🧯 Troubleshooting / "real mistake" boxes: those are things that actually went wrong for us.
4. At the end of each phase, do the **"Redo-it-yourself checklist"** without looking at the steps.
5. If a word is unclear → [glossary](docs/glossary.md). If a Git/GitHub step is unclear → [basics](docs/git-github-basics.md).

## How every guide is structured

Every step in every guide follows the same template:

| Section | What it tells you |
|---|---|
| 🎯 **Objective** | What this step must achieve, in one or two sentences |
| ❓ **Why** | Why the step is needed and what breaks if you skip it |
| 📚 **Concepts** | The theory you need to understand the step |
| 🛠️ **Tool** | Which program does the work |
| ⌨️ **Commands** | The exact commands, with every flag explained |
| 📤 **Output** | What we actually got when we ran it (real output, not invented) |
| ✅ **Verify** | How to prove the step worked |
| 🧯 **Troubleshooting** | Common errors and how to fix them |

Between processes there is a **"Where are we now?" flowchart**, so you always know what is done and what comes next.

## Big picture: what we are building

```mermaid
flowchart LR
    dev["You<br/>write code"] -->|git push| gh["GitHub repo"]
    gh --> ci["GitHub Actions (CI)<br/>test, build, scan"]
    ci -->|push image| reg["GHCR<br/>container registry"]
    ci -->|update image tag| gh
    gh -->|watched by| argo["ArgoCD (CD)"]
    argo -->|deploys to| k8s["Kubernetes cluster<br/>(kind on laptop, AKS later)"]
    reg -->|image pulled by| k8s
    k8s --> mon["Prometheus + Grafana<br/>monitoring and alerts"]
    tf["Terraform"] -.creates.-> k8s
    ans["Ansible"] -.configures.-> vms["VMs (Multipass)<br/>with k3s"]
    reg -->|image pulled by| vms
```

## Stack (all free)

| Area | Tool | Paid cloud equivalent |
|---|---|---|
| Workstation | WSL2 Ubuntu 22.04 | — |
| Containers | Docker | — |
| Kubernetes | kind (Kubernetes IN Docker) | AKS / EKS / GKE |
| Infrastructure as Code | Terraform | Terraform against Azure |
| Configuration management | Ansible + local VMs (Multipass + KVM inside WSL) | Azure VMs |
| Kubernetes packaging | Helm | — |
| Traffic into the cluster | Gateway API + Envoy Gateway | Azure Application Gateway for Containers |
| CI | GitHub Actions | Azure DevOps Pipelines |
| CD / GitOps | ArgoCD | — |
| Registry | GHCR (GitHub Container Registry) | ACR |
| Monitoring | Prometheus + Grafana + Loki | Azure Monitor |
| Real cloud (later) | Azure free trial ($200 / 30 days) | — |

## Roadmap & progress

- [x] **Phase 0: Workstation setup** → [docs/00-setup.md](docs/00-setup.md) ✅
- [x] **Phase 1: Application + Docker** → [docs/01-app-docker.md](docs/01-app-docker.md) ✅
- [x] **Phase 2: CI with GitHub Actions** → [docs/02-ci.md](docs/02-ci.md) ✅
- [x] **Phase 3: Kubernetes + Helm** → [docs/03-kubernetes-helm.md](docs/03-kubernetes-helm.md) ✅
- [x] **Phase 4: Terraform (cluster and add-ons as code)** → [docs/04-terraform.md](docs/04-terraform.md) ✅
- [x] **Phase 5: Ansible (provision VMs + install k3s)** → [docs/05-ansible.md](docs/05-ansible.md) ✅
- [x] **Phase 6: CD / GitOps with Argo CD** → [docs/06-argocd.md](docs/06-argocd.md) ✅ (👤 GitHub setup for auto-deploy to dev: Step 6.7)
- [x] **Phase 7: Monitoring & logging** → [docs/07-monitoring.md](docs/07-monitoring.md) ✅ (👤 after merging: root → `main`, Step 7.8)
- [ ] **Phase 8: Azure** → [docs/08-azure.md](docs/08-azure.md)
  - [x] 8a: all code written and validated offline (3 Terraform layers, chart 0.4.0, `gitops/aks`, CI `acr-import`) ✅
  - [ ] 8b: 👤 the 30-day sprint: sign up, apply, run, destroy (Steps 8.3–8.8)

> **Why Azure comes last:** the free trial credit ($200) expires **30 days after sign-up**.
> We build all the skills locally first, prepare the Azure Terraform code in advance, and only then
> sign up, so no day of the trial is wasted.

## Quick start (inside WSL Ubuntu)

```bash
cp .env.example .env                 # then set POSTGRES_PASSWORD
docker compose up -d --build         # db → migrate → api
curl localhost:8000/health           # {"status":"ok",...}
docker compose run --build --rm tests  # 15 tests, own throwaway database (--build: never test a stale image)
```

API docs: <http://localhost:8000/docs>

## Quick start on Kubernetes (inside WSL Ubuntu)

```bash
bash scripts/k8s-up.sh prod                       # kind cluster + Envoy Gateway + metrics-server + dev & prod releases
curl http://taskapi-dev.localhost:8090/health     # dev
curl http://taskapi.localhost:8090/health         # prod
kind delete cluster --name devops-lab             # throw it all away
```

## Quick start with Terraform (Phase 4, inside WSL Ubuntu)

```bash
terraform -chdir=terraform/local/cluster  init && terraform -chdir=terraform/local/cluster  apply   # layer 1: kind cluster
terraform -chdir=terraform/local/platform init && terraform -chdir=terraform/local/platform apply   # layer 2: Envoy Gateway, metrics-server, namespaces, Gateway
helm upgrade --install taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --wait  # the app, Phase 4 only (since Phase 6: Argo CD does it)
curl http://taskapi-dev.localhost:8090/health
terraform -chdir=terraform/local/platform destroy && terraform -chdir=terraform/local/cluster destroy  # reverse order
```

## Quick start with GitOps (Phase 6, inside WSL Ubuntu)

The two Terraform layers above now also install **Argo CD**, which deploys dev and prod **from `main`** by itself.

```bash
kubectl -n argocd get applications              # root, taskapi-dev, taskapi-prod → Synced Healthy
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
# UI: http://argocd.localhost:8090 (user admin)
bash scripts/promote.sh                         # dev's version → a branch + commit for prod; push it, open a PR
```

Deploy = merge a PR. Rollback = revert it. Cheat sheet: [docs/06-commands.md](docs/06-commands.md).

## Quick start with monitoring (Phase 7, inside WSL Ubuntu)

The same two Terraform layers; Argo CD then also installs Prometheus, Alertmanager, Grafana, Loki and Alloy.

```bash
kubectl -n argocd get applications              # + kube-prometheus-stack, loki, alloy → Synced Healthy
kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
# Grafana: http://grafana.localhost:8090 (user admin) → Dashboards → Task API
# Prometheus: http://prometheus.localhost:8090/targets · Alertmanager: http://alertmanager.localhost:8090
bash scripts/ci-local.sh helm                   # incl. the alert-rule unit tests (promtool)
```

Cheat sheet: [docs/07-commands.md](docs/07-commands.md). Needs ~1.3 GB RAM and a few GB on Docker's disk.

## Quick start on Azure (Phase 8, inside WSL Ubuntu, 👤 needs an Azure subscription)

Three Terraform layers, in order; then Argo CD installs everything from `gitops/aks/apps`. Full runbook: [docs/08 Steps 8.3–8.8](docs/08-azure.md).

```bash
az login --use-device-code && export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform -chdir=terraform/azure/bootstrap init && terraform -chdir=terraform/azure/bootstrap apply   # state storage
terraform -chdir=terraform/azure/bootstrap output -raw backend_config > terraform/azure/backend.hcl
terraform -chdir=terraform/azure/infra init -backend-config=../backend.hcl && terraform -chdir=terraform/azure/infra apply -var-file=my.tfvars
terraform -chdir=terraform/azure/platform init -backend-config=../backend.hcl && terraform -chdir=terraform/azure/platform apply
curl -s http://taskapi-vf8a2.westeurope.cloudapp.azure.com/health
# at the end: destroy platform → infra → bootstrap
```

Cheat sheet: [docs/08-commands.md](docs/08-commands.md). ≈ $110–125 for 30 days running 24/7 (trial credit: $200).

## Quick start with Ansible (Phase 5, inside WSL Ubuntu)

One-time: `sudo snap install multipass` and Python 3.13 (deadsnakes PPA), see [docs/05 Steps 5.2–5.3](docs/05-ansible.md).

```bash
bash scripts/lab-vms.sh up               # 3 Ubuntu 24.04 VMs (Multipass + KVM), writes the inventory IPs
bash scripts/ansible-setup.sh            # control node: Python 3.13 venv with pinned Ansible + collections
source scripts/ansible-env.sh            # activate it (every new terminal)
ansible-playbook site.yml                # harden the VMs → k3s cluster → taskapi via Helm → /health check
ansible-playbook site.yml                # again: changed=0 (idempotent)
KUBECONFIG=~/.kube/devops-lab-k3s.yaml kubectl get nodes
bash scripts/lab-vms.sh destroy          # throw the VMs away (asks first)
```

## Folder structure (grows each phase)

```
devops-project/
├── README.md              ← you are here
├── compose.yaml           ← local stack: PostgreSQL + migrations + API (+ tests)
├── .env.example           ← template for local secrets (.env itself is never committed)
├── .gitignore             ← files that must never be committed (secrets, state)
├── .gitattributes         ← forces Linux line endings for scripts/configs
├── .github/
│   ├── workflows/ci.yml   ← CI: lint, scans, tests, build, push to GHCR, Terraform/Ansible/Helm checks, deploy-dev
│   ├── workflows/codeql.yml ← SAST for Python + workflow files
│   └── dependabot.yml     ← weekly dependency update PRs
├── k8s/
│   ├── kind-cluster.yaml  ← local 3-node Kubernetes cluster
│   ├── platform/          ← shared front door (Gateway) + namespaces (DevOps-owned)
│   └── manifests/         ← the app as plain Kubernetes YAML, written by hand
├── helm/taskapi/          ← the same app as a Helm chart (values-dev / values-prod / values-k3s / values-aks-*); image.tag per env;
│                            since 0.3.0 also its ServiceMonitor, alert rules and Grafana dashboard; 0.4.0: password from Key Vault
├── gitops/
│   ├── apps/              ← what Argo CD deploys: 2 AppProjects, taskapi-dev/prod (P6), kube-prometheus-stack, loki, alloy (P7)
│   ├── aks/               ← Phase 8: the same for AKS (+ External Secrets Operator, ClusterSecretStore → Key Vault)
│   └── values/monitoring/ ← Phase 7: our settings for the 3 monitoring charts (+ an AKS overlay)
├── terraform/
│   ├── .tflint.hcl        ← Terraform linter rules
│   ├── local/cluster/     ← layer 1: the kind cluster as code
│   ├── local/platform/    ← layer 2: Envoy Gateway, metrics-server, namespaces, Gateway, Argo CD + root app, monitoring namespace
│   ├── azure/bootstrap/   ← Phase 8 layer 0: Storage Account for the Terraform state
│   ├── azure/infra/       ← Phase 8 layer 1: VNet, AKS, ACR, Key Vault, PostgreSQL, identities, budget
│   ├── azure/platform/    ← Phase 8 layer 2: the platform module on AKS
│   └── modules/k8s-platform/ ← reusable platform module (kind AND AKS)
├── lab/cloud-init.yaml    ← what each lab VM gets at birth: admin user "ops" + your SSH key
├── ansible/               ← Phase 5: inventory, roles (base, ssh_hardening, firewall, k3s, taskapi), playbooks
│   ├── site.yml           ← everything: provision.yml → k3s.yml → deploy-app.yml
│   └── Dockerfile         ← pinned checks image (ansible-lint, syntax check) for CI + ci-local
├── app/                   ← Task API (FastAPI + PostgreSQL)
│   ├── Dockerfile         ← production multi-stage image (311 MB, non-root)
│   ├── taskapi/           ← application code (metrics.py: Prometheus metrics on port 9000)
│   ├── migrations/        ← Alembic database migrations
│   └── tests/             ← unit + integration tests
├── tests/alerts/          ← Phase 7: unit tests for the app's alert rules (promtool)
├── scripts/
│   ├── 00-install-tools.sh   ← installs kubectl, kind, terraform, helm, ansible, k9s
│   ├── ci-local.sh           ← runs the CI checks locally before you push (`terraform` / `ansible` / `helm` = only those)
│   ├── promote.sh            ← Phase 6: dev's image tag → a prod promotion branch + commit (then a PR)
│   ├── lab-vms.sh            ← creates / stops / destroys the 3 lab VMs (Multipass), writes the inventory IPs
│   ├── ansible-setup.sh      ← builds the Ansible control node (Python 3.13 virtualenv, pinned versions)
│   ├── ansible-env.sh        ← `source` it: activates that virtualenv for the current terminal
│   └── git-playground.sh     ← safe Git sandbox: replays every handbook example
└── docs/                  ← one detailed guide per phase
    ├── 00-setup.md
    ├── 01-app-docker.md
    ├── 02-ci.md
    ├── 03-kubernetes-helm.md
    ├── 04-terraform.md
    ├── 05-ansible.md
    ├── 06-argocd.md
    ├── 07-monitoring.md
    ├── 08-azure.md        (+ 0N-commands.md: one-page cheat sheets)
    ├── git-github-basics.md ← Git & GitHub from zero (+ exercises)
    ├── github-handbook.md ← real outputs, every GitHub feature, programmer + DevOps cases
    ├── glossary.md        ← every term, plain English
    ├── faq.md             ← questions & answers from the journey
    └── images/            ← screenshots used in the guides
```
