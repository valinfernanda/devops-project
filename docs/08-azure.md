# Phase 8: Azure (AKS, ACR, Key Vault, managed PostgreSQL) with Terraform

> 🎯 **Phase objective:** run the same app, the same Argo CD and the same monitoring **in the cloud** instead of
> on a laptop: AKS instead of kind, Azure Container Registry next to the cluster, the database as a managed
> service, the password in Key Vault (never in Git, never in a Kubernetes manifest), a real public address, and
> logins **without stored secrets** (OIDC / workload identity). All of it as Terraform code, reusing the Phase 4
> module.

**Status:** ⏳ **8a done: the code is written and checked offline** (5 Dec 2026). Nothing has been created in
Azure yet: there is no Azure account yet. Every Terraform layer passes `terraform validate` against the real
provider (azurerm 5.15.0), plus `tflint` and Trivy; the chart and the GitOps files pass `helm lint` and
kubeconform. **8b, the 30-day sprint** (👤 sign up, then Steps 8.3–8.8) is still ahead. What this guide says
about Azure's *behaviour* (how long an apply takes, what the outputs look like) is **expected, not seen**:
those sections are marked 🔮 and get replaced by real output on sprint day.

**Legend:** ✅ done · ⏳ waiting · ⚠️ problem found · 👤 you must do this · 🧪 experiment · 🔮 expected, not yet seen

> New words (tenant, subscription, resource group, region, Entra ID, managed identity, role assignment, RBAC,
> OIDC, federated credential, workload identity, AKS, node pool, CNI overlay, Cilium, ACR, Key Vault, soft
> delete, External Secrets Operator, ClusterSecretStore, Flexible Server, delegated subnet, private DNS zone,
> static public IP, DNS label, budget, quota, remote state, partial backend configuration…) are explained in
> **Step 8.1**, and all of them are in the [glossary](glossary.md). Owner of this phase: **🛠️ DevOps** (the app
> team only sees a different `values-aks-*.yaml`).

---

## 🧭 Programmer or DevOps? How to read this phase

| Step | Owner | What a programmer should know | What a DevOps engineer takes from it |
|---|---|---|---|
| 8.1 Azure in plain words | 🤝 Shared | ⭐ Where the app runs, where the password lives, what it costs | Tenant/subscription/RG, identities and roles, the network |
| 8.2 Code first, account later | 🛠️ DevOps | — | ⭐ Validating cloud code at $0, 5 real problems |
| 8.3 👤 Sign-up day + layer 0 (state) | 👤 You | — | Trial limits, quota, a remote state you create yourself |
| 8.4 Layer 1: network, AKS, ACR, Key Vault, DB | 🛠️ DevOps | The DB host name and database name of each env | ⭐ Every resource, every role, file by file |
| 8.5 Layer 2: the same platform module on AKS | 🛠️ DevOps | — | ⭐ What changes between kind and AKS (6 lines) |
| 8.6 GitOps on AKS | 🤝 Shared | ⭐ `values-aks-*.yaml`, the password from Key Vault | ESO + workload identity, a second GitOps folder |
| 8.7 👤 CI: copy each image into ACR | 👤 You | Your merge now also lands in Azure | ⭐ GitHub → Azure login with OIDC, no secret |
| 8.8 Costs, pause, clean up | 👤 You | — | ⭐ Budget alerts, stop vs destroy, the right order |

**Fast reading path:** 8.1 → 8.5 (the kind/AKS table) → 8.6. Before sprint day: read 8.3–8.8 once completely.

---

## Where are we now?

```mermaid
flowchart TD
    P7(["Phase 7: monitoring ✅<br/>(all on kind)"]) --> A
    A["8.1 Azure in plain words"] --> B["8.2 Code first: 3 Terraform layers,<br/>chart 0.4.0, gitops/aks, CI job<br/>✅ validated offline · ⚠️ 5 real problems"]
    B --> C["8.3 👤 sign up · quota · layer 0 (state)"]
    C --> D["8.4 layer 1: VNet, AKS, ACR, Key Vault, PostgreSQL, budget"]
    D --> E["8.5 layer 2: platform module on AKS<br/>(Envoy Gateway on a static public IP, Argo CD)"]
    E --> F["8.6 Argo CD installs ESO, monitoring, taskapi<br/>→ http://taskapi-vf8a2.westeurope.cloudapp.azure.com"]
    F --> G["8.7 👤 GitHub variables → CI imports every new image into ACR"]
    G --> H["8.8 👤 watch the budget · pause · destroy at the end"]

    classDef done fill:#2e7d32,color:#fff
    classDef you fill:#f9a825,color:#000
    class A,B,P7 done
    class C,D,E,F,G,H you
```

### What we end up with (🔮 on sprint day)

```mermaid
flowchart LR
    user["browser"] -->|"http://taskapi-vf8a2.westeurope<br/>.cloudapp.azure.com"| pip["static public IP<br/>pip-devopslab-gateway"]
    gh["GitHub Actions<br/>(OIDC token)"] -->|"az acr import"| acr["ACR<br/>acrdevopslabvf8a2"]
    subgraph rg["resource group rg-devopslab"]
        pip --> lb["Azure Load Balancer"]
        subgraph vnet["VNet 10.10.0.0/16"]
            subgraph aks["snet-aks 10.10.0.0/22: AKS, 2 × B2s"]
                envoy["Envoy Gateway"] --> prod["taskapi-prod"]
                dev["taskapi-dev<br/>(not public)"]
                argo["Argo CD"]
                eso["External Secrets<br/>Operator"]
                mon["Prometheus · Grafana<br/>Loki · Alloy"]
            end
            subgraph snetdb["snet-db 10.10.8.0/24"]
                pg["PostgreSQL Flexible Server<br/>taskapi_dev · taskapi_prod"]
            end
        end
        lb --> envoy
        kv["Key Vault<br/>taskapi-db-password"]
        acr
    end
    prod & dev -->|"private IP only"| pg
    eso -->|"workload identity"| kv
    aks -->|"AcrPull"| acr
    argo -->|"git pull"| repo["GitHub repo<br/>gitops/aks/apps"]
    subgraph st["rg-devopslab-tfstate"]
        tfstate["Storage Account<br/>Terraform state"]
    end
```

| Who | Does what | Never does |
|---|---|---|
| **Terraform layer 0** (`terraform/azure/bootstrap`) | the Storage Account that holds the state of layers 1 and 2 | anything else (its own state stays a local file) |
| **Terraform layer 1** (`terraform/azure/infra`) | network, AKS, ACR, Key Vault (+ the DB password in it), PostgreSQL, identities, budget | touch anything *inside* Kubernetes |
| **Terraform layer 2** (`terraform/azure/platform`) | Envoy Gateway, the Gateway on the static IP, Argo CD + root app, namespaces, ESO's service account | install apps or monitoring (Argo CD does) |
| **Argo CD** | installs ESO, the ClusterSecretStore, monitoring and taskapi from `gitops/aks/apps` | create Azure resources |
| **External Secrets Operator** | copies the DB password from Key Vault into the Secret `taskapi-db` | store it anywhere else |
| **GitHub Actions** | builds the image (GHCR, as before) and asks Azure to copy it into ACR | hold an Azure password (there is none) |
| **You** | sign up, run the 3 layers in order, set 4 GitHub variables, watch the budget, destroy at the end | put an e-mail, password or key in Git |

