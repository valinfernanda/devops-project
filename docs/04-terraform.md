# Phase 4: Terraform (cluster and add-ons as code)

> 🎯 **Phase objective:** stop building the Kubernetes platform by typing commands. Describe it **as code**
> with **Terraform**: the 3-node kind cluster, Envoy Gateway, metrics-server, the app namespaces and the
> front door. Then `terraform plan` shows every change **before** it happens, `terraform apply` makes it
> happen, and the whole platform can be destroyed and rebuilt identically. It's the same workflow (and
> partly the same code) we'll use to build AKS on Azure in Phase 8.

**Status:** ✅ done and verified locally (29 Nov 2026) · 👤 still yours: open the PR, add the new CI check to the ruleset (Step 4.10)

**Legend:** ✅ done · ⏳ waiting · ⚠️ problem found · 👤 you must do this · 🧪 experiment

> New words (provider, resource, state, plan, module, lock file…) are all explained in **Step 4.1** and in the
> [glossary](glossary.md). Owner of this phase: **🛠️ DevOps / platform team**.

---

## 🧭 Programmer or DevOps? How to read this phase

This phase is **100 % DevOps**. No application code changes. Programmers *use* what it builds (a namespace to
deploy into, a Gateway to attach their route to) but rarely read Terraform.

| Step | Owner | What a programmer should know | What a DevOps engineer takes from it |
|---|---|---|---|
| 4.1 Terraform in plain words | 🛠️ DevOps | ⭐ The idea "infrastructure is code, reviewed in PRs" | Every concept: provider, resource, state, plan/apply |
| 4.2 Design: 2 layers + 1 module | 🛠️ DevOps | Which parts are "platform" (not yours to change by hand) | ⭐ Why layers, who owns what, what stays out of Terraform |
| 4.3 Pins + lock file | 🛠️ DevOps | Same idea as `requirements.txt` + its lock | `required_providers`, version constraints, `.terraform.lock.hcl` |
| 4.4 Cluster layer, file by file | 🛠️ DevOps | — | variables + validation, `dynamic` blocks, sensitive outputs |
| 4.5 init → plan → apply (cluster) | 🛠️ DevOps | — | ⭐ Reading a plan; the "already exists" + "doesn't support import" errors |
| 4.6 The platform module, file by file | 🛠️ DevOps | — | Modules, `count`/`for_each`, Helm releases from Terraform |
| 4.7 Platform layer: apply | 🛠️ DevOps | — | `terraform_remote_state`, provider config, the CRD trap |
| 4.8 Deploy the app on top | 🤝 Shared | ⭐ Your Helm release is unchanged: same chart, same values | The Terraform ↔ app pipeline boundary |
| 4.9 🧪 Experiments | 🛠️ DevOps | — | Drift, replace, import, destroy/rebuild |
| 4.10 Terraform in CI | 🛠️ DevOps | Your PR gets one more check | fmt, validate, tflint, Trivy config, ruleset |
| 4.11 State, deeper | 🛠️ DevOps | — | ⭐ What's in the state, why it's a secret, remote backends |

**Fast reading path:** 4.1 → 4.2 → 4.5 → 4.7 → 4.9 → 4.11. Come back to the "file by file" steps (4.4, 4.6)
with the files open next to the guide.

---

## Where are we now?

```mermaid
flowchart TD
    P3(["Phase 3: Kubernetes + Helm ✅<br/>(platform built with scripts/k8s-up.sh)"]) --> A
    A["4.1 Terraform in plain words"] --> B["4.2 Design: 2 layers + 1 module"]
    B --> C["4.3 Pins + lock file"]
    C --> D["4.4 Cluster layer, file by file"]
    D --> E["4.5 init → plan → apply: the cluster"]
    E --> F["4.6 Platform module, file by file"]
    F --> G["4.7 Platform layer: apply"]
    G --> H["4.8 Deploy the app on top (Helm)"]
    H --> I["4.9 🧪 Experiments: drift, replace, import, destroy"]
    I --> J["4.10 Terraform in CI"]
    J --> K["4.11 State, deeper"]
    K --> P5(["Phase 5: Ansible"])

    classDef done fill:#2e7d32,color:#fff
    class A,B,C,D,E,F,G,H,I,J,K,P3 done
```

### What we end up with

```mermaid
flowchart LR
    subgraph code["Git repo: terraform/"]
        L1["local/cluster<br/>(layer 1)"]
        L2["local/platform<br/>(layer 2)"]
        M["modules/k8s-platform<br/>(reusable: kind now, AKS in Phase 8)"]
        L2 -->|"module {source = ...}"| M
    end
    subgraph states["State files (on your disk, NEVER in Git)"]
        S1[("cluster/<br/>terraform.tfstate")]
        S2[("platform/<br/>terraform.tfstate")]
    end
    L1 -->|terraform apply| kind
    L1 -.writes.-> S1
    S1 -.read by terraform_remote_state.-> L2
    L2 -.writes.-> S2
    subgraph kind["kind cluster devops-lab (3 Docker containers)"]
        eg["helm: eg<br/>Envoy Gateway + CRDs"]
        ms["helm: metrics-server"]
        gw["helm: platform-gateway<br/>EnvoyProxy + GatewayClass + Gateway"]
        ns["namespaces<br/>taskapi-dev, taskapi-prod"]
        app["helm: taskapi<br/>(NOT Terraform: app pipeline)"]
    end
    L2 -->|terraform apply| eg & ms & gw & ns
    helm["helm upgrade --install<br/>(Phase 6: ArgoCD)"] --> app
```

### New files in this phase

```
terraform/
├── .tflint.hcl                          ← linter rules for all Terraform code (Step 4.10)
├── local/                               ← ROOT modules for the laptop ("environments")
│   ├── cluster/                         ← LAYER 1: the kind cluster
│   │   ├── versions.tf                  ← Terraform + provider versions, state backend
│   │   ├── variables.tf                 ← inputs (name, image, workers, ports) + validation
│   │   ├── main.tf                      ← the kind_cluster resource
│   │   ├── outputs.tf                   ← endpoint + credentials for layer 2
│   │   ├── example.tfvars               ← how to override inputs
│   │   └── .terraform.lock.hcl          ← exact provider builds + hashes (committed)
│   └── platform/                        ← LAYER 2: what runs on top of the cluster
│       ├── versions.tf
│       ├── providers.tf                 ← reads layer 1's state, configures helm + kubernetes
│       ├── variables.tf
│       ├── main.tf                      ← calls the module with kind settings
│       ├── outputs.tf
│       └── .terraform.lock.hcl
└── modules/
    └── k8s-platform/                    ← REUSABLE module: works on any cluster
        ├── versions.tf                  ← provider requirements (ranges), no provider config
        ├── variables.tf                 ← every cluster-specific choice is an input
        ├── main.tf                      ← Envoy Gateway, metrics-server, namespaces, gateway
        ├── outputs.tf
        └── charts/platform-gateway/     ← tiny local Helm chart: the front-door objects
            ├── Chart.yaml
            ├── values.yaml
            └── templates/gateway.yaml
```

Changed files: [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) (new `terraform` job),
[`scripts/ci-local.sh`](../scripts/ci-local.sh) (step 9 + `terraform` mode),
[`.github/dependabot.yml`](../.github/dependabot.yml) (Terraform providers), [`.gitignore`](../.gitignore) (saved plans).

The Phase 3 files stay: `k8s/` and `scripts/k8s-up.sh` are still the "by hand" version you learned from.
Terraform is now the **owner** of the platform; don't mix the two on the same cluster (Step 4.5 shows why).

---

## Step 4.1: Terraform in plain words

### 🎯 Objective
Understand what Terraform does and its 10 core words **before** reading any `.tf` file.

### ❓ Why Terraform, if `scripts/k8s-up.sh` already rebuilds everything?
The script is a list of **actions** ("create cluster, install chart, apply file"). It works on an empty laptop,
but it can't answer the questions a team asks every day:

| Question | Bash script | Terraform |
|---|---|---|
| "What will this change do **before** I run it?" | ❌ you read the script and guess | ✅ `terraform plan` lists every create/change/delete |
| "Someone changed the cluster by hand. What's different?" | ❌ no idea | ✅ `plan` compares code ↔ reality (**drift**, Step 4.9) |
| "Remove metrics-server" | ✏️ write a new uninstall command | ✅ delete the block, `apply` removes it |
| "Same platform on another cluster (AKS)" | ✏️ copy and edit the script | ✅ call the same **module** with other inputs |
| "Who changed the gateway port, and why?" | Git history of a script | ✅ Git history + the PR that showed the plan |
| Undo everything, in the right order | ✏️ by hand | ✅ `terraform destroy` (reverse dependency order) |

This difference has a name: **imperative** (a script says *how*, step by step) vs **declarative** (Terraform
says *what* should exist; it works out the steps). It's the same idea as Kubernetes' "desired state" from
Step 3.1, applied to the things *around* the app.

### 📚 Concept: the 10 words you need

| Word | Plain meaning | In our code |
|---|---|---|
| **HCL** | HashiCorp Configuration Language: the syntax of `.tf` files (blocks `type "label" { key = value }`) | every `.tf` file |
| **Provider** | A plugin that knows how to talk to one system's API (kind, Helm, Kubernetes, Azure…) | `tehcyx/kind`, `hashicorp/helm`, `hashicorp/kubernetes` |
| **Resource** | One thing Terraform creates and owns: `resource "<type>" "<name>" { … }` | `kind_cluster.this`, `helm_release.envoy_gateway` |
| **Data source** | Something Terraform only **reads**, never creates: `data "<type>" "<name>"` | `data.terraform_remote_state.cluster` |
| **Variable** | An input of a module: `var.cluster_name` | `variables.tf` |
| **Output** | A value a module exposes (printed, or read by another layer) | `outputs.tf` |
| **Module** | A folder of `.tf` files. The folder you run Terraform in is the **root module**; it can call **child modules** | `local/platform` calls `modules/k8s-platform` |
| **State** | A JSON file where Terraform remembers what it created and its real IDs (`terraform.tfstate`) | one per layer |
| **Plan** | The difference between code and state/reality: what Terraform *would* do | `terraform plan` |
| **Apply** | Carry out a plan: call the providers' APIs, then update the state | `terraform apply` |

### 📚 Concept: provider + resource, from the command you already know

If the table above feels abstract, start from Step 3.2. There you **typed a command**:

```bash
kind create cluster --name devops-lab
```

In Terraform you **write down what you want** instead, in a `.tf` file:

```hcl
provider "kind" {}                  # 2. WHO can build it: the "kind" plugin

resource "kind_cluster" "this" {    # 1. WHAT you want: one thing of type kind_cluster (local name "this")
  name = "devops-lab"               #    its setting
}
```

```bash
terraform init      # download the "kind" provider (once)
terraform apply     # 3. DO it: Terraform asks the kind provider to create the cluster
```

Same result as the typed command, but the wish now **lives in a file** (in Git, reviewable, repeatable).

| Word | One sentence |
|---|---|
| **Resource** | One thing you want to exist, written in a file |
| **Provider** | The plugin that knows how to build that kind of thing. Terraform itself knows nothing about kind, Helm or Azure |
| **Apply** | The command that actually builds it |

**Every system has its own provider**, and that's why every resource type **starts with the provider's name**:

| You want to create… | Provider | Resource type (prefix = provider) | Where in our code |
|---|---|---|---|
| A kind cluster | `kind` (`tehcyx/kind`) | **`kind`**`_cluster` | `local/cluster/main.tf` |
| A Helm chart install (Envoy Gateway, metrics-server, Argo CD…) | `helm` (`hashicorp/helm`) | **`helm`**`_release` | `modules/k8s-platform/` |
| A Kubernetes object (a namespace, a Secret) | `kubernetes` (`hashicorp/kubernetes`) | **`kubernetes`**`_namespace_v1`, **`kubernetes`**`_secret_v1` | `modules/k8s-platform/` |
| A random password | `random` (`hashicorp/random`) | **`random`**`_password` | `modules/k8s-platform/monitoring.tf` |
| Things on Azure (Phase 8) | `azurerm` (`hashicorp/azurerm`) | **`azurerm`**`_kubernetes_cluster`, **`azurerm`**`_resource_group`… | Phase 8 |

So when you read `resource "helm_release" "envoy_gateway"`, you can tell without opening any docs:
**`helm`** = the Helm provider builds it, **`_release`** = it's a Helm release (an installed chart),
**`envoy_gateway`** = our own name for it. It's Step 3.7's `helm install eg …`, written as code.

### 📚 Concept: the workflow (memorize this loop)

```mermaid
flowchart LR
    w["✏️ write / change .tf"] --> i["terraform init<br/>(once, and after adding<br/>providers/modules)"]
    i --> v["terraform fmt + validate<br/>(style + syntax, offline)"]
    v --> p["terraform plan -out=tfplan<br/>(read reality, compute diff)"]
    p --> r{"👀 read the plan:<br/>is it what I want?"}
    r -->|no| w
    r -->|yes| a["terraform apply tfplan<br/>(do exactly that plan)"]
    a --> s[("state updated")]
    s --> w
```

How Terraform computes a plan, in 3 steps:
1. **Read the code** (desired state).
2. **Refresh**: ask each provider "does the thing in my state still exist, what does it look like now?"
3. **Diff** code vs refreshed state → a list of actions.

| Symbol in a plan | Meaning |
|---|---|
| `+` create | in the code, not in the state → will be created |
| `-` destroy | in the state, not in the code anymore → will be deleted |
| `~` update in-place | exists, some setting differs → changed without recreating |
| `-/+` replace | exists, but a setting can't be changed in place → **deleted, then created again** ⚠️ |
| `(known after apply)` | a value only the real system can tell (an ID, a certificate) |
| `<= read` | a data source read during apply |

### 📚 Concept: reading HCL in 2 minutes

**HCL** (HashiCorp Configuration Language) is just **how `.tf` files are written**. HashiCorp makes Terraform,
so they made their own format. It plays the same role YAML plays for Kubernetes and Helm. Same cluster, two formats:

