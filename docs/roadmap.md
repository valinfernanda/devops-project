# 🗺️ Roadmap: the order to build this project, from zero to the cloud

**One sentence:** every phase makes **one more thing automatic**: Phase 1 packages the app, Phase 2 checks its
quality, Phase 3 runs and heals it, Phase 4 creates the cluster, Phase 5 prepares machines, Phase 6 deploys,
Phase 7 watches it, and Phase 8 moves all of it to a real cloud.

Each phase builds on the one before it. Skipping ahead works badly: Kubernetes needs an image (Phase 1), the image
comes from CI (Phase 2), Argo CD deploys a Helm chart (Phase 3), and so on.

## The whole path in one picture

```mermaid
flowchart TB
    subgraph P0["🧰 Phase 0: prepare the laptop"]
        direction LR
        s0["💻 WSL + Docker Desktop<br/>+ tools (kind, kubectl, helm)"]
    end

    subgraph P1["📦 Phase 1: package the app"]
        direction LR
        s1["🔍 1. Collect facts<br/>from the code"] --> s2["📌 2. Lock library<br/>versions"] --> s3["🐳 3. Dockerfile →<br/>test the image alone"] --> s4["🧩 4. Compose + .env →<br/>test the stack"]
    end

    subgraph P2["🤖 Phase 2: check quality automatically (CI)"]
        direction LR
        s5["🧪 5. Check on the<br/>laptop first"] --> s6["⚙️ 6. ci.yml → push →<br/>image to GHCR"] --> s7["🔒 7. Lock main<br/>(ruleset)"] --> s8["🌿 8. Work through<br/>branch + PR"]
    end

    subgraph P3["☸️ Phase 3: run it on Kubernetes"]
        direction LR
        s9["🏗️ 9. Create the<br/>cluster (kind)"] --> s10["📄 10. Install the app<br/>with kubectl"] --> s11["🚪 11. Front door<br/>(Gateway + Envoy)"] --> s12["💥 12. Break things<br/>on purpose (A–G)"] --> s13["🎁 13. Our own<br/>Helm chart"]
    end

    subgraph P4["🏛️ Phase 4: the cluster as code (Terraform)"]
        direction LR
        s14["📜 14. init → plan<br/>→ apply"] --> s15["🖥️ 15. Cluster<br/>layer"] --> s16["🧱 16. Platform<br/>layer"] --> s17["🔁 17. Terraform<br/>in CI + state"]
    end

    subgraph P5["🔧 Phase 5: configure machines (Ansible)"]
        direction LR
        s18["🖥️ 18. Real VMs<br/>on the laptop"] --> s19["🛡️ 19. Harden them<br/>(SSH, firewall)"] --> s20["☸️ 20. k3s cluster<br/>on the VMs"] --> s21["🚀 21. Deploy the app<br/>+ Ansible in CI"]
    end

    subgraph P6["🔄 Phase 6: Git deploys for us (Argo CD)"]
        direction LR
        s22["🐙 22. Install<br/>Argo CD"] --> s23["📁 23. The gitops/<br/>folder"] --> s24["🩹 24. Argo takes over<br/>dev + prod"] --> s25["⬆️ 25. CI → dev,<br/>PR → prod"]
    end

    subgraph P7["📈 Phase 7: watch it (monitoring)"]
        direction LR
        s26["📏 26. The app measures<br/>itself (/metrics)"] --> s27["📊 27. Prometheus +<br/>Grafana + Loki"] --> s28["🔔 28. Alerts"] --> s29["🚨 29. Dashboards +<br/>2 real incidents"]
    end

    subgraph P8["☁️ Phase 8: a real cloud (Azure: code ready, sprint next)"]
        direction LR
        s30["🎟️ 30. Azure<br/>free trial"] --> s31["🏗️ 31. Terraform<br/>→ AKS"] --> s32["🔀 32. Move everything<br/>over"] --> s33["🧹 33. Tear it down<br/>(no bill)"]
    end

    P0 ==> P1 ==> P2 ==> P3 ==> P4 ==> P5 ==> P6 ==> P7 ==> P8

    classDef app fill:#E1F5EE,stroke:#0F6E56,color:#04342C
    classDef ci fill:#E6F1FB,stroke:#185FA5,color:#042C53
    classDef k8s fill:#FAEEDA,stroke:#854F0B,color:#412402
    classDef infra fill:#EEEDFE,stroke:#534AB7,color:#26215C
    classDef ops fill:#FBEAF0,stroke:#993556,color:#4B1528
    classDef cloud fill:#F1EFE8,stroke:#5F5E5A,color:#2C2C2A,stroke-dasharray:4 3
    class s0,s1,s2,s3,s4 app
    class s5,s6,s7,s8 ci
    class s9,s10,s11,s12,s13 k8s
    class s14,s15,s16,s17,s18,s19,s20,s21 infra
    class s22,s23,s24,s25,s26,s27,s28,s29 ops
    class s30,s31,s32,s33 cloud
```