### New files in this phase

```
terraform/azure/
├── bootstrap/                      ← LAYER 0: the Storage Account for Terraform state (local state)
│   ├── versions.tf  providers.tf  variables.tf  main.tf  outputs.tf  .terraform.lock.hcl
├── infra/                          ← LAYER 1 (state in Azure, key infra.tfstate)
│   ├── versions.tf  providers.tf  variables.tf  example.tfvars  outputs.tf  .terraform.lock.hcl
│   ├── main.tf                     ← resource group, VNet, 2 subnets, private DNS zone for the DB
│   ├── aks.tf                      ← AKS cluster, network roles, static public IP with DNS name
│   ├── registry.tf                 ← ACR + "the nodes may pull"
│   ├── keyvault.tf                 ← Key Vault + the DB password in it
│   ├── database.tf                 ← PostgreSQL Flexible Server (private) + 2 databases
│   ├── identities.tf               ← 2 identities that log in with OIDC: ESO and GitHub CI
│   └── budget.tf                   ← e-mail at 50 % / 80 % / forecast 100 %
└── platform/                       ← LAYER 2 (state in Azure, key platform.tfstate)
    ├── versions.tf  providers.tf  variables.tf  outputs.tf  .terraform.lock.hcl
    └── main.tf                     ← the k8s-platform module with AKS settings + ESO's service account
helm/taskapi/
├── templates/externalsecret.yaml   ← "ESO, make the Secret taskapi-db from Key Vault"
├── values-aks-dev.yaml             ← AKS differences for dev (registry, DB host, not public)
└── values-aks-prod.yaml            ← AKS differences for prod (registry, DB host, public hostname)
gitops/aks/
├── apps/                           ← what the AKS root Application reads (kind keeps gitops/apps)
│   ├── project-platform.yaml  project-taskapi.yaml
│   ├── external-secrets.yaml       ← ESO chart 2.15.0
│   ├── secret-store.yaml           ← Application for the folder below
│   ├── monitoring-*.yaml           ← the 3 monitoring Applications (+ an AKS values file)
│   └── taskapi-dev.yaml  taskapi-prod.yaml
└── secret-store/cluster-secret-store.yaml   ← "Key Vault kv-devopslab-vf8a2, via workload identity"
gitops/values/monitoring/aks-kube-prometheus-stack.yaml   ← no HTTPRoutes on a public Gateway
docs/08-azure.md  docs/08-commands.md
```

Changed files:
[`terraform/modules/k8s-platform/`](../terraform/modules/k8s-platform/) (new variable `gateway_service_annotations`,
chart `platform-gateway` 0.2.0) ·
[`helm/taskapi/`](../helm/taskapi/) chart **0.4.0** (`database.externalSecret`) ·
[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) (validate the Azure layers, lint/render the AKS values,
kubeconform `gitops/aks`, new job `acr-import`, `deploy-dev` waits for it) ·
[`scripts/ci-local.sh`](../scripts/ci-local.sh) (same checks) · [`.gitignore`](../.gitignore) (`terraform/azure/backend.hcl`).

> 💡 **kind is not affected.** kind's root Application still reads `gitops/apps`; nothing there changed. The only
> thing you'll notice on kind: `terraform -chdir=terraform/local/platform plan` shows **1 in-place update**
> (`helm_release.gateway`, chart 0.1.0 → 0.2.0). The rendered objects are identical (no annotations on kind).

---

## Step 8.1: Azure in plain words

### 🎯 Objective
Know the handful of Azure ideas this phase uses, and what every piece costs, **before** creating anything.

### 📚 Concept: the containers Azure puts things in

```
Entra ID tenant  (your "organisation" and its users; made automatically when you sign up)
└── Subscription (the billing account: the free trial IS a subscription, $200 credit for 30 days)
    ├── Resource group rg-devopslab-tfstate   (a folder: delete it = delete everything inside)
    │   └── Storage Account (Terraform state)
    └── Resource group rg-devopslab
        ├── VNet, subnets, private DNS zone, public IP
        ├── AKS cluster ──► AKS makes its OWN group MC_rg-devopslab_aks-devopslab_westeurope
        │                   (node VMs, disks, load balancer); don't touch it, it goes with the cluster
        ├── ACR, Key Vault, PostgreSQL server, 2 managed identities
```

- **Region** (`westeurope`, Amsterdam): where the data center is. Prices differ per region; everything here is
  in one region, so traffic between the pieces is free.
- **Resource provider** (`Microsoft.ContainerService` = AKS, …): each Azure service must be *registered* once
  per subscription before you can use it (Step 8.3).

### 📚 Concept: who may do what (Entra ID, identities, roles)

| Idea | Plain words | In this phase |
|---|---|---|
| **Entra ID** (was "Azure AD") | Azure's login system: users, apps, identities | you log in with `az login` |
| **Managed identity** | an identity for a *program*, created and rotated by Azure; no password you could leak | AKS's own identity; `id-devopslab-external-secrets`; `id-devopslab-github-ci` |
| **Role assignment (RBAC)** | "identity X has role Y on scope Z" (scope = subscription, resource group or one resource) | AKS **AcrPull** on the registry; ESO **Key Vault Secrets User** on the vault; CI **AcrPush** on the registry |
| **OIDC token** | a short-lived, signed note: "I am *this* workload", issued by GitHub or by AKS | GitHub Actions job; ESO's pod |
| **Federated credential** | a rule on an identity: "accept OIDC tokens from issuer X with subject Y as proof that you are me" | ESO: issuer = AKS, subject = `system:serviceaccount:external-secrets:external-secrets`; CI: issuer = GitHub, subject = `repo:valinfernanda/devops-project:ref:refs/heads/main` |
| **Workload identity** | the AKS feature that gives pods such OIDC tokens and lets them trade them for Azure tokens | ESO logs in to Key Vault |

The big idea: **nothing in this phase stores an Azure secret.** No client secret in GitHub, no key in a
Kubernetes Secret. A leaked token expires within an hour and only works for the one thing its subject allows.

### 📚 Concept: the pieces

