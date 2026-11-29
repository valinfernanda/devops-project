# Phase 4: Terraform (cluster and add-ons as code)

> 🎯 **Phase objective:** stop building the Kubernetes platform by typing commands. Describe it **as code**
> with **Terraform**: the 3-node kind cluster, Envoy Gateway, metrics-server, the app namespaces and the
> front door. Then `terraform plan` shows every change **before** it happens, `terraform apply` makes it
> happen, and the whole platform can be destroyed and rebuilt identically. It's the same workflow (and
> partly the same code) we'll use to build AKS on Azure in Phase 8.

**Status:** ⏳ in progress (28 Nov 2026)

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

### 📤 Output: `apply`

<!-- PENDING:cluster-apply -->
⏳ *Recorded after the apply run.*

### ✅ Verify

<!-- PENDING:cluster-verify -->
⏳ *Recorded after the apply run.*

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

### 📤 Output: `plan` + `apply`

<!-- PENDING:platform-apply -->
⏳ *Recorded after the apply run.*

### 🧯 Real error: the CRD trap (why the gateway is a Helm chart)

<!-- PENDING:crd-trap -->
⏳ *Recorded after the apply run.*

### ✅ Verify

<!-- PENDING:platform-verify -->
⏳ *Recorded after the apply run.*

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

### 📤 Output

<!-- PENDING:app -->
⏳ *Recorded after the apply run.*

### 📚 Programmer vs DevOps: what changed for the app team?
Nothing. Same chart, same values, same URLs. The app team doesn't need to know the namespace and the gateway
now come from Terraform. That's the goal of a platform: **a stable contract** (a namespace with known rules, a
Gateway called `main` in `envoy-gateway-system`) while everything under it can be rebuilt.

---

## Step 4.9: 🧪 Experiments: break things on purpose

<!-- PENDING:experiments -->
⏳ *Recorded after the apply run.* Planned:

- **A. Drift:** change a namespace label with `kubectl`, see `plan` detect it, `apply` put it back.
- **B. Replace:** `-var worker_count=3` → plan says `-/+ must be replaced` (kind can't change a running cluster).
- **C. Import:** create a namespace by hand, adopt it with an `import` block.
- **D. Destroy & rebuild:** both layers, in the right order, timed.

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
curl -s https://api.github.com/repos/valinfernanda/devops-project/rules/branches/main | grep -o '"context":"[^"]*"'
```
should list 8 contexts, including `"context":"Terraform (fmt, validate, tflint, Trivy)"`.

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

<!-- PENDING:state -->
⏳ *Commands `terraform state list` / `state show` recorded after the apply run.*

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
| CI `terraform fmt -check` fails | `terraform fmt -recursive terraform` | Unformatted file: fix locally, commit |
| CI `-lockfile=readonly` fails | `terraform init -upgrade` locally | Lock file not committed / outdated |
| PR blocked "Waiting for status to be reported" | Settings → Rules → `protect-main` | Required check name doesn't match the job `name:` |

---

## ✅ Phase 4 summary

<!-- PENDING:summary -->
⏳ *Completed after the apply run.*

**Real problems we found and fixed (so far)**
1. **The hand-made Phase 3 cluster blocked `apply`** (`node(s) already exist`): `plan` only compares with
   Terraform's own state → hand-made things are invisible to it (Step 4.5).
2. **The kind provider can't import** (`doesn't support import`) → the lab cluster is recreated by Terraform
   instead (cattle, not pets) (Step 4.5).
3. **Trivy scanned a leftover saved plan** (`terraformplan-snapshot`) → skipped in `ci-local.sh`; plans are
   git-ignored because they contain real values (Step 4.10).
4. **`docker pull` of a public GHCR image → `denied`** because of an expired saved `ghcr.io` login in Docker
   Desktop's credential store → `docker logout ghcr.io` (Step 4.10).
5. **`helm template` printed an empty document** (a leading `---` after a comment) → removed (Step 4.6).
6. Behind the scenes, while building this phase: a `git worktree` created from **Windows** Git writes Windows
   paths (`C:/Users/…`) into its `.git` file, which **WSL's Git can't read**. Switching it to relative paths
   (`git worktree repair --relative-paths`, Git 2.48+) added the repository setting
   `extensions.relativeWorktrees`, and WSL's older Git 2.34 then refused the **whole** repository
   (`fatal: unknown repository extension found: relativeworktrees`). We undid it at once
   (`git worktree repair --no-relative-paths`, `git config --unset extensions.relativeWorktrees`,
   `core.repositoryformatversion 0`). **Lesson:** if two Git versions (Windows + WSL) share one repository,
   don't turn on features the older one doesn't know.

**Next → Phase 5: Ansible.** Terraform creates infrastructure; **Ansible configures machines**. We'll create local
VMs with Multipass, then use Ansible playbooks to install and configure k3s on them: the "servers you have to
log into" side of DevOps that Kubernetes-as-a-container (kind) hides.