🟩 the app · 🟦 CI · 🟧 Kubernetes · 🟪 infrastructure (Terraform, Ansible) · 🟥 operations (deploy, monitoring) ·
⬜ dashed = planned, no guide yet.

## Every step, and where to read it

| # | Step | Why at this point | Read |
|---|---|---|---|
| 0 | 💻 Prepare the laptop | Every later tool runs here | [00-setup.md](00-setup.md) |
| 1 | 🔍 Collect facts from the code: language + version, libraries, start command + port, env vars, which database | You can't write a Dockerfile before you know what the app needs | [01](01-app-docker.md), Step 1.1–1.4 |
| 2 | 📌 Lock library versions: `requirements.in` → `pip-compile` → `requirements.txt` | Same versions on the laptop, in CI and in production | [01](01-app-docker.md), Step 1.5 |
| 3 | 🐳 Dockerfile → test the image alone (small, not root, `/health`, stops fast, unit tests) | The Dockerfile packages **the app itself**; prove it works before connecting anything | [01](01-app-docker.md), Step 1.6–1.9 |
| 4 | 🧩 `compose.yaml` + `.env.example` + `.env` → test the stack | Compose **connects** the app to the database and gives it settings; `.env` holds the real password and never enters Git | [01](01-app-docker.md), Step 1.10–1.14 |
| 5 | 🧪 Check on the laptop first: `scripts/ci-local.sh` | Find mistakes before anyone else sees them | [02](02-ci.md), Step 2.2–2.9 |
| 6 | ⚙️ `ci.yml` → push → wait for one run; the image goes to GHCR | A check must have run once before GitHub lets you require it | [02](02-ci.md), Step 2.10 |
| 7 | 🔒 Lock `main` with a ruleset (the 7 checks must be green) | Nothing broken can reach `main` any more | [02](02-ci.md), Step 2.11 |
| 8 | 🌿 Work through branch + PR | The daily way of working from now on | [02](02-ci.md), Step 2.12–2.14 |
| 9 | 🏗️ Create the cluster with kind (3 nodes, laptop 8090 → node 30080) | Kubernetes needs a place to run | [03](03-kubernetes-helm.md), Step 3.2 |
| 10 | 📄 Install the app with `kubectl`: Namespace + ConfigMap + Secret → Postgres → migrate Job → API | By hand first, so you know what every file does | [03](03-kubernetes-helm.md), Step 3.3–3.6 |
| 11 | 🚪 Front door: `helm install eg` → `gateway.yaml` → HTTPRoute | Make the app reachable from the browser | [03](03-kubernetes-helm.md), Step 3.7 |
| 12 | 💥 Break things on purpose (experiments A–G) | Prove every setting does what we claim | [03](03-kubernetes-helm.md), Step 3.8 |
| 13 | 🎁 Our own Helm chart (dev + prod) | One package instead of many files, two environments from one chart | [03](03-kubernetes-helm.md), Step 3.9 |
| 14 | 📜 Terraform basics: `init` → `plan` → `apply` | Describe infrastructure as code instead of typing commands | [04](04-terraform.md), Step 4.1–4.3 |
| 15 | 🖥️ The cluster layer | The kind cluster itself, created by Terraform | [04](04-terraform.md), Step 4.4–4.5 |
| 16 | 🧱 The platform layer (Envoy Gateway, namespaces, metrics-server) | Everything the apps share, in one reusable module | [04](04-terraform.md), Step 4.6–4.8 |
| 17 | 🔁 Break it on purpose, Terraform in CI, state | Check infrastructure changes like code changes | [04](04-terraform.md), Step 4.9–4.11 |
| 18 | 🖥️ Real VMs on the laptop (Multipass) + the control node | Ansible configures machines, so we need machines | [05](05-ansible.md), Step 5.1–5.4 |
| 19 | 🛡️ `provision.yml`: base packages, SSH hardening, firewall | A secure base before anything runs on it | [05](05-ansible.md), Step 5.5 |
| 20 | ☸️ `k3s.yml`: a Kubernetes cluster on the VMs | The same app on "real servers" instead of kind | [05](05-ansible.md), Step 5.6 |
| 21 | 🚀 `deploy-app.yml` + Ansible in CI | Deploy and check it automatically | [05](05-ansible.md), Step 5.7–5.9 |
| 22 | 🐙 Install Argo CD (with Terraform) | A program inside the cluster that reads Git | [06](06-argocd.md), Step 6.1–6.2 |
| 23 | 📁 The `gitops/` folder | Git describes what should run in dev and prod | [06](06-argocd.md), Step 6.3 |
| 24 | 🩹 Argo CD takes over dev + prod | Self-heal: no more drift between Git and the cluster | [06](06-argocd.md), Step 6.4–6.6 |
| 25 | ⬆️ CI deploys to dev, a reviewed PR promotes to prod | Merge = deploy, revert = rollback | [06](06-argocd.md), Step 6.7–6.9 |
| 26 | 📏 The app measures itself (`/metrics`) | You can't watch what isn't measured | [07](07-monitoring.md), Step 7.2 |
| 27 | 📊 Prometheus + Grafana + Loki (installed by Argo CD) | Numbers, graphs and logs in one place | [07](07-monitoring.md), Step 7.3–7.4 |
| 28 | 🔔 Alerts: rules, unit tests, Alertmanager | Get told when something breaks | [07](07-monitoring.md), Step 7.5 |
| 29 | 🚨 Dashboards (PromQL, LogQL) + 2 real incidents | Practice finding a problem from the graphs | [07](07-monitoring.md), Step 7.6–7.8 |
| 30 | 🎟️ Azure free trial ($200, 30 days) | A short sprint, only after everything works locally (all code written and validated first, 8a ✅) | [08](08-azure.md), Steps 8.2–8.3 |
| 31 | 🏗️ Terraform against Azure: VNet, AKS, ACR, Key Vault, PostgreSQL | kind is replaced by a cloud cluster (3 layers, the same platform module) | [08](08-azure.md), Steps 8.4–8.5 |
| 32 | 🔀 Move Helm, Argo CD and monitoring over | The tools stay the same, only the cluster changes (`gitops/aks`, password from Key Vault, CI copies images into ACR) | [08](08-azure.md), Steps 8.6–8.7 |
| 33 | 🧹 `terraform destroy` | Tear everything down so nothing keeps costing money (order: platform → infra → bootstrap) | [08](08-azure.md), Step 8.8 |

## Three rules of thumb behind this order

1. **Test each piece alone before connecting it.** The image alone (step 3) before Compose (step 4); the app by
   hand (step 10) before Helm (step 13); a cluster by hand (Phase 3) before Terraform (Phase 4).
2. **By hand first, then automate.** Every automation in this project replaces something you did by hand in an
   earlier phase, so you always know what the automation is doing for you.
3. **A safety net before speed.** CI and the ruleset (Phase 2) come before anything deploys automatically
   (Phase 6), and monitoring (Phase 7) comes before the real cloud (Phase 8).