| Piece | What it is | Instead of (kind) |
|---|---|---|
| **AKS** | managed Kubernetes: Azure runs the control plane (free tier), we pay for the node VMs | kind's Docker containers |
| **Node pool** | the group of VMs that run pods. Ours: `system`, 2 × `Standard_B2s` (2 vCPU, 4 GB) | kind's 3 node containers |
| **Azure CNI overlay + Cilium** | pods get IPs from a private range (10.244.0.0/16) that doesn't use up VNet addresses; Cilium (eBPF) routes traffic and enforces NetworkPolicy | kind's kindnet |
| **ACR** | Azure Container Registry, inside Azure next to the cluster | GHCR (still used: CI pushes there first) |
| **Key Vault** | a safe for secrets, every read logged, access by role | the chart's random password |
| **External Secrets Operator (ESO)** | a Kubernetes controller: reads `ExternalSecret` orders and writes normal Secrets from a vault | — |
| **PostgreSQL Flexible Server** | managed PostgreSQL: Azure does backups, patches, the VM | the `taskapi-postgres` StatefulSet |
| **Delegated subnet + private DNS zone** | the DB gets an IP *inside our VNet* (snet-db) and a private DNS name; no public endpoint at all | the in-cluster Service |
| **Static public IP + DNS label** | a fixed internet address with a free name `<label>.westeurope.cloudapp.azure.com` | `127.0.0.1:8090` |
| **Budget** | e-mails when spending passes a threshold (an alert, not a stop) | — |
| **Quota** | the max number of vCPUs a subscription may run per region and VM family | your laptop's cores |

### 📚 Concept: what it costs (West Europe, pay-as-you-go prices looked up on 5 Dec 2026)

| Item | Price | 30 days, 24/7 |
|---|---|---|
| 2 × `Standard_B2s` node VMs | $0.048/h each | ≈ $69 |
| 2 × 32 GB managed OS disks | small | ≈ $5–10 |
| PostgreSQL `B_Standard_B1ms` + 32 GB | $0.0199/h + storage | ≈ $18 |
| ACR Basic | $0.1666/day | ≈ $5 |
| Static public IP (Standard) | $0.005/h | ≈ $3.60 |
| Load Balancer (Standard, made by AKS) | ⚠️ not verified | a few $ |
| AKS control plane (Free tier), Key Vault (a few reads), VNet, private DNS, Storage Account (KBs) | ~$0 | < $2 |
| **Total** | | **≈ $110–125**, inside the $200 trial credit |

**Pausing** (Step 8.8: stop AKS + stop the DB) removes the two biggest lines while you don't use them.

### 🛠️ Tools
| Tool | Why |
|---|---|
| **Azure CLI** (`az`) | log in, check quota, import images, get kubectl credentials |
| **Terraform** 1.17 + `azurerm` 5.15.0 | everything in Azure |
| `kubectl`, Argo CD, Helm chart | as before, pointed at AKS |

---

## Step 8.2: Code first, account later (✅ done)

### 🎯 Objective
Write all of Phase 8 **before** having an Azure account, and prove it is correct without spending a cent, so the
30 trial days go to *running* things, not to fixing typos.

### ❓ Why this order?
The trial clock starts at sign-up. Debugging a Terraform schema error costs nothing offline but eats trial days
online. Offline we can check: syntax, provider schema (every argument name and type), formatting, best
practices (tflint), security misconfigurations (Trivy), the chart for every environment (helm lint +
kubeconform), the GitOps files (kubeconform). What we can **not** check offline: names already taken in Azure,
quota, how Azure behaves (timings, propagation delays). Those are listed as 🔮 in the next steps.

### 📚 Concept: why 3 layers on Azure (and 2 on kind)

```
layer 0  bootstrap   Storage Account for state  ──── its own state: a LOCAL file (chicken and egg)
layer 1  infra       Azure resources            ──── state in that Storage Account, key infra.tfstate
layer 2  platform    things INSIDE Kubernetes   ──── state in that Storage Account, key platform.tfstate
```

- **Remote state** (layers 1 and 2): the state file lives in Azure, not in one laptop folder. Versioned (an
  overwritten state can be restored), locked while someone runs `apply` (Azure blob lease), and readable only
  with an Entra ID login: `shared_access_key_enabled = false` switches off the storage keys completely.
- **Layer 0 can't store its state in a Storage Account that doesn't exist yet**, so it keeps a local file. It
  holds 4 resources and changes once in the project's life.
- **Layer 1 vs layer 2**: same reason as Phase 4 (Step 4.3): the kubernetes/helm providers need a cluster that
  already exists when Terraform plans.
- **Partial backend configuration**: `versions.tf` only says `backend "azurerm" { key = "infra.tfstate" }`. The
  Storage Account's name comes from a file at `init` time (`-backend-config=../backend.hcl`), written by layer
  0's output. So the repo doesn't hard-code where *your* state lives.

### ⌨️ Commands (how the code was checked)

```bash
bash scripts/ci-local.sh terraform   # fmt, validate (5 root modules), tflint, Trivy
bash scripts/ci-local.sh helm        # helm lint + kubeconform for dev, prod, k3s, dev+aks-dev, prod+aks-prod; gitops/
```

The lock files (`.terraform.lock.hcl`) of the 3 Azure layers hold the provider checksums for Linux, Windows and
both Macs (`terraform providers lock -platform=…`), so CI's `-lockfile=readonly` passes everywhere.

### 📤 Output (real)

```
terraform/local/cluster: Success! The configuration is valid.
terraform/local/platform: Success! The configuration is valid.
terraform/azure/bootstrap: Success! The configuration is valid.
terraform/azure/infra: Success! The configuration is valid.
terraform/azure/platform: Success! The configuration is valid.
...
Terraform checks passed locally.

values dev: Summary: 13 resources found parsing stdin - Valid: 13, Invalid: 0, Errors: 0, Skipped: 0
values prod: Summary: 12 resources found parsing stdin - Valid: 12, Invalid: 0, Errors: 0, Skipped: 0
values k3s: Summary: 10 resources found parsing stdin - Valid: 10, Invalid: 0, Errors: 0, Skipped: 0
values dev+aks-dev: Summary: 9 resources found parsing stdin - Valid: 9, Invalid: 0, Errors: 0, Skipped: 0
values prod+aks-prod: Summary: 10 resources found parsing stdin - Valid: 10, Invalid: 0, Errors: 0, Skipped: 0
gitops: Summary: 17 resources found in 17 files - Valid: 17, Invalid: 0, Errors: 0, Skipped: 0
Helm checks passed locally.
```

`Skipped: 0` matters: the new kinds `ExternalSecret` and `ClusterSecretStore` were really checked against their
schemas (community CRD catalog), not skipped.

### ⚠️ Real problem #1: azurerm 5.x renamed arguments that every tutorial still uses

The first `terraform validate` of layer 1:

```
Error: Insufficient node_provisioning_profile blocks
  on aks.tf line 6, in resource "azurerm_kubernetes_cluster" "main":
At least 1 "node_provisioning_profile" blocks are required.

Error: Unsupported argument
  on identities.tf line 45, in resource "azurerm_federated_identity_credential" "github_ci_main":
An argument named "parent_id" is not expected here.

Error: Unsupported argument
  on main.tf line 62, in resource "azurerm_private_dns_zone_virtual_network_link" "db":
An argument named "resource_group_name" is not expected here.
```

**Cause:** a major provider version (5.x) changes schemas. Examples on the internet (and my first draft) were
written for 3.x/4.x.