| YAML (`k8s/kind-cluster.yaml`, Phase 3) | HCL (`terraform/local/cluster/main.tf`, Phase 4) |
|---|---|
| `name: devops-lab` | `name = "devops-lab"` |
| Groups by **indentation** (spaces) | Groups by **curly braces** `{ }` |
| Quotes around text are optional | Text **must** be in quotes `"…"` |
| `# comment` | `# comment` (same) |

Every HCL block has the same shape: `type "label" "label" { key = value }`.

#### Start with only 3 patterns

You'll see many patterns in `.tf` files. These 3 are enough to read most of them. Each has a twin in Helm:

**1. `var.x` = "take the value from somewhere else"**

```hcl
# variables.tf
variable "cluster_name" {
  default = "devops-lab"
}

# main.tf
name = var.cluster_name        # → "devops-lab"
```
Change the name in **one** place and every `var.cluster_name` follows. Helm twin: `{{ .Values.replicaCount }}`.

**2. `"${...}"` = "put a value inside a piece of text"**

```hcl
"http://localhost:${var.gateway_host_port}"     # gateway_host_port = 8090 → "http://localhost:8090"
```

**3. `count` = "create it or not"**

```hcl
count = 1        # create it
count = 0        # don't create it

count = var.install_metrics_server ? 1 : 0      # true → 1 (create), false → 0 (don't)
```
Helm twin: `{{ if … }}`, like the HPA that only exists in prod.

#### `var` vs `local`: the one difference

> **A `var` can be changed when you run the command. A `local` can't: you have to open the file and edit it.**

```hcl
variable "cluster_name" { default = "devops-lab" }    # a VAR
locals { label = "gateway-access" }                    # a LOCAL
```

```bash
terraform apply -var cluster_name=test     # ✅ works: the cluster is called "test". No file opened.
terraform apply -var label=other           # ❌ Error: Value for undeclared variable
                                           #    (there is no INPUT called "label"; it's locked inside the file)
```

So use a **`var`** when someone using the code should be able to change it (cluster name, laptop port `8090`),
and a **`local`** to write something **once** instead of repeating it:

```hcl
locals {
  app_labels = { "gateway-access" = "true", "pod-security.kubernetes.io/enforce" = "restricted" }
}

resource "kubernetes_namespace_v1" "dev" {
  metadata {
    name   = "taskapi-dev"
    labels = local.app_labels       # written once…
  }
}
resource "kubernetes_namespace_v1" "prod" {
  metadata {
    name   = "taskapi-prod"
    labels = local.app_labels       # …used twice. Add a label in ONE place, both namespaces get it.
  }
}
```
Our real module does exactly this (`app_namespace_labels` in `terraform/modules/k8s-platform/main.tf`).
A `local` can also be built from a `var`: `locals { context = "kind-${var.cluster_name}" }` → `"kind-devops-lab"`.
Change the `var`, and the `local` follows by itself.

#### Two you can skip for now

| Pattern | Plain meaning | Makes sense after |
|---|---|---|
| `module.m.y` | Take the result `y` out of the module called `m` | Step 4.2 (what a module is) |
| `data.t.n.attr` | **Read** something that already exists, without creating it (a `resource` creates, a `data` only reads, like `kubectl get`) | Step 4.6–4.7 (the platform layer reads the cluster layer) |

#### The full cheat sheet (come back to it when you meet something new)

```hcl
# a BLOCK: type, then labels, then { body }
resource "kind_cluster" "this" {     # resource type = kind_cluster, local name = this
  name           = var.cluster_name  # ARGUMENT = expression. var.x = an input variable
  wait_for_ready = true              # types: string "x", number 3, bool true/false

  kind_config {                      # a NESTED BLOCK (no "=")
    node { role = "control-plane" }
  }
}

# reference another object by TYPE.NAME.ATTRIBUTE → Terraform also learns the ORDER from it
output "endpoint" { value = kind_cluster.this.endpoint }
```

| You see | It means |
|---|---|
| `var.x` | input variable `x` (declared in `variables.tf`) |
| `local.x` | a value computed once in a `locals { }` block, like a constant |
| `module.m.y` | output `y` of the child module called `m` |
| `data.t.n.attr` | an attribute of a data source |
| `"${...}"` | string interpolation: `"kind-${var.cluster_name}"` |
| `[ ... ]` / `{ k = v }` | list / map (object) |
| `count = 0` / `for_each = set` | create 0..N copies of a resource |
| `# …` | comment |

> 📝 File names (`main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`) **don't matter to Terraform**: it reads
> every `.tf` file in the folder as one big file. The names are a **convention** so humans find things. TFLint
> checks we follow it (Step 4.10).

### 🛠️ Tool
**Terraform v1.17.2**, installed in Phase 0 ([`scripts/00-install-tools.sh`](../scripts/00-install-tools.sh)):

```bash
terraform version
```
```
Terraform v1.17.2
on linux_amd64
```

> **Terraform or OpenTofu?** In 2023 HashiCorp changed Terraform's license (BSL); the community forked it as
> **OpenTofu** (open source, Linux Foundation). The code in this repo works with both (`tofu init`, `tofu plan`…).
> Job ads say "Terraform", AKS docs say "Terraform", so we learn Terraform.

---

## Step 4.2: The design: 2 layers + 1 reusable module

### 🎯 Objective
Decide **what** Terraform manages, **how** the code is split, and **why**, before writing it.

### What Terraform owns, and what it doesn't

| Piece | Managed by | Why |
|---|---|---|
| The kind cluster (nodes, port mapping) | 🛠️ Terraform, layer 1 | Infrastructure: changes rarely, must be reviewed |
| Envoy Gateway, metrics-server | 🛠️ Terraform, layer 2 | Shared platform add-ons, versions pinned and reviewed |
| Namespaces `taskapi-dev` / `taskapi-prod` + their security labels | 🛠️ Terraform, layer 2 | Security decision of the platform (Step 3.9: "not something an app chart should switch off for itself") |
| Front door (EnvoyProxy, GatewayClass, Gateway) | 🛠️ Terraform, layer 2 | Shared by every app |
| The app (`helm/taskapi` releases) | 🤖 App pipeline: Helm by hand now, **ArgoCD in Phase 6** | Changes many times a day; app team deploys it; Terraform would be slow and noisy for that |

> 💡 Rule of thumb used in most companies: **Terraform builds the stage, the app pipeline puts on the show.**
> If Terraform deployed the app, every image tag bump would be an infrastructure PR, and Terraform and ArgoCD
> would fight over the same objects.

### Why 2 layers (2 separate states), not 1?

The natural first idea is one folder that creates the cluster **and** installs things in it. The problem is
**provider configuration**: the `helm` and `kubernetes` providers need the cluster's address and certificates
*to plan*. In a single folder those values come from a cluster that doesn't exist yet during the first
`plan`. HashiCorp's own Kubernetes-provider docs warn against exactly that setup (it works by luck on the
first run and breaks in confusing ways later, e.g. when the cluster must be replaced).

With 2 layers:

```mermaid
sequenceDiagram
    participant You
    participant L1 as Layer 1: local/cluster
    participant S1 as cluster state
    participant L2 as Layer 2: local/platform
    participant K as kind cluster
    You->>L1: terraform apply
    L1->>K: create 3 nodes
    L1->>S1: save endpoint + certificates (outputs)
    You->>L2: terraform plan / apply
    L2->>S1: terraform_remote_state: read outputs
    L2->>K: helm + kubernetes providers, now with KNOWN credentials
```

Extra benefits: a mistake in layer 2 can never plan "replace the cluster"; each layer plans in seconds; on a
team, different people (or pipelines) can own different layers. The price: you run Terraform twice, in order.

### Why a module?

Layer 2's work lives in [`terraform/modules/k8s-platform`](../terraform/modules/k8s-platform). Everything that
differs between clusters is a **variable**:

| Variable | kind (now) | AKS (Phase 8) |
|---|---|---|
| `gateway_service_type` | `NodePort` | `LoadBalancer` (public IP) |
| `gateway_node_port` | `30080` | `null` |
| `metrics_server_insecure_tls` | `true` | `false` |
| `install_metrics_server` | `true` | `false` (AKS has one) |

In Phase 8, `terraform/azure/platform/main.tf` will call **the same module** with the right-hand column.
Write once, use on every cluster: that's what a module is for.

### Naming: why `local/`?
`local/` is the **environment** (your laptop). Phase 8 adds `azure/`. Each environment has its own root modules
and its own state; they share `modules/`. This "environments as folders" layout is the most common one in
real companies (others use Terraform *workspaces*; folders are easier to read and review).

---

## Step 4.3: Pins + the lock file

### 🎯 Objective
Make every machine (your laptop, CI, a colleague) use **exactly** the same Terraform and provider builds.

### ❓ Why
Providers are programs downloaded from the internet. Same lesson as Phase 2 (pin actions by SHA) and Phase 1
(pin the base image by digest): an unpinned dependency can change under you, by accident or by an attacker.

### File: [`terraform/local/cluster/versions.tf`](../terraform/local/cluster/versions.tf), line by line

```hcl
terraform {
  required_version = ">= 1.17.0, < 2.0.0"
```
The `terraform` block configures Terraform itself. `required_version`: refuse to run with a Terraform older
than 1.17 (features may be missing) or a future 2.x (may break). Error if not matched, nothing happens.

```hcl
  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "= 0.13.0"
    }
  }
```
- `kind` = the **local name**; it's why resources are called `kind_…` (`kind_cluster`).
- `source = "tehcyx/kind"` = `registry.terraform.io/tehcyx/kind`: the Terraform Registry, owner `tehcyx`, provider
  `kind`. A **community** provider (not made by HashiCorp); that's why `init` says "self-signed" below.
- `version = "= 0.13.0"`: exactly this version. Why 0.13.0? It embeds **kind v0.33.0**, the same kind as the
  CLI we installed, so the pinned node image `kindest/node:v1.37.0` is one it was tested with. We checked that
  in the provider's source (`go.mod` → `sigs.k8s.io/kind v0.33.0`) before choosing.

| Constraint | Means | Used where |
|---|---|---|
| `= 3.3.0` | exactly | **root** modules (what actually runs) |
| `>= 3.3.0, < 4.0.0` | any 3.x from 3.3.0 | **child** modules (let the caller pick) |
| `~> 3.3` | ≥ 3.3, < 4.0 | common shorthand ("pessimistic" operator) |

```hcl
  backend "local" {
    path = "terraform.tfstate"
  }
}
```
**Backend** = where the **state** is stored. `local` = a file in this folder. (Deep dive in Step 4.11.)

### The platform layer's pins ([`terraform/local/platform/versions.tf`](../terraform/local/platform/versions.tf))
`hashicorp/helm = 3.3.0` and `hashicorp/kubernetes = 3.5.0`. Note the comment there: **3.6.0 existed**, but it
was published **the day before** we wrote this (checked on the registry: `3.6.0 2026-11-27`, `3.5.0 2026-11-05`).
Same habit as with GitHub Actions: let a fresh release settle; Dependabot proposes the bump later (Step 4.10).

How we looked up the versions (registry API, no login needed):

```bash
curl -s https://registry.terraform.io/v1/providers/hashicorp/kubernetes | python3 -c \
  'import sys,json; d=json.load(sys.stdin); print(d["version"], d["published_at"]); print(d["versions"][-6:])'
```
```
3.6.0 2026-11-27T18:59:23Z
['3.2.0', '3.2.1', '3.3.0', '3.4.0', '3.5.0', '3.6.0']
```

### 📚 Concept: the lock file `.terraform.lock.hcl`
`terraform init` writes it the first time. Part of ours (cluster layer):

```hcl
provider "registry.terraform.io/tehcyx/kind" {
  version     = "0.13.0"
  constraints = "0.13.0"
  hashes = [
    "h1:lU4aMH1USjAjrKb3auoHKDH9+wDhDz7Pid378UpCo4s=",
    "zh:108e6d523836253f11666940ccfc6218f80880a8255d6a6dd7e537b8bc6cb392",
    ...
  ]
}
```

| Line | Meaning |
|---|---|
| `version` | the version that was **selected** |
| `constraints` | the rule from `versions.tf` it was selected with |
| `h1:…` | hash of the unpacked provider for **this** platform (linux_amd64) |
| `zh:…` | hashes of the official zip files for every platform (from the registry) |