**How it was found and fixed:** not by guessing. Terraform prints the exact schema of every resource of the
pinned provider:

```bash
terraform providers schema -json > schema.json      # needs an initialised folder WITHOUT a remote backend
# then look at one resource, e.g. with python/jq: .provider_schemas[…azurerm].resource_schemas.azurerm_federated_identity_credential
```

| Resource | 4.x (old) | 5.15.0 (now) |
|---|---|---|
| `azurerm_federated_identity_credential` | `parent_id`, `resource_group_name` | `user_assigned_identity_id` |
| `azurerm_private_dns_zone_virtual_network_link` | `resource_group_name` + `private_dns_zone_name` | `private_dns_zone_id` |
| `azurerm_kubernetes_cluster` | (optional) | `node_provisioning_profile { mode = "Manual" }` **required** |

> 💡 `terraform providers schema` refused to run in `infra/` ("Backend initialization required"): it needs the
> backend initialised, and we have no Azure yet. Workaround: a throwaway folder with only a
> `required_providers` block (same pins), `terraform init` there, dump the schema.

### ⚠️ Real problem #2: Trivy found 3 CRITICAL misconfigurations

```
AZU-0012 (CRITICAL): No network rules defined and default action allows access.      bootstrap/main.tf
AZU-0041 (CRITICAL): Cluster does not limit API access to specific IP addresses.      infra/aks.tf
AZU-0013 (CRITICAL): Vault network ACL does not block access by default.              infra/keyvault.tf
```

All three say the same: "reachable from any IP address". **Decision:** accepted for a lab, each with a written
reason **right above the resource** and a `#trivy:ignore:<ID>` line, so the exception is visible in code review
and a new finding still fails CI:

| Finding | Why acceptable here | Production fix |
|---|---|---|
| State storage reachable from any IP | still needs an Entra ID login + a role; shared keys are off | network rules or a private endpoint |
| AKS API from any IP | still needs a certificate/token; only you call it, from a home IP that changes | `authorized_ip_ranges`, or a private cluster |
| Key Vault from any IP | still needs a login + "Secrets User"; locking it would need AKS's outbound IP in a list | private endpoint in the VNet |

> 🎓 An ignore without a reason is a hidden risk. An ignore *with* the reason and the production fix next to it
> is a documented decision.

### ⚠️ Real problem #3: `terraform fmt` and `tflint` complaints

- `fmt -check` failed on `identities.tf`: after renaming `parent_id` to the longer `user_assigned_identity_id`, the
  `=` signs of the other lines were no longer aligned. `terraform fmt -recursive terraform` fixed it.
- `tflint`: `variable "suffix" is declared but not used` in layer 2 (it only needs `name` to find resources).
  Removed: an unused input lies to the reader ("changing this does something").

### ⚠️ Real problem #4: provider downloads for 4 platforms take 10+ minutes

`terraform providers lock` for 4 platforms downloads the azurerm provider (~100 MB) **4 times**. On the laptop it
took over 10 minutes per layer, so it ran in the background. Only needed when a provider version changes.

### ⚠️ Real problem #5: things the code could only get right by reading the docs

Found by thinking through sprint day, not by a tool. Each is a comment in the code:
- **GitHub OIDC + `environment:`** — a job with `environment: dev` gets a token with subject `…:environment:dev`,
  not `…:ref:refs/heads/main`: Entra ID would refuse it. So `acr-import` has no `environment:` (Step 8.7).
- **A public Gateway sends requests wherever the Host header says.** On kind only you reach 127.0.0.1:8090; on
  AKS `curl -H 'Host: prometheus.localhost' http://<public ip>` would open Prometheus (no login) to the whole
  internet. So on AKS: no HTTPRoutes for Prometheus/Alertmanager/Grafana/Argo CD, and dev not public (Step 8.6).
- **PDB `minAvailable: 2` with 2 pods blocks every node upgrade.** kind's prod values (3–10 pods, PDB 2) were
  scaled down for 2 small nodes: 2–4 pods, PDB 1.

### ✅ Verify
```bash
bash scripts/ci-local.sh terraform && bash scripts/ci-local.sh helm   # both end with "passed locally"
```

---

## Step 8.3: 👤 Sign-up day + layer 0 (state)

### 🎯 Objective
Have an Azure subscription, a working `az` login in WSL, enough quota, and the Storage Account for Terraform state.

### 👤 1. Sign up for the free trial (you, in the browser)
1. Go to <https://azure.microsoft.com/free> → **Try Azure for free** / **Start free**.
2. Sign in with (or create) a Microsoft account. Identity check: phone number + a credit card. The card is only a
   check: the trial **can't charge it** unless you upgrade to pay-as-you-go yourself.
3. You get **$200 credit for 30 days**. When the credit or the 30 days run out, resources are stopped (and later
   deleted) unless you upgrade.
4. Write down the day: **sprint end = sign-up day + 30**. Plan Step 8.8 (destroy) before that.

> ⚠️ Fill in card and phone yourself. Never paste them into a chat, a file or a terminal.

### ⌨️ 2. Azure CLI in WSL + login

```bash
# Microsoft's install script for Ubuntu/Debian (adds their apt repository, installs azure-cli)
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
az version

az login --use-device-code          # prints a code; open the URL in Windows' browser, paste it, sign in
az account show -o table            # the subscription "Azure subscription 1" (or similar), state Enabled
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)   # Terraform's azurerm provider reads this
echo 'export ARM_SUBSCRIPTION_ID='"$ARM_SUBSCRIPTION_ID" >> ~/.bashrc   # survives new terminals
```

`az login` is also how Terraform logs in: the azurerm provider uses the Azure CLI's token. No key file.

### ⌨️ 3. Register the resource providers (once per subscription)

```bash
for ns in Microsoft.ContainerService Microsoft.ContainerRegistry Microsoft.KeyVault \
          Microsoft.DBforPostgreSQL Microsoft.Network Microsoft.Storage Microsoft.ManagedIdentity \
          Microsoft.Compute Microsoft.Consumption; do
  az provider register --namespace "$ns"
done
az provider list --query "[?registrationState!='Registered' && contains('$ns', namespace)]" -o table   # repeat until empty (1–5 min)
```

### ⌨️ 4. Check the quota (vCPUs per region and VM family)

```bash
az vm list-usage --location westeurope -o table | grep -Ei 'Total Regional vCPUs|Standard BS Family'
```

We need **4 vCPUs** of the B-series (`Standard BS Family`) for 2 × B2s, and **6** for a moment during node
upgrades (`max_surge = 1` adds a 3rd node temporarily). Research said trial subscriptions get 30 regional vCPUs
in West Europe, but quotas can't be raised on a trial, so **check**. Too low? Set `node_count = 1` (2 vCPU + 1
surge) in `my.tfvars`.

### ⌨️ 5. Are our globally unique names free?

```bash
az storage account check-name --name stdevopslabtfvf8a2 -o table      # NameAvailable: True
az acr check-name --name acrdevopslabvf8a2 -o table                    # NameAvailable: True
az keyvault list-deleted -o table                                      # no soft-deleted kv-devopslab-vf8a2
```

Taken? Pick another 4–6 character suffix, then change it everywhere: `variable "suffix"` default in
`terraform/azure/bootstrap/variables.tf` and `infra/variables.tf`, and `grep -rn vf8a2 helm gitops` (the values
files and the ClusterSecretStore hold the full names, because Argo CD can't read Terraform outputs).

### 📄 [`terraform/azure/bootstrap/main.tf`](../terraform/azure/bootstrap/main.tf): the state's home
- **Storage Account** `stdevopslabtfvf8a2`: `Standard_LRS`, TLS 1.2, HTTPS only, **no shared keys**, nothing public,
  **blob versioning** + 7 days of soft delete for blobs and containers (an overwritten or deleted state can be
  restored).
- **Container** `tfstate`: private.
- **Role** `Storage Blob Data Contributor` for **you** on that account: without keys, your Entra ID login must have
  a data role to read/write the state blobs.
- Output `backend_config`: the text of `backend.hcl` (resource group, account, container, `use_azuread_auth = true`).

### ⌨️ 6. Apply layer 0 and write `backend.hcl`

```bash
terraform -chdir=terraform/azure/bootstrap init
terraform -chdir=terraform/azure/bootstrap plan -out=tfplan      # read it: 4 to add
terraform -chdir=terraform/azure/bootstrap apply tfplan
terraform -chdir=terraform/azure/bootstrap output -raw backend_config > terraform/azure/backend.hcl
cat terraform/azure/backend.hcl     # git-ignored: says where YOUR state lives
```

### 📤 Output (🔮 expected)
```
Plan: 4 to add, 0 to change, 0 to destroy.
...
Apply complete! Resources: 4 added, 0 changed, 0 destroyed.
```

> ⚠️ Layer 0's own state is `terraform/azure/bootstrap/terraform.tfstate` on your laptop (git-ignored). Keep it until
> the end of the sprint: you need it to destroy layer 0 (Step 8.8).

### ✅ Verify
```bash
az storage container list --account-name stdevopslabtfvf8a2 --auth-mode login -o table   # tfstate
```

---

## Step 8.4: Layer 1: network, AKS, ACR, Key Vault, database, budget

### 🎯 Objective
Create every Azure resource of the app in one `apply`, with the state stored in Azure.

### 📄 [`main.tf`](../terraform/azure/infra/main.tf): resource group + network
- `rg-devopslab`; VNet `vnet-devopslab` **10.10.0.0/16** (chosen not to overlap kind's 10.244/10.96 ranges or a
  home network).
- `snet-aks` **10.10.0.0/22** (1 024 addresses): with CNI **overlay** only *nodes* take VNet IPs, pods use
  10.244.0.0/16. Room for many nodes.
- `snet-db` **10.10.8.0/24**, **delegated** to `Microsoft.DBforPostgreSQL/flexibleServers`: only Flexible Servers
  may live there (Azure manages it).
- Private DNS zone `devopslab.private.postgres.database.azure.com` + link to the VNet: inside the VNet the DB's name
  resolves to its private IP.

### 📄 [`aks.tf`](../terraform/azure/infra/aks.tf): the cluster
| Setting | Value | Why |
|---|---|---|
| `sku_tier` | `Free` | no uptime SLA, control plane free |
| `kubernetes_version` | `1.36` + `automatic_upgrade_channel = "patch"` | patches automatic, minor upgrades deliberate (`ignore_changes` so auto-patches don't show as drift) |
| `node_os_upgrade_channel` | `NodeImage` | node OS security updates via new node images |
| `oidc_issuer_enabled` + `workload_identity_enabled` | `true` | pods can log in to Azure without secrets (ESO) |
| `local_account_disabled` | `false` | lab: certificate login for Terraform/kubectl. Production: Entra ID only |
| `default_node_pool` | 2 × `Standard_B2s`, 32 GB managed OS disk, `max_surge = 1` | small and cheap; default disk is 128 GB |
| `node_provisioning_profile` | `Manual` | we size the pool; `Auto` = Node Auto Provisioning |
| `network_profile` | `azure` + `overlay` + `cilium` (policy and data plane), pods 10.244.0.0/16, services 10.0.0.0/16 | modern default; NetworkPolicy works |
| identity | `SystemAssigned` | AKS's own identity |
| **Network Contributor** for that identity | on the VNet and on `rg-devopslab` | AKS must join nodes to our subnet and attach the load balancer to **our** public IP (which lives in our group, not in `MC_…`) |
| `azurerm_public_ip.gateway` | Static, Standard, DNS label `taskapi-vf8a2` | fixed address + free name `taskapi-vf8a2.westeurope.cloudapp.azure.com`, survives re-creating the Gateway |

### 📄 [`registry.tf`](../terraform/azure/infra/registry.tf), [`keyvault.tf`](../terraform/azure/infra/keyvault.tf), [`database.tf`](../terraform/azure/infra/database.tf)
- **ACR** `acrdevopslabvf8a2`, Basic, **admin user off**. The nodes' *kubelet identity* gets **AcrPull**: that's what
  "attaching a registry" means; no `imagePullSecrets` anywhere.
- **Key Vault** `kv-devopslab-vf8a2`: **RBAC mode** (roles, not access policies), soft delete 7 days, purge
  protection **off** (so the lab can be cleaned up completely; production: on). You get *Secrets Officer* (to
  write the password); the secret `taskapi-db-password` = a `random_password` (32 chars).
- **PostgreSQL Flexible Server** `psql-devopslab-vf8a2`: version 17 (same as `postgres:17-alpine` on kind),
  `B_Standard_B1ms`, 32 GB, 7 days of backups, **no public access**, IP in `snet-db`, name in the private DNS zone.
  Two databases: `taskapi_dev`, `taskapi_prod`. The app logs in as the admin user `taskapi` (lab simplification,
  written in the file; production: one non-admin role per environment).

### 📄 [`identities.tf`](../terraform/azure/infra/identities.tf): two logins without a secret

```
id-devopslab-external-secrets                       id-devopslab-github-ci
  federated credential:                               federated credential:
    issuer  = AKS's OIDC issuer URL                     issuer  = https://token.actions.githubusercontent.com
    subject = system:serviceaccount:                    subject = repo:valinfernanda/devops-project:ref:refs/heads/main
              external-secrets:external-secrets
  role: Key Vault Secrets User (this vault)           role: AcrPush (this registry)
```

How a login works (ESO; GitHub is the same with GitHub as issuer):
1. Kubernetes gives ESO's service account a signed token (OIDC), subject `system:serviceaccount:external-secrets:external-secrets`.
2. ESO sends it to Entra ID: "I am client id `<id-devopslab-external-secrets>`, here's my proof".
3. Entra ID checks the signature against AKS's public OIDC issuer and the subject against the federated
   credential → returns an Azure token, valid ~1 hour.
4. ESO reads the secret from Key Vault with it. The role allows **reading secret values in this vault**, nothing else.

A pull request or a fork can't get the CI identity: its token's subject is `…:pull_request` or another repo.

### 📄 [`budget.tf`](../terraform/azure/infra/budget.tf)
Monthly budget of **$150** on the subscription: e-mail at 50 % and 80 % **actual** spending and at 100 %
**forecast**. `budget_emails` has **no default**: your address goes into the git-ignored `my.tfvars`, never into
Git. Cost data reaches Azure with a delay of up to ~24 h: the budget is a safety net, not a live meter.

### ⌨️ Commands

```bash
cp terraform/azure/infra/example.tfvars terraform/azure/infra/my.tfvars
nano terraform/azure/infra/my.tfvars                       # budget_emails = ["<your address>"]

terraform -chdir=terraform/azure/infra init -backend-config=../backend.hcl
terraform -chdir=terraform/azure/infra plan -var-file=my.tfvars -out=tfplan   # read it
terraform -chdir=terraform/azure/infra apply tfplan        # 🔮 ~10–20 min (AKS and PostgreSQL are the slow ones)
terraform -chdir=terraform/azure/infra output
```

### 📤 Output (🔮 expected shape)
```
acr_login_server = "acrdevopslabvf8a2.azurecr.io"
aks_name = "aks-devopslab"
app_url = "http://taskapi-vf8a2.westeurope.cloudapp.azure.com"
db_host = "psql-devopslab-vf8a2.postgres.database.azure.com"
github_ci = { AZURE_CLIENT_ID = "…", AZURE_SUBSCRIPTION_ID = "…", AZURE_TENANT_ID = "…", ACR_NAME = "acrdevopslabvf8a2" }
key_vault_uri = "https://kv-devopslab-vf8a2.vault.azure.net/"
...
```

> 💡 `db_host` ends in `.postgres.database.azure.com`, not `.private.…`: Azure adds a CNAME to the private zone,
> so inside the VNet it resolves to the private IP. That's the name in `values-aks-*.yaml`.

### ⌨️ One-time: copy the images that dev and prod run today into ACR

CI only imports **new** images (Step 8.7). The tags already in `values-dev.yaml` / `values-prod.yaml` must be copied once:

```bash
for f in dev prod; do
  tag=$(awk '/^  tag:/{print $2; exit}' helm/taskapi/values-$f.yaml)
  az acr import --name acrdevopslabvf8a2 --source ghcr.io/valinfernanda/taskapi:$tag --image taskapi:$tag --force
done
az acr repository show-tags --name acrdevopslabvf8a2 --repository taskapi -o table
```

### ✅ Verify
```bash
az resource list -g rg-devopslab -o table             # AKS, ACR, KV, PostgreSQL, VNet, IP, identities…
az aks show -g rg-devopslab -n aks-devopslab --query "{state:provisioningState, k8s:currentKubernetesVersion, oidc:oidcIssuerProfile.issuerUrl}" -o json
az keyvault secret show --vault-name kv-devopslab-vf8a2 -n taskapi-db-password --query "{name:name, type:contentType}" -o table   # NOT the value
```

---

## Step 8.5: Layer 2: the same platform module on AKS

### 🎯 Objective
Install Envoy Gateway, the Gateway (on our static IP), Argo CD and the root Application on AKS, with the **same
module** as kind.

### 📄 [`terraform/azure/platform/main.tf`](../terraform/azure/platform/main.tf): what differs from kind

| Setting | kind (`terraform/local/platform`) | AKS (`terraform/azure/platform`) |
|---|---|---|
| Login | certificates from the cluster layer's local state | `data "azurerm_kubernetes_cluster"` → its admin certificate |
| Gateway Service | `NodePort` 30080 | `LoadBalancer` + 3 annotations (below) |
| metrics-server | installed by the module | `install_metrics_server = false` (part of AKS) |
| Argo CD UI | HTTPRoute `argocd.localhost` | `argocd_hostname = null` → port-forward only |
| GitOps folder | `gitops/apps` | `gitops/aks/apps` |
| Extra | — | namespace `external-secrets` + service account with the Azure identity's client/tenant id |

The 3 annotations (new module variable `gateway_service_annotations`, passed into the `platform-gateway` chart
and from there into Envoy Gateway's `EnvoyProxy` → the proxy's Service):

```hcl
"service.beta.kubernetes.io/azure-pip-name"                      = "pip-devopslab-gateway"  # use OUR static IP
"service.beta.kubernetes.io/azure-load-balancer-resource-group" = "rg-devopslab"            # …which lives here
"service.beta.kubernetes.io/port_80_health-probe_protocol"      = "Tcp"                     # see below
```

Why the health probe line: Azure's load balancer probes every node before sending traffic. Envoy answers `/` with
**404** (no route for it), so an HTTP probe would mark every node unhealthy and the site would be down. A TCP
probe only checks "port open". 🔮 To confirm on sprint day.

Why Terraform makes ESO's service account (and not the ESO chart): its annotation holds the identity's **client
id**, which only exists after layer 1's apply. Terraform knows it; Git doesn't.

### ⌨️ Commands

```bash
terraform -chdir=terraform/azure/platform init -backend-config=../backend.hcl
terraform -chdir=terraform/azure/platform plan -out=tfplan
terraform -chdir=terraform/azure/platform apply tfplan     # 🔮 ~5–10 min

az aks get-credentials -g rg-devopslab -n aks-devopslab --admin   # adds context "aks-devopslab-admin" to ~/.kube/config
kubectl config get-contexts                                        # kind-devops-lab AND aks-devopslab-admin
kubectl config use-context aks-devopslab-admin
kubectl get nodes -o wide
kubectl -n envoy-gateway-system get svc                            # EXTERNAL-IP = the static IP
```

> ⚠️ **Two clusters in one kubeconfig.** From now on, check `kubectl config current-context` before every command
> that changes something. A `kubectl delete` meant for kind would hit Azure, or the other way round.

### ✅ Verify
```bash
kubectl -n argocd get applications          # root + the Applications from gitops/aks/apps appear
az network public-ip show -g rg-devopslab -n pip-devopslab-gateway --query "{ip:ipAddress, fqdn:dnsSettings.fqdn, usedBy:ipConfiguration.id}" -o json
```

---

## Step 8.6: GitOps on AKS (what Argo CD installs)

### 🎯 Objective
The app runs on AKS with the managed database and the password from Key Vault, reachable at its public name.

### 📄 Why a second folder `gitops/aks/apps`?
The root Application of each cluster reads **one** folder. kind keeps `gitops/apps` unchanged; AKS reads
`gitops/aks/apps`. The two folders share the chart and the env values files; the AKS copies differ only where
AKS differs (each file's header says how). One repo, two clusters, each with its own list of what runs there.

| Application (wave) | What | Notes |
|---|---|---|
| `platform`, `taskapi` projects (-1) | the fences | `platform` also allows the ESO chart repo, namespace `external-secrets`, kind `ClusterSecretStore` |
| `external-secrets` (0) | ESO chart 2.15.0 | `serviceAccount.create: false`: uses Terraform's service account |
| `secret-store` (1) | [`gitops/aks/secret-store/`](../gitops/aks/secret-store/cluster-secret-store.yaml) | `SkipDryRunOnMissingResource`: its kind appears only once ESO's CRDs exist |
| `kube-prometheus-stack` (0), `loki` (0), `alloy` (1) | monitoring | kps gets a 2nd values file: **no HTTPRoutes** (public Gateway!) |
| `taskapi-dev`, `taskapi-prod` | the app | `values-<env>.yaml` **then** `values-aks-<env>.yaml` |

### 📄 [`cluster-secret-store.yaml`](../gitops/aks/secret-store/cluster-secret-store.yaml)
```yaml
spec:
  provider:
    azurekv:
      authType: WorkloadIdentity
      vaultUrl: https://kv-devopslab-vf8a2.vault.azure.net
      serviceAccountRef: { name: external-secrets, namespace: external-secrets }
  conditions:
    - namespaces: [taskapi-dev, taskapi-prod]   # only these namespaces may read through this store
```

### 📄 The chart, 0.4.0: [`templates/externalsecret.yaml`](../helm/taskapi/templates/externalsecret.yaml)
With `database.externalSecret.enabled: true` the chart renders an **ExternalSecret** instead of the random-password
Secret:

```yaml
kind: ExternalSecret
metadata: { name: taskapi-db }
spec:
  secretStoreRef: { kind: ClusterSecretStore, name: azure-keyvault }
  target: { name: taskapi-db }           # same Secret name + key as before → Deployment unchanged
  data:
    - secretKey: password
      remoteRef: { key: taskapi-db-password }
```

What this removes: the `lookup` trick and the `ignoreDifferences` on the Secret (Phase 6, Step 6.4; the cause of
Phase 7's real problem #12). Git holds the **order**, never the value, and the order is the same on every render.

### 📄 [`values-aks-dev.yaml`](../helm/taskapi/values-aks-dev.yaml) / [`values-aks-prod.yaml`](../helm/taskapi/values-aks-prod.yaml)
| Key | dev | prod |
|---|---|---|
| `image.repository` | `acrdevopslabvf8a2.azurecr.io/taskapi` | same |
| `image.tag` | **not here**: still from `values-dev.yaml` (CI edits it) | still from `values-prod.yaml` (promotion PR) |
| `postgres.enabled` | `false` | `false` |
| `database.externalHost` / `name` | `psql-devopslab-vf8a2…` / `taskapi_dev` | same host / `taskapi_prod` |
| `database.externalSecret.enabled` | `true` | `true` |
| `httpRoute` | **off** (not public) | `taskapi-vf8a2.westeurope.cloudapp.azure.com` |
| replicas / PDB | 1 | HPA 2–4, PDB `minAvailable: 1` |

### ⌨️ Commands (🔮 sprint day)

```bash
kubectl -n argocd get applications -w           # wait: all Synced / Healthy (first time ~5–10 min)
kubectl -n taskapi-prod get externalsecret,secret,pods
curl -s http://taskapi-vf8a2.westeurope.cloudapp.azure.com/health

# The UIs (not public on AKS):
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
kubectl -n argocd port-forward svc/argocd-server 8080:80              # http://localhost:8080 (admin)
kubectl -n monitoring port-forward svc/kps-grafana 3000:80            # http://localhost:3000 (Step 7.6 password command)
kubectl -n taskapi-dev port-forward svc/taskapi 8000:80               # dev: http://localhost:8000/health
```

### ✅ Verify
```bash
kubectl -n taskapi-prod get externalsecret taskapi-db   # STATUS SecretSynced, READY True
curl -s -X POST http://taskapi-vf8a2.westeurope.cloudapp.azure.com/tasks -H 'content-type: application/json' -d '{"title":"hello from AKS"}'
curl -s http://taskapi-vf8a2.westeurope.cloudapp.azure.com/tasks      # the task, stored in Azure PostgreSQL
```

---

## Step 8.7: 👤 CI: copy every new image into ACR

### 🎯 Objective
After every merge, the new image is in ACR **before** dev's tag changes in Git, so AKS never tries to pull an
image that isn't there.

### 📄 [`ci.yml`](../.github/workflows/ci.yml), job `acr-import`
```
build ──> acr-import (only if vars.ACR_NAME is set) ──> deploy-dev (bump values-dev.yaml)
```
1. `permissions: id-token: write` lets the job ask GitHub for an OIDC token (audience `api://AzureADTokenExchange`).
2. `az login --service-principal --username $AZURE_CLIENT_ID --tenant $AZURE_TENANT_ID --federated-token $token`:
   Entra ID checks the token against the federated credential of `id-devopslab-github-ci`.
3. `az acr import --source ghcr.io/valinfernanda/taskapi:sha-xxxxxxx --image taskapi:sha-xxxxxxx`: Azure copies
   the image **server-side** (no docker pull/push on the runner).

No Azure secret is stored in GitHub. No third-party action either: the Azure CLI is preinstalled on GitHub's
Ubuntu runners, and the OIDC token is one `curl`.

`deploy-dev` now has `needs: [build, acr-import]` with a condition "acr-import succeeded **or was skipped**":
without Azure set up (now, and after the trial) everything works exactly as in Phase 6.

### 👤 Your steps (GitHub web UI), after Step 8.4
1. `terraform -chdir=terraform/azure/infra output github_ci` → 4 values.
2. GitHub → your repo → **Settings** → **Secrets and variables** → **Actions** → tab **Variables** → **New repository
   variable**, 4 times: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `ACR_NAME`.
   (Variables, not secrets: none of them is secret; ids are useless without a valid token.)
3. Merge any PR → Actions → the run shows **Copy image to Azure registry (ACR import)** ✅ before **Deploy to dev**.

> ⚠️ Don't add `environment:` to this job: the token's subject would become `repo:…:environment:dev` and Entra ID
> answers `AADSTS700213: No matching federated identity record found`.

After the trial: delete the variable `ACR_NAME` → the job is skipped again.

---

## Step 8.8: 👤 Costs, pause, clean up

### 🎯 Objective
Stay inside $200, and leave nothing behind after 30 days.

### ⌨️ Check spending
```bash
az consumption usage list --start-date $(date +%Y-%m-01) --end-date $(date +%F) \
  --query "[].{item:instanceName, cost:pretaxCost}" -o table | sort -k2 -n | tail   # delayed up to ~24 h
```
Or Azure Portal → **Cost Management** → **Cost analysis** (group by resource).

### ⌨️ Pause (evenings, weekends)
```bash
az aks stop  -g rg-devopslab -n aks-devopslab                          # node VMs deallocated: no VM cost
az postgres flexible-server stop -g rg-devopslab -n psql-devopslab-vf8a2   # compute stopped (storage still billed)
# resume
az postgres flexible-server start -g rg-devopslab -n psql-devopslab-vf8a2
az aks start -g rg-devopslab -n aks-devopslab                          # 🔮 ~5 min; pods come back by themselves
```
> ⚠️ A stopped Flexible Server **starts again automatically after 7 days** (Azure applies maintenance). The public
> IP, ACR, disks and Key Vault keep costing a little while paused.

### ⌨️ Destroy at the end (reverse order: 2 → 1 → 0)
```bash
terraform -chdir=terraform/azure/platform destroy     # first: removes the LoadBalancer Service → frees the public IP
terraform -chdir=terraform/azure/infra destroy -var-file=my.tfvars   # 🔮 ~10–15 min; Key Vault is purged (providers.tf)
terraform -chdir=terraform/azure/bootstrap destroy    # last: the state of 1 and 2 lives here
az group list -o table                                 # nothing left with "devopslab" (MC_… goes with AKS)
kubectl config delete-context aks-devopslab-admin
```
Then delete the GitHub variable `ACR_NAME` (Step 8.7).

---

## 🧯 Troubleshooting (Phase 8, 🔮 expected problems)

| Symptom | Check | Likely cause / fix |
|---|---|---|
| `StorageAccountAlreadyTaken` / `already in use` | `az … check-name` (Step 8.3) | name taken: new suffix everywhere |
| `QuotaExceeded` / `OperationNotAllowed … quota` | `az vm list-usage` | `node_count = 1`, or another VM size from `example.tfvars` |
| `SkuNotAvailable` for `Standard_B2s` | `az vm list-skus -l westeurope --size Standard_B2s -o table` | region has no capacity: `node_vm_size` from `example.tfvars` |
| 403 writing the Key Vault secret on the first apply | — | the role assignment needs a few minutes to apply: run `apply` again |
| `terraform init` → 403 on the state | `az login` as the same user as layer 0? | role on the Storage Account still propagating (minutes), or wrong account |
| Gateway Service `EXTERNAL-IP <pending>` | `kubectl -n envoy-gateway-system describe svc` (events) | missing Network Contributor on `rg-devopslab`, or wrong annotation |
| Site times out, IP assigned | Azure Portal → load balancer → Insights/health probes | health probe failing (the `Tcp` annotation) |
| Pods `ImagePullBackOff` | `kubectl describe pod` | tag not in ACR (one-time import, Step 8.4), or AcrPull still propagating |
| `taskapi` sync fails: `ExternalSecret … no matches for kind` | `kubectl get crd externalsecrets.external-secrets.io` | ESO not installed yet; Argo CD retries 5 × — or Sync again in the UI |
| ExternalSecret `SecretSyncedError` | `kubectl describe externalsecret taskapi-db` | `AADSTS70021/700213`: subject mismatch (namespace/SA name); 403: role not yet active |
| API logs `could not translate host name` | `kubectl run -it --rm dns --image=busybox -- nslookup psql-devopslab-vf8a2.postgres.database.azure.com` | private DNS zone link missing |
| Migrate Job: `password authentication failed` | — | the database was created with another password: same Key Vault secret? |
| CI `acr-import`: `AADSTS700213` | the job has `environment:`? branch ≠ main? | subject must be `repo:valinfernanda/devops-project:ref:refs/heads/main` |

---

## ✅ Phase 8 summary (8a)

**What you have now**
- **3 Terraform layers** for Azure, validated against azurerm 5.15.0: remote state with no storage keys; VNet with
  a delegated DB subnet and private DNS; AKS (Free tier, CNI overlay + Cilium, workload identity, auto patches);
  ACR; Key Vault (RBAC); PostgreSQL Flexible Server (private only); 2 secret-less identities; a budget.
- The **same platform module** as kind, with one new input (Service annotations): Envoy Gateway on a static public IP
  with a free DNS name.
- Chart **0.4.0**: the DB password from Key Vault through **External Secrets Operator** (no `lookup`, no
  `ignoreDifferences`).
- **`gitops/aks/`**: a second root folder for the second cluster, with security differences (dev and all UIs not public).
- **CI**: every layer and every AKS values combination checked on each PR; a secret-less `acr-import` job ready to
  switch on with 4 repository variables.

**Concepts you met**
tenant · subscription · resource group · region · resource provider · Entra ID · managed identity (system/user
assigned) · role assignment, scope, RBAC · OIDC token, issuer, subject, audience · federated credential ·
workload identity · AKS tiers, upgrade channels, node pools, surge · CNI overlay, Cilium · Network Contributor ·
ACR, AcrPull/AcrPush, `az acr import` · Key Vault RBAC, soft delete, purge protection · External Secrets Operator,
ExternalSecret, ClusterSecretStore · Flexible Server, delegated subnet, private DNS zone · static public IP, DNS
label, load balancer health probe · remote state, blob versioning, state locking, partial backend configuration ·
budget, quota · `terraform providers schema` / `providers lock` · documented Trivy ignores

**Real problems we found and fixed (offline)**
1. **azurerm 5.x schema changes** (3 resources), solved by reading the provider's own schema (Step 8.2).
2. **3 CRITICAL Trivy findings**: accepted with written reasons and production fixes (Step 8.2).
3. **fmt + tflint**: alignment after a rename; an unused variable removed (Step 8.2).
4. **Slow 4-platform lock files**: run in the background (Step 8.2).
5. **Design issues found by reading, not by tools**: OIDC subject vs `environment:`, a public Gateway exposing
   internal UIs by Host header, a PDB that would block upgrades (Step 8.2).

**Redo-it-yourself checklist** (without looking at the steps)
1. Draw tenant → subscription → resource groups → resources for this project, including the `MC_…` group.
2. Explain why layer 0 has a local state, and what `-backend-config=../backend.hcl` does.
3. Explain the ESO login in 4 steps (token → Entra ID → Azure token → Key Vault). What stops `taskapi-dev`'s
   neighbour namespace from reading the prod password? (2 answers: the store's `conditions`, the AppProject.)
4. Why does `acr-import` have no `environment:`? What would its token's subject be in a pull request?
5. Name the 6 lines that differ between `terraform/local/platform` and `terraform/azure/platform`.
6. Why is dev not public on AKS, and why are there no Grafana/Prometheus routes?
7. Find the schema of `azurerm_key_vault` in 5.15.0 without the internet docs.
8. Break the chart on purpose (a typo in `values-aks-prod.yaml`), run `bash scripts/ci-local.sh helm`, read the error.
9. Estimate the 30-day cost of running 24/7, and of running only 8 h on weekdays.
10. Write the destroy order and explain why it can't be reversed.

**Next → 8b, the sprint (👤 when you're ready to start the 30 days):** Steps 8.3 → 8.7 in one sitting (≈ 1–2 h of
waiting for Azure), then use the cluster: promote an image to prod and watch it arrive at the public address, run
the Phase 7 incidents on AKS, try `az aks stop/start`. Then Step 8.8 before day 30. Every 🔮 in this guide gets
replaced by the real output, plus the real problems Azure finds.