Next `init` (yours, CI's): Terraform downloads the provider and **refuses it if the hash doesn't match**.
✅ **Commit the lock file** (like `requirements.txt`). ❌ Never commit `.terraform/` (the downloaded plugins, ~100 MB)
or `terraform.tfstate` (Step 4.11). Both are in [`.gitignore`](../.gitignore) since Phase 0.

> 🧯 If you later work on a Mac (darwin_arm64), add its hashes once:
> `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64` then commit the updated lock file.

---

## Step 4.4: The cluster layer, file by file

### 🎯 Objective
Rewrite Phase 3's [`k8s/kind-cluster.yaml`](../k8s/kind-cluster.yaml) as Terraform, with checked inputs.

### File: [`variables.tf`](../terraform/local/cluster/variables.tf)

```hcl
variable "cluster_name" {
  description = "Name of the kind cluster (the kubectl context becomes kind-<name>)."
  type        = string
  default     = "devops-lab"

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.cluster_name))
    error_message = "cluster_name must be lowercase letters, digits and dashes (DNS label)."
  }
}
```

| Part | Meaning |
|---|---|
| `variable "cluster_name"` | declares an input; used as `var.cluster_name` |
| `description` | shown by tools and in errors; TFLint requires it |
| `type = string` | Terraform rejects other types (`number`, `bool`, `list(string)`, `map(string)`, `set(string)`, `object({...})`) |
| `default` | used when nobody sets it. **No default = required input** (Terraform asks for it) |
| `validation { }` | a rule checked **at plan time**, before anything is touched |
| `regex(pattern, string)` | returns the match, or **fails** if no match |
| `can(expr)` | `true` if `expr` works, `false` if it fails: turns "error" into a bool |

The other variables follow the same pattern:
- `node_image`: default = the same digest-pinned image as Phase 3. Its validation **refuses an image without
  `@sha256:`**: the "pin by digest" rule is now enforced by code, not by memory.
- `worker_count`: number, 1 to 5 (each node is a container using ~500 MB RAM).
- `gateway_host_port` (8090) and `gateway_node_port` (30080, validated to the NodePort range 30000–32767).

How to set a variable, from weakest to strongest (the last one wins):

| How | Example |
|---|---|
| `default` in `variables.tf` | `default = 2` |
| `terraform.tfvars` / `*.auto.tfvars` (auto-loaded) | `worker_count = 3` |
| `-var-file=my.tfvars` | `terraform plan -var-file=my.tfvars` |
| `-var` on the command line | `terraform plan -var worker_count=3` |
| environment variable | `export TF_VAR_worker_count=3` |

> ⚠️ `*.tfvars` files are **git-ignored** (they often hold secrets in real projects); only `example.tfvars`
> is committed, as a template ([`example.tfvars`](../terraform/local/cluster/example.tfvars)). Same idea as
> `.env` / `.env.example` in Phase 1.

### File: [`main.tf`](../terraform/local/cluster/main.tf)

```hcl
provider "kind" {}
```
Configures the kind provider. Empty = defaults: it talks to Docker through the normal socket, like the
`kind` CLI.

```hcl
resource "kind_cluster" "this" {
  name           = var.cluster_name
  wait_for_ready = true
```
- `"this"` is the usual name when a module has only one resource of that type.
- `wait_for_ready = true`: `apply` only reports success once the control plane answers. Layer 2 can connect
  right after.

```hcl
  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"
```
The same two header lines as the YAML file, written in HCL (`apiVersion` → `api_version`: HCL uses snake_case).

```hcl
    node {
      role  = "control-plane"
      image = var.node_image
      extra_port_mappings {
        container_port = var.gateway_node_port   # 30080
        host_port      = var.gateway_host_port   # 8090
        listen_address = "127.0.0.1"
        protocol       = "TCP"
      }
    }
```
Line for line the same as `kind-cluster.yaml` (Step 3.2): laptop `127.0.0.1:8090` → node port 30080.

```hcl
    dynamic "node" {
      for_each = range(var.worker_count)
      content {
        role  = "worker"
        image = var.node_image
      }
    }
```
- A **`dynamic` block** generates nested blocks in a loop. `range(2)` = `[0, 1]` → two `node { role = "worker" }`
  blocks. Change `worker_count` to 3, get 3 workers, no copy-paste.
- `content { }` = what each generated block contains.

> ⚠️ The comment at the top of `main.tf`: **kind cannot change a running cluster**. Any change here (one more
> worker, another port) makes Terraform plan `-/+ replace`: delete the whole cluster and create a new one.
> We prove it in Experiment B (Step 4.9).

### File: [`outputs.tf`](../terraform/local/cluster/outputs.tf)

```hcl
output "endpoint" {
  description = "URL of the Kubernetes API server, as seen from this laptop."
  value       = kind_cluster.this.endpoint
}

output "client_key" {
  description = "Admin client private key (PEM)."
  value       = kind_cluster.this.client_key
  sensitive   = true
}
```
- Outputs are printed after `apply`, shown by `terraform output`, and readable by **another** Terraform layer.
- `sensitive = true`: Terraform prints `(sensitive value)` instead of the key in plan/apply/output.

> 🔐 `sensitive` only **hides it from the screen**. The value is still in `terraform.tfstate` in plain text,
> and `terraform output -raw client_key` prints it. The state file is a secret (Step 4.11).

---

## Step 4.5: `init` → `plan` → `apply`: the cluster

### 🎯 Objective
Create the cluster with Terraform and learn to read every line Terraform prints.

### ⌨️ Commands (inside Ubuntu, in the project folder)

```bash
terraform -chdir=terraform/local/cluster init
terraform -chdir=terraform/local/cluster fmt -check -diff
terraform -chdir=terraform/local/cluster validate
terraform -chdir=terraform/local/cluster plan -out=tfplan
terraform -chdir=terraform/local/cluster apply tfplan
```

| Part | Meaning |
|---|---|
| `-chdir=DIR` | run as if you had `cd`'d into DIR (a **global** option: it goes **before** the subcommand) |
| `init` | download providers + modules into `.terraform/`, create/check the lock file, set up the backend |
| `fmt -check -diff` | is the code formatted the standard way? `-check` = don't change files, just fail; `-diff` = show what's wrong. (`terraform fmt` alone **fixes** the files) |
| `validate` | syntax + types + references correct? Offline: never talks to Docker or a cluster |
| `plan -out=tfplan` | compute the changes and **save** them to a file |
| `apply tfplan` | do **exactly** the saved plan, without asking again (you approved it by reading it) |

> 💡 Why `plan -out` + `apply tfplan` instead of just `terraform apply`? Plain `apply` makes a **new** plan and
> asks "yes?". Between your reading and the "yes", reality may have changed. A saved plan is applied as-is, or
> refused as **stale** if the state changed meanwhile. CI/CD pipelines always work this way.
> ⚠️ A saved plan can contain secret values: `tfplan` is git-ignored (we added it in this phase).

### 📤 Output: `init`

```
Initializing the backend...

Successfully configured the backend "local"! Terraform will automatically
use this backend unless the backend configuration changes.

Initializing provider plugins...
- Finding tehcyx/kind versions matching "0.13.0"...
- Installing tehcyx/kind v0.13.0...
- Installed tehcyx/kind v0.13.0 (self-signed, key ID A8CCEA05E06A4307)
Partner and community providers are signed by their developers.
...
Terraform has created a lock file .terraform.lock.hcl to record the provider
selections it made above. Include this file in your version control repository
...
Terraform has been successfully initialized!
```
then `fmt` printed nothing (= already formatted) and `validate`:
```
Success! The configuration is valid.
```

- *self-signed, key ID …*: community providers are signed by their author's key, not HashiCorp's. Terraform
  still verifies the signature; it's just a different trust level. Official ones say *signed by HashiCorp*.

### 📤 Output: `plan`

```
Terraform used the selected providers to generate the following execution
plan. Resource actions are indicated with the following symbols:
  + create

Terraform will perform the following actions:

  # kind_cluster.this will be created
  + resource "kind_cluster" "this" {
      + client_certificate     = (known after apply)
      + client_key             = (known after apply)
      + cluster_ca_certificate = (known after apply)
      + completed              = (known after apply)
      + context_name           = (known after apply)
      + endpoint               = (known after apply)
      + id                     = (known after apply)
      + kubeconfig             = (known after apply)
      + kubeconfig_path        = (known after apply)
      + name                   = "devops-lab"
      + node_image             = (known after apply)
      + wait_for_ready         = true

      + kind_config {
          + api_version = "kind.x-k8s.io/v1alpha4"
          + kind        = "Cluster"

          + node {
              + image = "kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
              + role  = "control-plane"

              + extra_port_mappings {
                  + container_port = 30080
                  + host_port      = 8090
                  + listen_address = "127.0.0.1"
                  + protocol       = "TCP"
                }
            }
          + node {
              + image = "kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
              + role  = "worker"
            }
          + node {
              + image = "kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"
              + role  = "worker"
            }
        }
    }

Plan: 1 to add, 0 to change, 0 to destroy.

Changes to Outputs:
  + client_certificate     = (sensitive value)
  + client_key             = (sensitive value)
  + cluster_ca_certificate = (sensitive value)
  + cluster_name           = "devops-lab"
  + endpoint               = (known after apply)
  + gateway_node_port      = 30080
  + gateway_url_hint       = "http://<hostname>.localhost:8090"
  + kubectl_context        = (known after apply)

Saved the plan to: tfplan
```

How to read it:
- `# kind_cluster.this will be created` → the **address** of the resource (`TYPE.NAME`) and the action.
- The two `worker` nodes come from the `dynamic` block: `range(2)` worked.
- `Plan: 1 to add, 0 to change, 0 to destroy.` → **always read this line first.** A surprise `destroy` here is how
  you avoid deleting production.
- The outputs marked `(sensitive value)` are hidden, as designed.

### 🧯 Real error #1: the cluster already exists

Our Phase 3 cluster `devops-lab` (made with `kind create cluster`) was still running. The plan above said
**"will be created"**: Terraform **doesn't know** about it, because it only knows what is in **its own state**,
and the state was empty. `apply` then hit reality:

```
kind_cluster.this: Creating...

Error: node(s) already exist for a cluster with the name "devops-lab"

  with kind_cluster.this,
  on main.tf line 19, in resource "kind_cluster" "this":
  19: resource "kind_cluster" "this" {
```

Nothing was changed (kind refused before touching anything). **Lesson:** `plan` checks the code against the
**state**, not against the whole world. Things created by hand are invisible to Terraform until you **import**
them.

### 🧯 Real error #2: "doesn't support import"

So we tried to adopt the existing cluster into the state:

```bash
terraform -chdir=terraform/local/cluster import kind_cluster.this devops-lab
```
```
kind_cluster.this: Importing from ID "devops-lab"...

Error: resource kind_cluster doesn't support import
```

Every resource type decides whether it can be imported; the kind provider's can't (a kind cluster's config
can't be read back from the running containers). Import works for most real-cloud resources (an Azure VNet,
a Kubernetes namespace: Experiment C in Step 4.9 does it).

**Fix:** a kind cluster is **cattle, not a pet**: nothing in it is precious (the app's data was test data,
the platform is all code now). Delete the hand-made one and let Terraform create its own:

```bash
kind delete cluster --name devops-lab          # the Phase 3 cluster, made by hand
terraform -chdir=terraform/local/cluster plan -out=tfplan
terraform -chdir=terraform/local/cluster apply tfplan
```

> 💡 On a real cloud you'd almost never delete: you'd write `import` blocks for the hand-made resources until
> `plan` says "No changes". That's the standard "bring ClickOps under Terraform" job.

### 🧯 Real mistake #3: we stopped `apply` halfway → an orphan cluster

The first time we ran the "fix" above, we **stopped the command** (the stop button in the tool, which kills
the process) about 10 seconds into `apply`:

```
Deleting cluster "devops-lab" ...
Deleted nodes: ["devops-lab-worker2" "devops-lab-control-plane" "devops-lab-worker"]
kind_cluster.this: Creating...
kind_cluster.this: Still creating... [00m10s elapsed]
```

What was left behind:

```bash
kind get clusters                                      # devops-lab           ← the cluster exists…
terraform -chdir=terraform/local/cluster state list    # (nothing)            ← …but Terraform doesn't know it
ls terraform/local/cluster/.terraform.tfstate.lock.info   # a lock file was left behind
kubectl config get-contexts                            # (no context written either)
```

kind had created the 3 node containers, but Terraform writes a resource into the state **only when its
creation finishes**. Killed before that = an **orphan**: it exists, nobody tracks it, and the next `apply`
fails with "already exists" (real error #1 again).

The lock file looked scary, but the next `plan` ran normally, and unlocking said there was nothing to unlock:

```bash
cat terraform/local/cluster/.terraform.tfstate.lock.info
```
```
{"ID":"433ebd07-5cea-b56c-2171-02007cf43e67","Operation":"OperationTypePlan","Info":"","Who":"valin@DESKTOP-VMJSNLD","Version":"1.17.2","Created":"2026-11-29T18:04:24.797966088Z","Path":"terraform.tfstate"}
```
```bash
terraform -chdir=terraform/local/cluster force-unlock -force 433ebd07-5cea-b56c-2171-02007cf43e67
```
```
Failed to unlock state: LocalState not locked
```
The **local** backend locks with an operating-system file lock, which disappears when the process dies; the
`.lock.info` file is only a leftover note. A **remote** backend (Azure Storage, Phase 8) uses a lease that
does **not** go away by itself: there you'd really need `terraform force-unlock <ID>` (only when you're sure
nobody else is running `apply`!).

**Fix here:** delete the orphan, apply again: `kind delete cluster --name devops-lab`, then `plan` + `apply`.

| Risk of killing Terraform mid-apply | On the laptop | On a real cloud |
|---|---|---|
| Orphan resources | a kind cluster, deleted in 2 s | VMs/clusters that **keep costing money** and aren't in any state |
| Name clash on the next apply | "already exists" | same; fix with `import` or delete by hand |
| Stuck lock | none (OS lock) | lease stays → `force-unlock` |
| Damaged state (killed while writing it) | rare | rare; `terraform.tfstate.backup` / blob versioning |

> 💡 **Rule:** to stop Terraform, press **Ctrl+C once** in its terminal. Terraform then finishes the
> operations already in progress, **saves the state**, and exits cleanly. Never press it twice, never close
> the terminal or kill the process.

### 📤 Output: `apply`

```
kind_cluster.this: Creating...
kind_cluster.this: Still creating... [00m10s elapsed]
kind_cluster.this: Still creating... [00m20s elapsed]
kind_cluster.this: Still creating... [00m30s elapsed]
kind_cluster.this: Still creating... [00m40s elapsed]
kind_cluster.this: Still creating... [00m50s elapsed]
kind_cluster.this: Creation complete after 52s [id=devops-lab-]

Apply complete! Resources: 1 added, 0 changed, 0 destroyed.

Outputs:

client_certificate = <sensitive>
client_key = <sensitive>
cluster_ca_certificate = <sensitive>
cluster_name = "devops-lab"
endpoint = "https://127.0.0.1:44497"
gateway_node_port = 30080
gateway_url_hint = "http://<hostname>.localhost:8090"
kubectl_context = "kind-devops-lab"

real    0m53.244s
```

- `[id=devops-lab-]`: the ID the provider stores in the state for this cluster. Each provider chooses its own ID
  format; for Azure resources it's the long `/subscriptions/…/resourceGroups/…` path.
- `endpoint = "https://127.0.0.1:44497"`: kind publishes the API server on a **random** local port; with a
  kubeconfig you never had to know it. Layer 2 reads it from this output.

### ✅ Verify

```bash
kubectl config current-context
kubectl get nodes -o wide
terraform -chdir=terraform/local/cluster state list
terraform -chdir=terraform/local/cluster plan
```
```
kind-devops-lab
NAME                       STATUS   ROLES           AGE   VERSION   INTERNAL-IP   ...   CONTAINER-RUNTIME
devops-lab-control-plane   Ready    control-plane   57s   v1.37.0   172.18.0.4    ...   containerd://2.3.4
devops-lab-worker          Ready    <none>          40s   v1.37.0   172.18.0.2    ...   containerd://2.3.4
devops-lab-worker2         Ready    <none>          40s   v1.37.0   172.18.0.3    ...   containerd://2.3.4
kind_cluster.this

No changes. Your infrastructure matches the configuration.

Terraform has compared your real infrastructure against your configuration
and found no differences, so no changes are needed.
```

The **"No changes"** after an apply is the proof that code, state and reality agree. Make it a habit: apply,
then plan once more.

The provider also **merged** the new context into `~/.kube/config` (like `kind create cluster` does), so
`kubectl` works right away.

### 🧯 Real surprise: a kubeconfig file appeared in the repo folder
After the apply, `git status` showed a new file:

```
?? terraform/local/cluster/devops-lab-config
```
The kind provider writes a kubeconfig named **`<cluster name>-config`** in the folder Terraform runs in. It
contains the **admin private key** (base64-encoded). `.gitignore` had `kubeconfig*`, which doesn't match this
name, so `git add .` would have committed it. Fixed in [`.gitignore`](../.gitignore):

```gitignore
# the kind Terraform provider writes "<cluster name>-config" (admin key inside!) where terraform runs
terraform/**/*-config
```
```bash
git check-ignore -v terraform/local/cluster/devops-lab-config
```
```
.gitignore:15:terraform/**/*-config	terraform/local/cluster/devops-lab-config
```
**Lesson:** after the first apply of a new provider, always run `git status` and look at every new file
before committing. (gitleaks in CI would have caught the key, but only **after** it was pushed: too late,
since a pushed secret must be considered leaked.)

### 🧯 If you get stuck

| Symptom | Cause | Fix |
|---|---|---|
| `node(s) already exist for a cluster with the name …` | a cluster with that name exists outside Terraform's state | `kind get clusters`; delete it (`kind delete cluster --name …`) or pick another `cluster_name` |
| `ports are not available … 8090` | another program uses the port (Step 3.2) | `-var gateway_host_port=8091`, or free the port |
| `Cannot connect to the Docker daemon` / `docker could not be found in this WSL 2 distro` | Docker Desktop not started (or WSL integration off) | start Docker Desktop; *Settings → Resources → WSL integration → Ubuntu-22.04* ON |
| `Error: Inconsistent dependency lock file` | `versions.tf` changed but the lock file didn't | `terraform init -upgrade`, then commit the new `.terraform.lock.hcl` |
| `Error: Saved plan is stale` | the state changed after `plan -out` | run `plan -out=tfplan` again, read it, apply |
| `Error: Invalid value for variable` | a `validation` rule failed | the message says which rule; fix the value |

---

## Step 4.6: The platform module, file by file

### 🎯 Objective
Read the reusable module that installs everything Phase 3's script installed on top of an empty cluster.

### File: [`modules/k8s-platform/versions.tf`](../terraform/modules/k8s-platform/versions.tf)
Only `required_providers`, with **ranges** (`>= 3.3.0, < 4.0.0`) and **no `provider` blocks**. A module never
decides *which* cluster it talks to; its caller does. That's the single most important rule for reusable modules.

### File: [`modules/k8s-platform/variables.tf`](../terraform/modules/k8s-platform/variables.tf)
New things compared to the cluster layer:

```hcl
variable "metrics_server_insecure_tls" {
  type    = bool
  default = false # safe default: the caller must opt in
}
```
**Secure by default**: the dangerous kind-only setting is off unless the caller turns it on.

```hcl
variable "gateway_node_port" {
  type    = number
  default = null
  validation {
    condition = var.gateway_node_port == null ? true : (var.gateway_node_port >= 30000 && var.gateway_node_port <= 32767)
```
- `null` = "not set": the argument is treated as if it wasn't written at all.
- `cond ? a : b` = the **conditional expression** (if/else in one line).

```hcl
variable "app_namespaces" {
  type    = set(string)
  default = []
}
```
A **set** = a list with no duplicates and no order; the natural input for `for_each`.

### File: [`modules/k8s-platform/main.tf`](../terraform/modules/k8s-platform/main.tf)

**`locals`**: computed once, reused:
```hcl
locals {
  app_namespace_labels = {
    "pod-security.kubernetes.io/enforce" = var.pod_security_level
    "pod-security.kubernetes.io/warn"    = var.pod_security_level
    "gateway-access"                     = "true"
    "app.kubernetes.io/managed-by"       = "terraform"
  }
}
```
Same labels as Phase 3's `namespaces.yaml`, plus `managed-by = terraform`: anyone running
`kubectl get ns --show-labels` sees "don't edit this by hand, it's in Terraform".

**1. Envoy Gateway** (Step 3.7's `helm upgrade --install eg oci://… --version v1.10.0 -n envoy-gateway-system --create-namespace --wait`):
```hcl
resource "helm_release" "envoy_gateway" {
  name             = "eg"                          # release name (helm list)
  repository       = "oci://docker.io/envoyproxy"  # chart stored in a container registry
  chart            = "gateway-helm"
  version          = var.envoy_gateway_version     # v1.10.0
  namespace        = "envoy-gateway-system"
  create_namespace = true
  wait    = true
  timeout = 600
  atomic  = true
}
```

| Argument | Same as Helm CLI | Meaning |
|---|---|---|
| `name` | `eg` (first argument) | the release name |
| `repository` + `chart` | `oci://docker.io/envoyproxy/gateway-helm` | where the chart comes from |
| `version` | `--version` | pinned chart version |
| `create_namespace` | `--create-namespace` | create the namespace if missing |
| `wait` | `--wait` | apply waits until the pods are Ready |
| `timeout` | `--timeout 10m` | in **seconds** here |
| `atomic` | `--atomic` | if the install fails, roll it back (no half-installed release left behind) |

**2. metrics-server**:
```hcl
resource "helm_release" "metrics_server" {
  count = var.install_metrics_server ? 1 : 0
  ...
  values = [yamlencode({
    args = var.metrics_server_insecure_tls ? ["--kubelet-insecure-tls"] : []
  })]
}
```
- **`count`**: how many copies. `1` = normal, `0` = **not created at all**. That's how a module makes a resource
  optional. (With `count`, the address becomes `helm_release.metrics_server[0]`.)
- **`values = [yamlencode({...})]`**: chart values written as an HCL object, turned into YAML. Better than
  Phase 3's `--set "args={--kubelet-insecure-tls}"` string: types are checked and the plan shows a clean diff.

**3. Namespaces**:
```hcl
resource "kubernetes_namespace_v1" "app" {
  for_each = var.app_namespaces
  metadata {
    name   = each.value
    labels = local.app_namespace_labels
  }
}
```
- **`for_each`** over a set: one namespace per name. Addresses become `kubernetes_namespace_v1.app["taskapi-dev"]`
  and `…["taskapi-prod"]`: keyed by **name**, not position.
- `count` vs `for_each`: with `count` and a list `["dev","prod"]`, removing `"dev"` shifts `"prod"` from index 1 to 0
  and Terraform would **destroy and recreate prod**. With `for_each` each one has a stable key. Rule: `count` for
  "0 or 1", `for_each` for collections.
- `_v1` in the type name: the Kubernetes provider names resources after the API version they use.

**4. The front door** (local chart):
```hcl
resource "helm_release" "gateway" {
  name      = "platform-gateway"
  chart     = "${path.module}/charts/platform-gateway"
  namespace = helm_release.envoy_gateway.namespace
  values = [yamlencode({
    gatewayName = var.gateway_name
    service = { type = var.gateway_service_type, nodePort = var.gateway_node_port }
  })]
  depends_on = [helm_release.envoy_gateway]
}
```
- `path.module` = the folder of **this** module, so the chart path works whoever calls the module.
- `namespace = helm_release.envoy_gateway.namespace`: a **reference**. Terraform builds a **dependency graph**
  from references: the gateway can only be created after Envoy Gateway.
- `depends_on`: an explicit ordering for dependencies Terraform can't see in references. Here it's redundant
  with the reference, kept as documentation: the **CRDs** must exist first. Why this is a Helm chart and not
  plain Terraform Kubernetes objects: see real error in Step 4.7.

### The local chart: [`charts/platform-gateway/`](../terraform/modules/k8s-platform/charts/platform-gateway)
[`templates/gateway.yaml`](../terraform/modules/k8s-platform/charts/platform-gateway/templates/gateway.yaml) is
Phase 3's [`k8s/platform/gateway.yaml`](../k8s/platform/gateway.yaml) with 2 things turned into values:

```yaml
      envoyService:
        type: {{ .Values.service.type }}          # NodePort (kind) / LoadBalancer (AKS)
        externalTrafficPolicy: Cluster
        {{- with .Values.service.nodePort }}      # only if nodePort is set (not null)
        patch:
          ...
                  nodePort: {{ . }}               # "." = the value "with" picked
        {{- end }}
```
`{{- with X }} … {{- end }}` = "if X is set, render this block with `.` = X". On AKS (`nodePort = null`) the whole
patch disappears. Checked with Helm, without any cluster:

```bash
helm lint terraform/modules/k8s-platform/charts/platform-gateway --set service.type=NodePort --set service.nodePort=30080
helm template x terraform/modules/k8s-platform/charts/platform-gateway -n envoy-gateway-system \
  --set service.type=NodePort --set service.nodePort=30080
```
```
==> Linting terraform/modules/k8s-platform/charts/platform-gateway
[INFO] Chart.yaml: icon is recommended

1 chart(s) linted, 0 chart(s) failed
---
# Source: platform-gateway/templates/gateway.yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
metadata:
  name: main-proxy
  namespace: envoy-gateway-system
spec:
  provider:
    type: Kubernetes
    kubernetes:
      envoyService:
        type: NodePort
        externalTrafficPolicy: Cluster
        patch:
          type: StrategicMerge
          value:
            spec:
              ports:
                - port: 80
                  nodePort: 30080
...
```
(`icon is recommended` is an `[INFO]`, not a problem: an internal chart needs no icon.)

> 🧯 Small thing we fixed: the first version started the template with a comment block **followed by `---`**.
> `helm template` then printed an **empty document** (`---` with only comments) before the real objects.
> Harmless, but noisy; removing the first `---` attaches the header comment to the first object.

### File: [`modules/k8s-platform/outputs.tf`](../terraform/modules/k8s-platform/outputs.tf)
```hcl
output "app_namespaces" {
  value = sort([for ns in kubernetes_namespace_v1.app : ns.metadata[0].name])
}
```
A **`for` expression**: `[for item in collection : expression]` builds a new list, like a Python list
comprehension. `metadata[0]`: nested blocks are lists, even when there's only one.

```hcl
output "releases" {
  value = merge(
    { (helm_release.envoy_gateway.name) = helm_release.envoy_gateway.version },
    { for r in helm_release.metrics_server : r.name => r.version },
    ...
```
`{ for … : key => value }` builds a **map**. Over `count = 0` it's empty, so `merge` simply skips metrics-server
when it isn't installed. `(expr) = …`: parentheses make the key an expression, not the literal text.

---

## Step 4.7: The platform layer: `apply`

### 🎯 Objective
Install the platform on the Terraform-made cluster with one `apply`.

### File: [`local/platform/providers.tf`](../terraform/local/platform/providers.tf), line by line

```hcl
data "terraform_remote_state" "cluster" {
  backend = "local"
  config = {
    path = var.cluster_state_path     # ../cluster/terraform.tfstate
  }
}
```
A **data source** that reads **another** state's **outputs** (only outputs, nothing else). This is the "wire"
between layer 1 and layer 2. On Azure it becomes `backend = "azurerm"` with a storage account instead of a path.

```hcl
locals {
  cluster = data.terraform_remote_state.cluster.outputs
}
```
A short name: `local.cluster.endpoint` instead of `data.terraform_remote_state.cluster.outputs.endpoint`.

```hcl
provider "kubernetes" {
  host                   = local.cluster.endpoint
  cluster_ca_certificate = local.cluster.cluster_ca_certificate
  client_certificate     = local.cluster.client_certificate
  client_key             = local.cluster.client_key
}
```
How the provider logs in: the API URL, the CA to verify the server, and the admin certificate + key to prove
who we are. **No kubeconfig file, no "current context"**: it can never apply to the wrong cluster because your
`kubectl` happened to point somewhere else.

```hcl
provider "helm" {
  kubernetes = {
    host = local.cluster.endpoint
    ...
  }
}
```
⚠️ Helm provider **v3** syntax: `kubernetes = { … }` with `=` (an attribute). Most tutorials online show v2's
`kubernetes { … }` block; with v3 that's an error.

### File: [`local/platform/main.tf`](../terraform/local/platform/main.tf)

```hcl
module "platform" {
  source = "../../modules/k8s-platform"

  envoy_gateway_version        = "v1.10.0"
  metrics_server_chart_version = "3.14.0"

  gateway_service_type        = "NodePort"
  gateway_node_port           = local.cluster.gateway_node_port
  metrics_server_insecure_tls = true

  app_namespaces = var.app_namespaces
}
```
- `module "platform"` calls the child module; every argument is one of its variables.
- `source` = a local path here. Could also be a Git URL or a registry address (`Azure/aks/azurerm`).
- `gateway_node_port` comes **from layer 1's output**: the port number is written once (cluster `variables.tf`),
  so the two layers can't disagree.

### ⌨️ Commands

```bash
terraform -chdir=terraform/local/platform init
terraform -chdir=terraform/local/platform validate
terraform -chdir=terraform/local/platform plan -out=tfplan
terraform -chdir=terraform/local/platform apply tfplan
```

### 📤 Output: `init` + `validate`

```
Initializing the backend...
Initializing modules...
- platform in ../../modules/k8s-platform

Initializing provider plugins...
- terraform.io/builtin/terraform is built in to Terraform
- Finding hashicorp/helm versions matching ">= 3.3.0, 3.3.0, < 4.0.0"...
- Finding hashicorp/kubernetes versions matching ">= 3.5.0, 3.5.0, < 4.0.0"...
- Installing hashicorp/helm v3.3.0...
- Installed hashicorp/helm v3.3.0 (signed by HashiCorp)
- Installing hashicorp/kubernetes v3.5.0...
- Installed hashicorp/kubernetes v3.5.0 (signed by HashiCorp)
...
Terraform has been successfully initialized!

Success! The configuration is valid.
```

- `Initializing modules... - platform in ../../modules/k8s-platform`: `init` also wires up modules. **Added or
  moved a module? Run `init` again.**
- `matching ">= 3.3.0, 3.3.0, < 4.0.0"`: Terraform **combines** the root's `= 3.3.0` with the module's range.
  If they couldn't both be true, `init` would fail here.
- `terraform.io/builtin/terraform`: the built-in provider that offers `terraform_remote_state`.

### 🧯 Real error: the CRD trap (why the gateway is a Helm chart)

Before the real apply, on the fresh cluster, we tried the "obvious" way once: the GatewayClass as a
`kubernetes_manifest` resource (the Kubernetes provider's "any YAML object" resource), in a temporary file:

```hcl
resource "kubernetes_manifest" "gatewayclass_test" {
  manifest = {
    apiVersion = "gateway.networking.k8s.io/v1"
    kind       = "GatewayClass"
    metadata   = { name = "envoy-test" }
    spec       = { controllerName = "gateway.envoyproxy.io/gatewayclass-controller" }
  }
  depends_on = [helm_release.envoy_gateway]
}
```
`terraform plan`:
```
Error: API did not recognize GroupVersionKind from manifest (CRD may not be installed)

  with module.platform.kubernetes_manifest.gatewayclass_test,
  on ../../modules/k8s-platform/zz_crd_trap_test.tf line 3, in resource "kubernetes_manifest" "gatewayclass_test":
   3: resource "kubernetes_manifest" "gatewayclass_test" {

no matches for kind "GatewayClass" in group "gateway.networking.k8s.io"
```

Even with `depends_on`! `kubernetes_manifest` asks the cluster for the object's **schema during `plan`**, and
the `GatewayClass` type only exists after Envoy Gateway's chart installed its **CRDs** (at apply time). On a fresh
cluster the very first plan can never succeed. The usual workarounds are worse (two applies with `-target`, or a
third layer just for CRDs). A `helm_release` only contacts the cluster **at apply time**, after Envoy Gateway is
installed: that's why our module puts the 3 objects in a tiny local chart. We deleted the test file.

> 💡 This trap hits everyone who installs an operator (cert-manager, ArgoCD, Prometheus…) and its custom
> objects with Terraform. Now you know the error message and the reason.

### 📤 Output: `plan` (shortened: Helm's ~30 default settings per release removed)

```
data.terraform_remote_state.cluster: Reading...
data.terraform_remote_state.cluster: Read complete after 0s

Terraform will perform the following actions:

  # module.platform.helm_release.envoy_gateway will be created
  + resource "helm_release" "envoy_gateway" {
      + atomic                     = true
      + chart                      = "gateway-helm"
      + create_namespace           = true
      + name                       = "eg"
      + namespace                  = "envoy-gateway-system"
      + repository                 = "oci://docker.io/envoyproxy"
      + timeout                    = 600
      + version                    = "v1.10.0"
      + wait                       = true
      ...
    }

  # module.platform.helm_release.gateway will be created
  + resource "helm_release" "gateway" {
      + chart                      = "../../modules/k8s-platform/charts/platform-gateway"
      + name                       = "platform-gateway"
      + namespace                  = "envoy-gateway-system"
      + values                     = [
          + <<-EOT
                "gatewayName": "main"
                "service":
                  "nodePort": 30080
                  "type": "NodePort"
            EOT,
        ]
      + version                    = "0.1.0"
      ...
    }

  # module.platform.helm_release.metrics_server[0] will be created
  + resource "helm_release" "metrics_server" {
      + chart                      = "metrics-server"
      + namespace                  = "kube-system"
      + repository                 = "https://kubernetes-sigs.github.io/metrics-server/"
      + values                     = [
          + <<-EOT
                "args":
                - "--kubelet-insecure-tls"
            EOT,
        ]
      + version                    = "3.14.0"
      ...
    }

  # module.platform.kubernetes_namespace_v1.app["taskapi-dev"] will be created
  + resource "kubernetes_namespace_v1" "app" {
      + metadata {
          + labels           = {
              + "app.kubernetes.io/managed-by"       = "terraform"
              + "gateway-access"                     = "true"
              + "pod-security.kubernetes.io/enforce" = "restricted"
              + "pod-security.kubernetes.io/warn"    = "restricted"
            }
          + name             = "taskapi-dev"
          ...
        }
    }

  # module.platform.kubernetes_namespace_v1.app["taskapi-prod"] will be created
  ...

Plan: 5 to add, 0 to change, 0 to destroy.
```

What to check in this plan, as a reviewer:
- `data.terraform_remote_state.cluster: Read complete`: layer 2 found layer 1's state.
- The `values` blocks: **exactly** the YAML each chart receives. `nodePort: 30080` came from layer 1's output,
  `--kubelet-insecure-tls` from `metrics_server_insecure_tls = true`.
- Addresses `module.platform.…`, `metrics_server[0]` (`count`), `app["taskapi-dev"]` (`for_each`).
- `5 to add, 0 to change, 0 to destroy`.

### 📤 Output: `apply`

```
module.platform.kubernetes_namespace_v1.app["taskapi-dev"]: Creating...
module.platform.kubernetes_namespace_v1.app["taskapi-prod"]: Creating...
module.platform.kubernetes_namespace_v1.app["taskapi-dev"]: Creation complete after 0s [id=taskapi-dev]
module.platform.kubernetes_namespace_v1.app["taskapi-prod"]: Creation complete after 0s [id=taskapi-prod]
module.platform.helm_release.metrics_server[0]: Creating...
module.platform.helm_release.envoy_gateway: Creating...
module.platform.helm_release.metrics_server[0]: Still creating... [00m10s elapsed]
module.platform.helm_release.envoy_gateway: Still creating... [00m10s elapsed]
...
module.platform.helm_release.metrics_server[0]: Creation complete after 38s [id=metrics-server]
module.platform.helm_release.envoy_gateway: Creation complete after 42s [id=eg]
module.platform.helm_release.gateway: Creating...
module.platform.helm_release.gateway: Creation complete after 1s [id=platform-gateway]

Apply complete! Resources: 5 added, 0 changed, 0 destroyed.

Outputs:

app_namespaces = tolist([
  "taskapi-dev",
  "taskapi-prod",
])
kubectl_context = "kind-devops-lab"
next_steps = <<EOT
kubectl config use-context kind-devops-lab
helm upgrade --install taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --wait
curl http://taskapi-dev.localhost:8090/health

EOT
releases = {
  "eg" = "v1.10.0"
  "metrics-server" = "3.14.0"
  "platform-gateway" = "0.1.0"
}

real    0m55.090s
```

📚 **Watch the order**: the namespaces, metrics-server and Envoy Gateway started **at the same time** (nothing links
them; Terraform runs up to 10 operations in parallel). `helm_release.gateway` started only after
`envoy_gateway` was complete: that's the dependency graph from Step 4.6 at work. The script in Phase 3 did all
of it one by one.

```mermaid
flowchart LR
    rs["data.terraform_remote_state.cluster"] --> ns1["namespace taskapi-dev"] & ns2["namespace taskapi-prod"] & ms["helm metrics-server"] & eg["helm eg (Envoy Gateway + CRDs)"]
    eg --> gw["helm platform-gateway<br/>(needs the CRDs)"]
```

### ✅ Verify

```bash
helm list -A
kubectl get ns taskapi-dev taskapi-prod --show-labels
kubectl -n envoy-gateway-system wait --for=condition=Programmed gateway/main --timeout=180s
kubectl get gatewayclass,gateway -A
kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=main
kubectl top nodes
curl -s -o /dev/null -w '%{http_code}\n' http://taskapi-dev.localhost:8090/health
terraform -chdir=terraform/local/platform plan
```
```
NAME              NAMESPACE             REVISION  STATUS    CHART                   APP VERSION
eg                envoy-gateway-system  1         deployed  gateway-helm-v1.10.0    v1.10.0
metrics-server    kube-system           1         deployed  metrics-server-3.14.0   0.9.0
platform-gateway  envoy-gateway-system  1         deployed  platform-gateway-0.1.0  v1.10.0

NAME           STATUS   AGE   LABELS
taskapi-dev    Active   65s   app.kubernetes.io/managed-by=terraform,gateway-access=true,kubernetes.io/metadata.name=taskapi-dev,pod-security.kubernetes.io/enforce=restricted,pod-security.kubernetes.io/warn=restricted
taskapi-prod   Active   65s   app.kubernetes.io/managed-by=terraform,gateway-access=true,...

gateway.gateway.networking.k8s.io/main condition met

NAME                                           CONTROLLER                                      ACCEPTED   AGE
gatewayclass.gateway.networking.k8s.io/envoy   gateway.envoyproxy.io/gatewayclass-controller   True       23s

NAMESPACE              NAME                                     CLASS   ADDRESS      PROGRAMMED   AGE
envoy-gateway-system   gateway.gateway.networking.k8s.io/main   envoy   172.18.0.4   True         23s

NAME                                       TYPE       CLUSTER-IP     EXTERNAL-IP   PORT(S)        AGE
envoy-envoy-gateway-system-main-b3b376e9   NodePort   10.96.211.58   <none>        80:30080/TCP   22s

NAME                       CPU(cores)   CPU(%)   MEMORY(bytes)   MEMORY(%)
devops-lab-control-plane   759m         6%       864Mi           5%
devops-lab-worker          364m         3%       198Mi           1%
devops-lab-worker2         112m         0%       167Mi           1%

404

Terraform has compared your real infrastructure against your configuration
and found no differences, so no changes are needed.
```

| Line | Proves |
|---|---|
| 3 releases `deployed` | Helm agrees with Terraform: the releases are real Helm releases (`helm history` works on them too) |
| namespace labels | security labels + `managed-by=terraform` |
| `Programmed True`, `80:30080/TCP` | the front door works on the NodePort the kind port mapping expects |
| `kubectl top nodes` | metrics-server works (with the kind-only flag) |
| **`404`** | ✅ Envoy answers on `localhost:8090`. 404 = "no route for this hostname" because no app is deployed yet. (No answer at all would mean the door is broken.) |
| `no differences` | code = state = reality |

> 📝 `helm_release` with `wait = true` waits for the **pods**, not for the Gateway's `Programmed` condition (Helm
> doesn't understand Gateway conditions). That's why we check it with `kubectl wait`. It took a few seconds.

---

## Step 4.8: Deploy the app on top (Helm, not Terraform)

### 🎯 Objective
Prove the Terraform-built platform runs the app exactly like Phase 3, with the **unchanged** Helm chart.

### ⌨️ Commands

```bash
kubectl config use-context kind-devops-lab
helm upgrade --install taskapi helm/taskapi -n taskapi-dev  -f helm/taskapi/values-dev.yaml  --wait --timeout 5m
helm upgrade --install taskapi helm/taskapi -n taskapi-prod -f helm/taskapi/values-prod.yaml --wait --timeout 6m
curl -s http://taskapi-dev.localhost:8090/health
curl -s http://taskapi.localhost:8090/health
```
(`terraform -chdir=terraform/local/platform output -raw next_steps` prints the first three lines for you.)

No `--create-namespace`: the namespaces exist already, made by Terraform **with** their security labels.

### 🧯 Real mistake #4: we stopped `helm --wait` halfway → `another operation is in progress`

The first deploy was also stopped by hand while Helm was waiting for the migration hook. The pods were fine,
but Helm's own record of the release stayed in the middle of the install:

```bash
helm list -A
```
```
NAME     NAMESPACE    REVISION  STATUS           CHART          APP VERSION
taskapi  taskapi-dev  1         pending-install  taskapi-0.1.0  sha-2273a31
```
Running the same command again:
```
Error: UPGRADE FAILED: another operation (install/upgrade/rollback) is in progress
```
Helm stores each revision in a Secret inside the namespace, with its status. `pending-install` tells every other
Helm command "someone is installing right now, keep out" (it's Helm's lock). A killed Helm never clears it.

| Stuck status | Fix |
|---|---|
| `pending-upgrade` / `pending-rollback` (revision 2+) | `helm rollback taskapi <last good revision> -n …` |
| `pending-install` (revision 1: nothing to roll back to) | `helm uninstall taskapi -n …`, then install again |

Uninstalling a database release sounds dangerous, but this chart was built for it in Phase 3:

```
$ helm uninstall taskapi -n taskapi-dev --wait
These resources were kept due to the resource policy:
[Secret] taskapi-db

release "taskapi" uninstalled
$ kubectl -n taskapi-dev get secret,pvc
NAME                TYPE     DATA   AGE
secret/taskapi-db   Opaque   1      2m56s

NAME                                            STATUS   VOLUME                                     CAPACITY   ...
persistentvolumeclaim/data-taskapi-postgres-0   Bound    pvc-0aa5736f-5075-45ef-80a8-b0a03dab467a   1Gi        ...
```
The password Secret stays (`helm.sh/resource-policy: keep`, Step 3.9) and so does the database disk (Helm never
deletes the PVCs a StatefulSet creates). The reinstall finds the same password and the same data.

> 💡 Same rule as Terraform: stop Helm with **one Ctrl+C**, or not at all. And for a real stuck release, first
> check nobody else is deploying (`helm history`), *then* rollback/uninstall.

### 📤 Output

```
$ helm upgrade --install taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --wait --timeout 5m
STATUS: deployed
REVISION: 1
real    0m14.382s
$ helm upgrade --install taskapi helm/taskapi -n taskapi-prod -f helm/taskapi/values-prod.yaml --wait --timeout 6m
STATUS: deployed
REVISION: 1
real    0m30.139s

$ curl -s http://taskapi-dev.localhost:8090/health
{"status":"ok","version":"sha-2273a31"}
$ curl -s http://taskapi.localhost:8090/health
{"status":"ok","version":"sha-2273a31"}
$ curl -s -X POST http://taskapi.localhost:8090/tasks -H 'content-type: application/json' -d '{"title":"Learn Terraform"}'
{"id":1,"title":"Learn Terraform","done":false,"created_at":"2026-11-29T18:13:38.879860Z"}

$ kubectl -n taskapi-prod get pods -o wide
NAME                       READY   STATUS      RESTARTS   AGE   IP            NODE
taskapi-6944d4cb94-brjtl   1/1     Running     0          29s   10.244.2.10   devops-lab-worker2
taskapi-6944d4cb94-x69jh   1/1     Running     0          29s   10.244.2.9    devops-lab-worker2
taskapi-6944d4cb94-z2qq6   1/1     Running     0          29s   10.244.1.7    devops-lab-worker
taskapi-migrate-cltpq      0/1     Completed   0          7s    10.244.2.11   devops-lab-worker2
taskapi-postgres-0         1/1     Running     0          29s   10.244.1.8    devops-lab-worker
```
The 404 from Step 4.7 became `200 {"status":"ok"}`: the app's HTTPRoute attached to the Terraform-made Gateway,
in the Terraform-made namespace. Prod has 3 pods (HPA `minReplicas: 3`), spread over both workers.

### 📚 Programmer vs DevOps: what changed for the app team?
Nothing. Same chart, same values, same URLs. The app team doesn't need to know the namespace and the gateway
now come from Terraform. That's the goal of a platform: **a stable contract** (a namespace with known rules, a
Gateway called `main` in `envoy-gateway-system`) while everything under it can be rebuilt.

---

## Step 4.9: 🧪 Experiments: break things on purpose

### 🎯 Objective
See with your own eyes the four things Terraform is for: **catching hand changes**, **warning before
destruction**, **adopting existing things**, and **rebuilding from nothing**.

| # | Experiment | Question it answers |
|---|---|---|
| A | Drift | "Someone changed it with kubectl. Does Terraform notice? Can it fix it?" |
| B | Replace | "What does a *dangerous* plan look like?" |
| C | Import | "Something exists already. How do I bring it under Terraform?" |
| D | Destroy & rebuild | "Can I really throw everything away and get it back?" |

### Experiment A: drift (a hand change breaks the app, Terraform repairs it)

A colleague "cleans up" a label with kubectl, not knowing what it does:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://taskapi-dev.localhost:8090/health   # before
kubectl label namespace taskapi-dev gateway-access-                                 # "label-" = REMOVE the label
curl -s -o /dev/null -w '%{http_code}\n' http://taskapi-dev.localhost:8090/health   # after
kubectl -n taskapi-dev get httproute taskapi \
  -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status} ({.reason}){"\n"}{end}'
```
```
200
namespace/taskapi-dev unlabeled
404
Accepted=False (NotAllowedByListeners)
ResolvedRefs=True (ResolvedRefs)
```
The dev app is **offline**: the Gateway only accepts routes from namespaces labelled `gateway-access=true`
(Step 3.7), so the route is now refused (`NotAllowedByListeners`). Nothing crashed, no pod restarted, no error
anywhere: the kind of incident that takes an hour to find by hand. Terraform finds it in seconds:

```bash
terraform -chdir=terraform/local/platform plan -out=tfplan
```
```
  # module.platform.kubernetes_namespace_v1.app["taskapi-dev"] will be updated in-place
  ~ resource "kubernetes_namespace_v1" "app" {
        id                               = "taskapi-dev"
        # (1 unchanged attribute hidden)

      ~ metadata {
          ~ generation       = 0 -> (known after apply)
          ~ labels           = {
              + "gateway-access"                     = "true"
                # (3 unchanged elements hidden)
            }
            name             = "taskapi-dev"
          ~ resource_version = "2285" -> (known after apply)
            # (1 unchanged attribute hidden)
        }
    }

Plan: 0 to add, 1 to change, 0 to destroy.
```
```bash
terraform -chdir=terraform/local/platform apply tfplan
curl -s -o /dev/null -w '%{http_code}\n' http://taskapi-dev.localhost:8090/health
```
```
module.platform.kubernetes_namespace_v1.app["taskapi-dev"]: Modifying... [id=taskapi-dev]
module.platform.kubernetes_namespace_v1.app["taskapi-dev"]: Modifications complete after 0s [id=taskapi-dev]
Apply complete! Resources: 0 added, 1 changed, 0 destroyed.
200
```

- `~ update in-place` + `+ "gateway-access" = "true"`: exactly the one missing label, nothing else.
- **Drift** = reality ≠ code. Terraform only sees it when someone runs `plan`. Teams therefore run a scheduled
  `terraform plan` (e.g. nightly in CI) that alerts when it's not "No changes". ArgoCD (Phase 6) does the same
  for apps, continuously.
- The lesson for the colleague: in a Terraform-managed system, **change the code, not the cluster**. The
  `managed-by=terraform` label was the warning sign.

### Experiment B: a plan that would destroy the cluster

"Just add one more worker":

```bash
terraform -chdir=terraform/local/cluster plan -var worker_count=3
```
```
-/+ destroy and then create replacement
...
  # kind_cluster.this must be replaced
-/+ resource "kind_cluster" "this" {
          ~ node { # forces replacement
                # (2 unchanged attributes hidden)
                # (1 unchanged block hidden)
          ~ node { # forces replacement
          ~ node { # forces replacement
          + node { # forces replacement
              + image = "kindest/node:v1.37.0@sha256:a1ed56cf…" # forces replacement
              + role  = "worker" # forces replacement
Plan: 1 to add, 0 to change, 1 to destroy.
```
(shortened.) We did **not** apply it. Read it like a reviewer:
- `must be replaced` / `-/+` / `# forces replacement` = this change can't be made in place.
- `1 to add, 0 to change, 1 to destroy` = **the whole cluster, with every pod and database disk in it, is deleted**
  and a new empty one is created. Layer 2's state would then describe things that no longer exist.
- On kind that's 2 minutes of rebuilding. On AKS, the same pattern (e.g. changing a node pool's VM size in some
  setups) means downtime. **This is the #1 reason to always read the plan**, and why CI shows plans in PRs.

> 🛡️ For things that must never be replaced by accident, Terraform has
> `lifecycle { prevent_destroy = true }`: any plan that would destroy the resource fails with an error. We don't
> use it on a lab cluster we rebuild daily; Phase 8 will use it on the Azure database and the state storage.

### Experiment C: import (adopt a namespace made by hand)

Someone created `taskapi-staging` by hand. We want Terraform to own it, with the standard labels.

```bash
kubectl create namespace taskapi-staging
terraform -chdir=terraform/local/platform plan \
  -var='app_namespaces=["taskapi-dev","taskapi-prod","taskapi-staging"]' -out=tfplan
terraform -chdir=terraform/local/platform apply tfplan
```
```
namespace/taskapi-staging created
  # module.platform.kubernetes_namespace_v1.app["taskapi-staging"] will be created
Plan: 1 to add, 0 to change, 0 to destroy.

module.platform.kubernetes_namespace_v1.app["taskapi-staging"]: Creating...
Error: Error creating namespace
  with module.platform.kubernetes_namespace_v1.app["taskapi-staging"],
  on ../../modules/k8s-platform/main.tf line 70, in resource "kubernetes_namespace_v1" "app":
  70: resource "kubernetes_namespace_v1" "app" {
namespaces "taskapi-staging" already exists
```
Same lesson as real error #1, but this resource type **supports import**. Since Terraform 1.5 you import with
an **`import` block** in the code (reviewable in a PR, previewed by `plan`), instead of the old one-shot
`terraform import` command. We added a temporary file `terraform/local/platform/import.tf`:

```hcl
import {
  to = module.platform.kubernetes_namespace_v1.app["taskapi-staging"]   # the address in OUR code
  id = "taskapi-staging"                                                 # the real object's ID (for a namespace: its name)
}
```
```
  # module.platform.kubernetes_namespace_v1.app["taskapi-staging"] will be updated in-place
  # (imported from "taskapi-staging")
  ~ resource "kubernetes_namespace_v1" "app" {
        id                               = "taskapi-staging"
      ~ metadata {
          + labels           = {
              + "app.kubernetes.io/managed-by"       = "terraform"
              + "gateway-access"                     = "true"
              + "pod-security.kubernetes.io/enforce" = "restricted"
              + "pod-security.kubernetes.io/warn"    = "restricted"
            }
            name             = "taskapi-staging"
            uid              = "f048a355-ea65-4bb8-a89d-aa276584fa1f"
        }
    }

Plan: 1 to import, 0 to add, 1 to change, 0 to destroy.

module.platform.kubernetes_namespace_v1.app["taskapi-staging"]: Importing... [id=taskapi-staging]
module.platform.kubernetes_namespace_v1.app["taskapi-staging"]: Import complete [id=taskapi-staging]
module.platform.kubernetes_namespace_v1.app["taskapi-staging"]: Modifying... [id=taskapi-staging]
module.platform.kubernetes_namespace_v1.app["taskapi-staging"]: Modifications complete after 0s [id=taskapi-staging]
Apply complete! Resources: 1 imported, 0 added, 1 changed, 0 destroyed.
```
- `1 to import`: the **same** namespace (same `uid`) is adopted, not recreated. Nothing running in it would notice.
- `1 to change`: then it's brought in line with the code (the standard labels).
- After a successful import the `import` block can be deleted; the resource stays in the state.

Cleanup (back to 2 namespaces): we deleted `import.tf` and planned **without** the `-var`:
```
  # module.platform.kubernetes_namespace_v1.app["taskapi-staging"] will be destroyed
  # (because key ["taskapi-staging"] is not in for_each map)
Plan: 0 to add, 0 to change, 1 to destroy.
...
Destruction complete after 7s
```
`(because key … is not in for_each map)`: Terraform even tells you **why**. This is also the danger of
`-var` on the command line: forget it once and the plan wants to delete things. In a real repo the list lives in
a committed file, never only on someone's command line.

### Experiment D: destroy everything, rebuild from nothing

```bash
terraform -chdir=terraform/local/platform destroy -auto-approve   # layer 2 FIRST
terraform -chdir=terraform/local/cluster  destroy -auto-approve   # then layer 1
```
(`-auto-approve` = don't ask "yes?"; fine in a lab, never on shared infrastructure.)

```
Terraform will perform the following actions:
  # module.platform.helm_release.envoy_gateway will be destroyed
  # module.platform.helm_release.gateway will be destroyed
  # module.platform.helm_release.metrics_server[0] will be destroyed
  # module.platform.kubernetes_namespace_v1.app["taskapi-dev"] will be destroyed
  # module.platform.kubernetes_namespace_v1.app["taskapi-prod"] will be destroyed
Plan: 0 to add, 0 to change, 5 to destroy.
module.platform.kubernetes_namespace_v1.app["taskapi-dev"]: Destroying... [id=taskapi-dev]
module.platform.kubernetes_namespace_v1.app["taskapi-prod"]: Destroying... [id=taskapi-prod]
module.platform.helm_release.gateway: Destroying... [id=platform-gateway]
module.platform.helm_release.metrics_server[0]: Destroying... [id=metrics-server]
module.platform.helm_release.gateway: Destruction complete after 1s
module.platform.helm_release.envoy_gateway: Destroying... [id=eg]
module.platform.helm_release.metrics_server[0]: Destruction complete after 1s
module.platform.helm_release.envoy_gateway: Destruction complete after 0s
module.platform.kubernetes_namespace_v1.app["taskapi-dev"]: Still destroying... [id=taskapi-dev, 00m10s elapsed]
...
module.platform.kubernetes_namespace_v1.app["taskapi-dev"]: Destruction complete after 23s
module.platform.kubernetes_namespace_v1.app["taskapi-prod"]: Destruction complete after 23s
Destroy complete! Resources: 5 destroyed.
[platform destroy: 47s]

  # kind_cluster.this will be destroyed
Plan: 0 to add, 0 to change, 1 to destroy.
kind_cluster.this: Destroying... [id=devops-lab-]
Destroy complete! Resources: 1 destroyed.
[cluster destroy: 10s]

$ kind get clusters
No kind clusters found.
```

- **Reverse order**: `helm_release.gateway` was destroyed **before** `envoy_gateway` (it depends on it), the mirror
  of the create order.
- The namespaces took 23 s: deleting a namespace deletes **everything inside** first, including the app's Helm
  releases (pods, the database, its disk). Terraform didn't know about the app, yet it's gone: destroying the
  platform destroys what runs on it.
- **Why layer 2 first?** If you destroy the cluster first, layer 2's state still lists 5 things inside a cluster
  that no longer exists; its next `plan`/`destroy` fails trying to reach a dead API server, and you're left
  cleaning the state by hand (`terraform state rm`).

Rebuild, timed:
```bash
terraform -chdir=terraform/local/cluster  apply -auto-approve
terraform -chdir=terraform/local/platform apply -auto-approve
helm upgrade --install taskapi helm/taskapi -n taskapi-dev  -f helm/taskapi/values-dev.yaml  --wait --timeout 5m
helm upgrade --install taskapi helm/taskapi -n taskapi-prod -f helm/taskapi/values-prod.yaml --wait --timeout 6m
```
```
kind_cluster.this: Creation complete after 56s [id=devops-lab-]
Apply complete! Resources: 1 added, 0 changed, 0 destroyed.
[cluster apply: 59s]
...
Apply complete! Resources: 5 added, 0 changed, 0 destroyed.
[platform apply: 59s]
```
**The platform was back in 2 minutes**, identical. Then the app, and a new surprise.

#### 🧯 Real surprise: the laptop went to sleep → `DeadlineExceeded`
The dev install returned, more than 2 hours later:
```
Error: failed post-install: resource Job/taskapi-dev/taskapi-migrate not ready. status: Failed, message: Job Failed. failed: 1/1
```
Investigation:
```bash
date                                                     # Sun Nov 29 21:33:03 CET 2026   ← we started at ~19:17!
kubectl -n taskapi-dev get job taskapi-migrate \
  -o jsonpath='{range .status.conditions[*]}{.type}={.status} {.reason}: {.message}{"\n"}{end}'
```
```
FailureTarget=True DeadlineExceeded: Job was active longer than specified deadline
Failed=True DeadlineExceeded: Job was active longer than specified deadline
```
The laptop **slept for 2 hours** while the brand-new cluster was still downloading `postgres:17-alpine` (a new
cluster has an empty image cache: every image is downloaded again). The migration Job has
`activeDeadlineSeconds: 300` (Step 3.9: a migration that runs > 5 min is stuck). Kubernetes counts **wall-clock
time**, sleep included → the Job was failed as "too slow" the moment the laptop woke up.

Fix: nothing to repair in the code. Re-run the same command; the `pre-upgrade` hook creates a fresh Job:
```
$ helm upgrade --install taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --wait --timeout 5m
STATUS: deployed
REVISION: 2
$ helm history taskapi -n taskapi-dev
REVISION  STATUS      DESCRIPTION
1         superseded  Release "taskapi" failed: failed post-install: resource Job/taskapi-dev/taskapi-migrate not ready. ...
2         deployed    Upgrade complete
$ curl -s -X POST http://taskapi-dev.localhost:8090/tasks -H 'content-type: application/json' -d '{"title":"dev works"}'
{"id":1,"title":"dev works","done":false,"created_at":"2026-11-29T20:35:26.415044Z"}
$ terraform -chdir=terraform/local/cluster plan  | grep 'No changes'
No changes. Your infrastructure matches the configuration.
$ terraform -chdir=terraform/local/platform plan | grep 'No changes'
No changes. Your infrastructure matches the configuration.
```
> 💡 Long Terraform/Helm runs on a laptop: plug it in and stop it from sleeping, or expect timeouts.

And one more check after the rebuild: `curl -s http://taskapi.localhost:8090/tasks` returned `[]`. The
"Learn Terraform" task we created on prod in Step 4.8 is **gone**: destroying the cluster destroyed the database
disk with it. The platform is rebuilt from code; **data is not code**. On Azure (Phase 8) the database lives
*outside* the cluster (managed PostgreSQL, with backups) exactly so it survives this.

### What these experiments teach
| Experiment | Lesson |
|---|---|
| A Drift | Hand changes break things silently; `plan` finds them; **fix the code, not the cluster** |
| B Replace | Always read `Plan: … to destroy` and `# forces replacement` before applying |
| C Import | Existing things are adopted with `import` blocks, previewed by `plan` |
| D Destroy/rebuild | The platform is cattle: 2 minutes from nothing. Data isn't: keep it outside what you destroy |

---

## Step 4.10: Terraform in CI

### 🎯 Objective
Every pull request checks the Terraform code automatically, exactly like the app code: **format, validity,
best practices, security**. No cluster and no cloud credentials needed.

### The job: [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) → `terraform`

```yaml
  terraform:
    name: Terraform (fmt, validate, tflint, Trivy)
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - name: terraform fmt -check (style)
        run: docker run --rm -v "$PWD:/src" -w /src "$TERRAFORM_IMAGE" fmt -check -recursive -diff terraform
      - name: terraform validate (each root module)
        run: |
          for dir in terraform/local/cluster terraform/local/platform; do
            docker run --rm -v "$PWD:/src" -w "/src/$dir" -e TF_DATA_DIR=/tmp/tfdata -e TF_IN_AUTOMATION=1 \
              --entrypoint sh "$TERRAFORM_IMAGE" -c \
              "terraform init -backend=false -input=false -lockfile=readonly && terraform validate"
          done
      - name: tflint (best practices)
        run: docker run --rm -v "$PWD:/data" -w /data "$TFLINT_IMAGE" --chdir=terraform --recursive --config=/data/terraform/.tflint.hcl
      - name: Trivy config (IaC misconfigurations, HIGH/CRITICAL)
        run: docker run --rm -v "$PWD:/src" "$TRIVY_IMAGE" config --severity HIGH,CRITICAL --exit-code 1 /src/terraform
```

Line by line:

| Piece | Meaning |
|---|---|
| `TERRAFORM_IMAGE: hashicorp/terraform:1.17.2` (in `env:`) | Terraform **in a container**, pinned to the same version as your laptop. Same pattern as hadolint/gitleaks/Trivy in Phase 2 |
| `TFLINT_IMAGE: ghcr.io/terraform-linters/tflint:v0.66.0` | v0.66.0 was released 8 Nov 2026 (3 weeks before we used it) |
| `fmt -check -recursive -diff terraform` | every `.tf` under `terraform/` must be formatted; shows the diff if not |
| `for dir in …` | `validate` runs per **root module** (the module is validated through its caller) |
| `--entrypoint sh … -c "A && B"` | the image's entrypoint is `terraform`; we replace it with a shell to run 2 commands in **one** container |
| `init -backend=false` | download providers/modules but **don't touch any state** (CI has none, and needs none) |
| `-input=false` | never wait for keyboard input (CI has no keyboard: it would hang) |
| `-lockfile=readonly` | ⭐ fail if the lock file doesn't match `versions.tf`. Catches "bumped a version, forgot to commit the lock file" |
| `TF_DATA_DIR=/tmp/tfdata` | put `.terraform/` inside the container (thrown away), not in your checkout |
| `TF_IN_AUTOMATION=1` | shorter output, no "now run terraform plan" hints |
| `tflint --recursive --config=/data/…` | lint every folder with **one** shared config |
| `trivy config` | Trivy's **misconfiguration** scanner (not `vuln` like Phase 2): known-insecure settings in Terraform, Helm, Kubernetes YAML, Dockerfiles |

It runs **in parallel** with the other jobs (no `needs:`): it shares nothing with the app.

### File: [`terraform/.tflint.hcl`](../terraform/.tflint.hcl)
`validate` says the code is **correct**; TFLint says it is **good**:

```hcl
config {
  call_module_type = "local"        # also lint modules we call, with the caller's values
}
plugin "terraform" {
  enabled = true
  preset  = "recommended"           # HashiCorp's style guide rules; bundled, no download
}
rule "terraform_documented_variables" { enabled = true }
rule "terraform_documented_outputs"   { enabled = true }
rule "terraform_typed_variables"      { enabled = true }
rule "terraform_naming_convention"    { enabled = true }
rule "terraform_standard_module_structure" { enabled = true }
```

### 🧪 Proof that TFLint catches things
We added a bad variable on purpose to `terraform/local/cluster/variables.tf`:

```hcl
variable "Region" {
  default = "westeurope"
}
```
```
4 issue(s) found:

Notice: `Region` variable has no description (terraform_documented_variables)
  on terraform/local/cluster/variables.tf line 57:
Warning: `Region` variable has no type (terraform_typed_variables)
Warning: [Fixable] variable "Region" is declared but not used (terraform_unused_declarations)
Notice: variable name `Region` must match the following format: snake_case (terraform_naming_convention)
[exit 2]
```
Four problems from four lines, exit code 2 → the CI job turns red. We removed the variable again: no issues.
`terraform validate` passes this code (it's legal HCL); only the linter sees the problems.

### ⌨️ Run the same checks locally

```bash
bash scripts/ci-local.sh terraform      # only the Terraform checks (~1 min)
bash scripts/ci-local.sh                # everything, 9 steps
```

### 📤 Output

```
==> 9/9 Terraform: fmt, validate, tflint, Trivy config
fmt: ok
terraform/local/cluster: Success! The configuration is valid.
terraform/local/platform: Success! The configuration is valid.
tflint: no issues

Report Summary

┌─────────────────────────────────────────────────────────────────────┬───────────┬───────────────────┐
│                               Target                                │   Type    │ Misconfigurations │
├─────────────────────────────────────────────────────────────────────┼───────────┼───────────────────┤
│ local/cluster                                                       │ terraform │         0         │
├─────────────────────────────────────────────────────────────────────┼───────────┼───────────────────┤
│ local/platform                                                      │ terraform │         0         │
├─────────────────────────────────────────────────────────────────────┼───────────┼───────────────────┤
│ modules/k8s-platform/charts/platform-gateway/templates/gateway.yaml │   helm    │         0         │
└─────────────────────────────────────────────────────────────────────┴───────────┴───────────────────┘

Terraform checks passed locally.
```

Note Trivy found and scanned the **Helm template** inside the module too (`Type: helm`), not only `.tf` files.

### 🧯 Real surprise #1: Trivy scanned a saved plan
The first local Trivy run listed one more target:

```
│ .                                                                   │ terraformplan-snapshot │         0         │
```
That's the `tfplan` file from Step 4.5, left in `terraform/local/cluster/`. Trivy recognizes saved plans and
scans them. Not a problem in CI (a fresh checkout has no `tfplan`), but locally it's not part of the code, so
`ci-local.sh` passes `--skip-files '**/tfplan'`. It's also a reminder that **saved plans contain real values**:
another reason they're git-ignored.

### 🧯 Real surprise #2: `docker pull` from GHCR → `denied`
The first time `ci-local.sh` needed the TFLint image:

```
Unable to find image 'ghcr.io/terraform-linters/tflint:v0.66.0' locally
docker: Error response from daemon: error from registry: denied
```
The image is **public** and the tag exists (we checked GHCR's tag list: `"v0.64.0" "v0.65.0" "v0.66.0"`). So why
denied? Docker sends **saved credentials** for `ghcr.io` if it has any, and GHCR rejects an expired token
instead of falling back to anonymous. Proof: the same pull with an empty Docker config works:

```bash
D=$(mktemp -d); DOCKER_CONFIG=$D docker pull ghcr.io/terraform-linters/tflint:v0.66.0; rm -rf "$D"
```
```
Digest: sha256:65b9944a9274c4989492c1d79998c2801664bf8a55fddb4bd3a9e6d73a006ddc
Status: Downloaded newer image for ghcr.io/terraform-linters/tflint:v0.66.0
```
`~/.docker/config.json` showed `"credsStore": "desktop.exe"`: the login lives in Docker Desktop's credential
store (Windows Credential Manager), probably from an old `docker login ghcr.io`.

👤 **Fix (once):** `docker logout ghcr.io` in Ubuntu. Public images then pull anonymously. Log in again
(with a fresh token) only when you need to push.

### 🧯 Real surprise #3: the full `ci-local.sh` failed at gitleaks, and not because of Phase 4
Running the **whole** local pipeline (`bash scripts/ci-local.sh`) before committing:

```
==> 4/9 gitleaks (git history)
INF 39 commits scanned.
WRN leaks found: 1
```
With `--verbose` (output redacted by gitleaks itself):
```
RuleID:      generic-api-key
File:        docs/01-app-docker.md
Line:        862
Commit:      b7991c1e4c2e108cf771d7903cb9a409f61c116a
```
Which branch is that commit on?
```bash
git branch -a --contains b7991c1
git merge-base --is-ancestor b7991c1 feat/phase4-terraform && echo yes || echo no
```
```
  phase-3-kubernetes
no
```
Only on an **old local branch** (`phase-3-kubernetes`, already squash-merged as PR #8 and never on GitHub with
that commit). `gitleaks git` scans **every local branch** (39 commits); CI only has what's on GitHub. Our branch
alone is clean:
```bash
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 git /repo --no-banner --redact --log-opts="feat/phase4-terraform"
```
```
INF 22 commits scanned.
INF no leaks found
```
👤 **Your decision:** look at line 862 of that old commit (`git show b7991c1:docs/01-app-docker.md | sed -n 862p`).
If it's a realistic-looking example password in an old draft, the branch is not needed anymore (its work is in
`main` through PR #8): `git branch -D phase-3-kubernetes`. If it was ever a **real** password, change that password.
Lesson: old local branches keep old content alive, and local scanners find it.

### 👤 GitHub web UI: see the new check, then make it required

After you push the branch and open the PR (see [git-github-basics](git-github-basics.md) / Phase 2's PR
workflow), the PR page lists **8** CI checks instead of 7: the new one is
**CI / Terraform (fmt, validate, tflint, Trivy)**.

It is **not required yet**: the `protect-main` ruleset (Step 2.11) only knows the 7 old names. To make it a gate:

1. Open <https://github.com/valinfernanda/devops-project/settings/rules> (signed in).
2. Click the ruleset **`protect-main`**.
3. Scroll to **Require status checks to pass** → **Add checks**.
4. Type `Terraform` → click **Terraform (fmt, validate, tflint, Trivy)**.
   (It only appears **after it has run once**, e.g. on this PR.)
5. Click **Save changes** at the bottom.

✅ Verify (no sign-in needed):
```bash
curl -s https://api.github.com/repos/valinfernanda/devops-project/rules/branches/main | grep -o '"context": "[^"]*"'
```
should list 8 contexts, including `"context": "Terraform (fmt, validate, tflint, Trivy)"` (GitHub puts a space after the colon; see docs/05 Step 5.9).

> 🧯 If you get stuck: the check name must match **exactly** (it's the job's `name:`). If you rename the job
> later, the ruleset keeps waiting for the old name and **every PR stays blocked** ("Expected — Waiting for
> status to be reported"). Update the ruleset in the same PR.

### Dependabot for Terraform: [`.github/dependabot.yml`](../.github/dependabot.yml)

```yaml
  - package-ecosystem: terraform
    directories:
      - /terraform/local/cluster
      - /terraform/local/platform
    schedule:
      interval: weekly
    groups:
      terraform-providers:
        patterns: ["*"]
```
Every week Dependabot checks the providers in both root modules and opens **one** PR (grouped) that bumps the
`= x.y.z` pins **and** the lock file. Expect a first PR soon after merging: *kubernetes 3.5.0 → 3.6.0*. It goes
through the whole CI, including this new job. 👤 On GitHub: **Insights → Dependency graph → Dependabot** shows
the new `terraform` entries and when they last ran.

---

## Step 4.11: State, deeper

### 🎯 Objective
Know what the state file is, why it's a **secret**, and how real teams store it.

### What's inside?

```bash
terraform -chdir=terraform/local/platform state list
```
```
data.terraform_remote_state.cluster
module.platform.helm_release.envoy_gateway
module.platform.helm_release.gateway
module.platform.helm_release.metrics_server[0]
module.platform.kubernetes_namespace_v1.app["taskapi-dev"]
module.platform.kubernetes_namespace_v1.app["taskapi-prod"]
```
One line per **address**: everything Terraform owns in this layer. The app's Helm releases are not there: not
Terraform's.

```bash
terraform -chdir=terraform/local/platform state show 'module.platform.kubernetes_namespace_v1.app["taskapi-dev"]'
```
(single quotes: otherwise bash eats the `"` and the `[ ]`)
```
# module.platform.kubernetes_namespace_v1.app["taskapi-dev"]:
resource "kubernetes_namespace_v1" "app" {
    id                               = "taskapi-dev"
    wait_for_default_service_account = false

    metadata {
        generation       = 0
        labels           = {
            "app.kubernetes.io/managed-by"       = "terraform"
            "gateway-access"                     = "true"
            "pod-security.kubernetes.io/enforce" = "restricted"
            "pod-security.kubernetes.io/warn"    = "restricted"
        }
        name             = "taskapi-dev"
        resource_version = "2352"
        uid              = "0c90e238-381e-436c-9b08-4549b1869f90"
    }
}
```
What Terraform **remembers** about the object: the values from your code **plus** what only the cluster knew
(`uid`, `resource_version`). The `uid` is how it knows that "taskapi-dev" is still *the same* namespace.

The raw file is JSON:
```bash
head -c 300 terraform/local/platform/terraform.tfstate
```
```
{
  "version": 4,
  "terraform_version": "1.17.2",
  "serial": 14,
  "lineage": "ab98384f-6cbf-652b-2f0a-114d6979e4c0",
  "outputs": {
    "app_namespaces": {
      "value": [
        "taskapi-dev",
        "taskapi-prod"
      ],
```
| Field | Meaning |
|---|---|
| `version: 4` | format of the state file itself |
| `terraform_version` | the Terraform that last wrote it (an older Terraform refuses newer state) |
| `serial: 14` | increases on **every** write (14 applies/refreshes so far, the experiments included). Remote backends use it to refuse an older copy overwriting a newer one |
| `lineage` | random ID created with the state: stops you from accidentally pushing a **different** project's state over this one |

And the secret part, proven without printing it (only the first line of the key):
```bash
terraform -chdir=terraform/local/cluster output
grep -o '"client_key": "-----BEGIN [A-Z ]*-----' terraform/local/cluster/terraform.tfstate
```
```
client_certificate = <sensitive>
client_key = <sensitive>
cluster_ca_certificate = <sensitive>
cluster_name = "devops-lab"
endpoint = "https://127.0.0.1:44497"
...
"client_key": "-----BEGIN RSA PRIVATE KEY-----
```
`terraform output` hides it; the file **contains it in plain text**. Whoever has this file is cluster-admin.

After a destroy the files stay, nearly empty, plus a **backup** of the previous version:
```
$ ls terraform/local/cluster/ | grep -E 'config|tfstate'
devops-lab-config
terraform.tfstate
terraform.tfstate.backup
```
(`devops-lab-config` stays too: the provider doesn't delete the kubeconfig file it wrote. It's git-ignored.)

### Why the state must never be in Git
1. **Secrets in plain text**: layer 1's state holds the cluster's admin **private key** (`client_key`). Helm
   release values, database passwords on Azure… all end up in state.
2. **Conflicts**: two people applying with two copies of the state = two different "truths". Terraform would
   try to create things that already exist (exactly our real error #1), or delete things it thinks are extra.

### Remote backends and locking (preview of Phase 8)

| | `local` backend (now) | `azurerm` backend (Phase 8) |
|---|---|---|
| Where | `terraform.tfstate` next to the code | a blob in an Azure Storage Account |
| Shared with the team / CI | ❌ | ✅ |
| Locking (one apply at a time) | only on this machine | ✅ blob lease: a 2nd apply waits/fails |
| Encrypted at rest, access control | ❌ your disk | ✅ Azure RBAC + encryption |
| History / recovery | ❌ (one `.backup` file) | ✅ blob versioning |

Changing the backend later is one block in `versions.tf` + `terraform init -migrate-state`.

### Golden rules
- Never edit `terraform.tfstate` by hand. Use `terraform state …` commands (`list`, `show`, `mv`, `rm`).
- Never delete it while the things it describes still exist: Terraform would forget them (and try to create
  duplicates).
- Change things **through code**, not by hand. Hand changes = drift (Experiment A).

---

## 🧯 Troubleshooting: symptom → first command

| Symptom | First command | Typical cause |
|---|---|---|
| Anything weird | `terraform validate`, then `plan` | Read the **first** error; Terraform errors point to file + line |
| `Error: Inconsistent dependency lock file` | `terraform init -upgrade` | Version changed in `versions.tf`; commit the new lock file |
| `Module not installed` | `terraform init` | You added/moved a `module` block |
| `node(s) already exist for a cluster …` | `kind get clusters` | Cluster made outside Terraform (Step 4.5) |
| `resource … doesn't support import` | — | That resource type can't be adopted; recreate it with Terraform |
| `Unable to read "../cluster/terraform.tfstate"` / `Unsupported attribute` on `local.cluster.*` | `terraform -chdir=terraform/local/cluster output` | Layer 1 not applied yet (or destroyed): apply layer 1 first |
| `Kubernetes cluster unreachable` / `connection refused` in layer 2 | `docker ps \| grep devops-lab` | Cluster containers stopped (Docker Desktop restarted?) |
| `Saved plan is stale` | `terraform plan -out=tfplan` | State changed after planning: plan again |
| `Error: Invalid value for variable` | read the message | A `validation` rule refused the value |
| `docker: … error from registry: denied` (public image) | `docker logout ghcr.io` | Expired saved login (Step 4.10) |
| `apply` was killed; next apply says "already exists" | `terraform state list` vs `kind get clusters` | Orphan: created but never saved in state (Step 4.5, mistake #3) |
| `Error acquiring the state lock` | wait; then `terraform force-unlock <ID>` | Another apply is running, or a remote lock survived a crash (local locks free themselves) |
| `API did not recognize GroupVersionKind … (CRD may not be installed)` | — | `kubernetes_manifest` of a CRD-based object on a fresh cluster (Step 4.7) |
| `another operation (install/upgrade/rollback) is in progress` (Helm) | `helm history <rel> -n <ns>` | Killed Helm left `pending-*`: rollback, or uninstall if revision 1 (Step 4.8) |
| Helm hook Job `DeadlineExceeded` | `kubectl get job <j> -o yaml` → `status.conditions` | Slow image pulls / laptop sleep vs `activeDeadlineSeconds`: re-run (Step 4.9 D) |
| New untracked file after first apply | `git status`, `git check-ignore -v <file>` | Provider wrote a file (kubeconfig!): ignore it before any `git add` (Step 4.5) |
| CI `terraform fmt -check` fails | `terraform fmt -recursive terraform` | Unformatted file: fix locally, commit |
| CI `-lockfile=readonly` fails | `terraform init -upgrade` locally | Lock file not committed / outdated |
| PR blocked "Waiting for status to be reported" | Settings → Rules → `protect-main` | Required check name doesn't match the job `name:` |

---

## ✅ Phase 4 summary

**What you have now**
- The whole platform **as code**, in 2 layers: `terraform/local/cluster` (kind, 3 nodes, digest-pinned image)
  and `terraform/local/platform` (Envoy Gateway, metrics-server, app namespaces with their security labels,
  the shared Gateway). Rebuilt from nothing in **~2 minutes** (Experiment D).
- A **reusable module** (`terraform/modules/k8s-platform`) with every cluster-specific choice as an input:
  ready to be called for AKS in Phase 8.
- Pinned Terraform/provider versions + committed **lock files**; inputs checked by **validation** rules.
- The app deployed **unchanged** on top (Helm), with a clear boundary: Terraform = platform, app pipeline = apps.
- A **CI job** (fmt, validate with a read-only lock file, TFLint, Trivy config), the same checks in
  `scripts/ci-local.sh terraform`, and Dependabot for providers.

**Concepts you met**
IaC, declarative vs imperative · HCL blocks/arguments/references · provider, resource, data source · variables
(types, defaults, validation, tfvars, `TF_VAR_`), locals, outputs, `sensitive` · `init`/`fmt`/`validate`/
`plan -out`/`apply`/`destroy` · plan symbols `+ ~ - -/+`, `(known after apply)`, `forces replacement` · state,
serial/lineage, backup, locking, `state list/show` · lock file, version constraints, `h1:`/`zh:` hashes · root vs
child modules, `source`, `path.module` · `count` vs `for_each`, `dynamic` blocks, `for` expressions,
conditional expression · dependency graph, `depends_on`, parallelism · layers + `terraform_remote_state` ·
provider configuration from another layer · Helm releases from Terraform (`helm_release`, `atomic`, `values` via
`yamlencode`) · the CRD-at-plan-time trap · drift · import blocks · `prevent_destroy` · remote backends (preview)
· TFLint, Trivy misconfiguration scanning · Helm's `pending-install` lock · Job `activeDeadlineSeconds`

**Real problems we found and fixed**
1. **The hand-made Phase 3 cluster blocked `apply`** (`node(s) already exist`): `plan` only compares with
   Terraform's own state → hand-made things are invisible to it (Step 4.5).
2. **The kind provider can't import** (`doesn't support import`) → the lab cluster is recreated by Terraform
   instead (cattle, not pets) (Step 4.5).
3. **We killed `apply` halfway** → an orphan cluster outside the state, plus a leftover lock note. Deleted the
   orphan, applied again. Rule: **one Ctrl+C**, never kill Terraform (Step 4.5).
4. **The kind provider wrote a kubeconfig with the admin key into the repo folder** (`devops-lab-config`), not
   covered by `.gitignore` → new ignore rule; always read `git status` after a new provider's first apply (Step 4.5).
5. **`kubernetes_manifest` can't plan objects whose CRD doesn't exist yet** (`API did not recognize
   GroupVersionKind`), even with `depends_on` → the front-door objects are a tiny local Helm chart (Step 4.7).
6. **We killed `helm --wait` halfway** → release stuck in `pending-install`, `another operation … is in progress`
   → `helm uninstall` + install; the chart's `resource-policy: keep` saved the password, the PVC kept the data (Step 4.8).
7. **The laptop slept during a rebuild** → migration Job `DeadlineExceeded` (wall-clock deadline) → re-ran the same
   `helm upgrade --install` (Step 4.9 D).
8. **Trivy scanned a leftover saved plan** (`terraformplan-snapshot`) → skipped in `ci-local.sh`; plans are
   git-ignored because they contain real values (Step 4.10).
9. **`docker pull` of a public GHCR image → `denied`** because of an expired saved `ghcr.io` login in Docker
   Desktop's credential store → `docker logout ghcr.io` (Step 4.10).
10. **`helm template` printed an empty document** (a leading `---` after a comment) → removed (Step 4.6).
11. Behind the scenes, while building this phase: a `git worktree` created from **Windows** Git writes Windows
   paths (`C:/Users/…`) into its `.git` file, which **WSL's Git can't read**. Switching it to relative paths
   (`git worktree repair --relative-paths`, Git 2.48+) added the repository setting
   `extensions.relativeWorktrees`, and WSL's older Git 2.34 then refused the **whole** repository
   (`fatal: unknown repository extension found: relativeworktrees`). We undid it at once
   (`git worktree repair --no-relative-paths`, `git config --unset extensions.relativeWorktrees`,
   `core.repositoryformatversion 0`). **Lesson:** if two Git versions (Windows + WSL) share one repository,
   don't turn on features the older one doesn't know.

**Redo-it-yourself checklist** (without looking at the steps)
1. Explain `init`, `plan`, `apply`, `destroy` and what the state is, in your own words.
2. Write a root module with pinned providers (`required_providers`), a local backend, and commit its lock file.
3. Write a variable with a type, a default and a `validation` rule; make the plan fail on purpose with `-var`.
4. Create the kind cluster with Terraform; read the plan aloud; apply; prove "No changes" afterwards.
5. Write a module with no provider blocks; call it from a second layer that reads the first layer's outputs
   with `terraform_remote_state`.
6. Install a Helm chart with `helm_release` and a namespace with `kubernetes_namespace_v1` + `for_each`.
7. Make drift with `kubectl label`, find it with `plan`, fix it with `apply`.
8. Find a change that `forces replacement` and explain what would be lost.
9. Create something by hand and adopt it with an `import` block.
10. Destroy both layers in the right order, rebuild, and time it; say what did **not** come back.
11. Run `bash scripts/ci-local.sh terraform`; break a rule on purpose and watch TFLint catch it.

**Clean up / start again**

```bash
terraform -chdir=terraform/local/platform destroy     # layer 2 first (type "yes" after reading the plan)
terraform -chdir=terraform/local/cluster destroy      # then layer 1
terraform -chdir=terraform/local/cluster apply        # rebuild: layer 1…
terraform -chdir=terraform/local/platform apply       # …then layer 2, then the app with helm (Step 4.8)
```

> ⚠️ Don't mix Phase 3's `bash scripts/k8s-up.sh` with this: it would `helm upgrade` the same releases outside
> Terraform (drift). To practise Phase 3 by hand, destroy both Terraform layers first, then run the script.

**Next → Phase 5: Ansible.** Terraform creates infrastructure; **Ansible configures machines**. We'll create local
VMs with Multipass, then use Ansible playbooks to install and configure k3s on them: the "servers you have to
log into" side of DevOps that Kubernetes-as-a-container (kind) hides.
