# Glossary

Every technical term used in this project, in plain English, with where it first appears.
Also: **HB** = [github-handbook](github-handbook.md).
Phases: **P0** = [00-setup](00-setup.md) · **P1** = [01-app-docker](01-app-docker.md) · **P2** = [02-ci](02-ci.md) · **P3** = [03-kubernetes-helm](03-kubernetes-helm.md) · **P4** = [04-terraform](04-terraform.md) · **P5** = [05-ansible](05-ansible.md) · **P6** = [06-argocd](06-argocd.md) · **P7** = [07-monitoring](07-monitoring.md) · **P8** = [08-azure](08-azure.md) · **Git** = [git-github-basics](git-github-basics.md).
Updated every phase.

---

## A–C

| Term | Plain-English meaning | Where |
|---|---|---|
| **Action** (GitHub) | A reusable building block for workflows, e.g. `actions/checkout` | P2 2.1 |
| **actionlint** | A linter that checks GitHub Actions workflow files for mistakes | P2 2.7 |
| **Alembic** | Tool that applies versioned database changes (migrations) | P1 1.4 |
| **Alert states** | An alert rule is **inactive** (condition false), **pending** (true, but not yet for `for:` minutes), **firing** (true long enough, sent to Alertmanager), then **resolved** | P7 7.1 |
| **Alertmanager** | Receives firing alerts from Prometheus, groups them, routes them to a receiver (Slack, e-mail…), applies silences | P7 7.5 |
| **Alloy** | Grafana's collector; here it follows every pod's logs through the Kubernetes API and pushes them to Loki (replaces Promtail) | P7 7.3 |
| **Annotation** | A CI message attached to a specific file and line, shown on the PR | P2 2.14 |
| **apt** | Ubuntu/Debian's package installer (`apt-get install …`) | P0 0.4, P1 1.8 |
| **Artifact** (Phase 3+) | A file produced by a build, kept for later | — |
| **Base image** | The image a Dockerfile starts `FROM` (ours: `python:3.13-slim`) | P1 1.8 |
| **Bound parameter** | Sending a value to the database separately from the SQL text, so it can't be run as SQL | P2 2.12 |
| **Branch** | A movable label for a line of work in Git; `main` is the main line | Git §4 |
| **Branch protection / Ruleset** | GitHub rules that block direct pushes and require green checks before merging | P2 2.11 |
| **Build cache** | Docker re-uses unchanged layers instead of rebuilding them | P1 1.7–1.9 |
| **Build context** | The folder sent to Docker when building (`.` in `docker build .`) | P1 1.8 |
| **Cardinality** | How many different time series a metric has (one per combination of label values). Unbounded labels (user id, real URL path) cause a "cardinality explosion" | P7 7.1 |
| **`--cascade=orphan`** | `kubectl delete … --cascade=orphan`: delete an object but keep what it created (pods, disks). Used to recreate a StatefulSet with a changed volume template | P7 7.4 |
| **Checksum** (SHA-256) | A fingerprint of a file; if it matches the publisher's, the file is genuine | P0 0.4 |
| **CI** (Continuous Integration) | Automatically lint, test and build every change | P2 2.1 |
| **CNI** | Kubernetes networking plugin; gives every pod an IP address | P0 0.6 |
| **CodeQL** | GitHub's code analyzer that finds security bugs by following data flow | P2 2.8 |
| **Commit** | A saved snapshot of the project in Git, with an ID (SHA) | Git §3 |
| **Compose** (Docker Compose) | Runs several containers together from one `compose.yaml` | P1 1.10 |
| **Concurrency** (Actions) | Setting that cancels an outdated pipeline run when a newer push arrives | P2 2.7 |
| **Conflict** (merge conflict) | Two branches changed the same lines; a human must choose | Git §9 |
| **Container** | A running instance of an image: an isolated process with its own filesystem | P1 |
| **Context** (kubeconfig) | A named "which cluster + which user" pair that `kubectl` talks to | P0 0.6 |
| **Control plane** | The "brain" of Kubernetes: API server, scheduler, etcd, controllers | P0 0.6 |
| **Counter** | A metric that only goes up (requests served). Queried with `rate()` | P7 7.1 |
| **CVE** | A public ID for a known security vulnerability | P2 2.5 |
| **ConfigMap** | Kubernetes object holding NON-secret settings, injected into pods as env vars or files | P3 3.3 |
| **CrashLoopBackOff** | Pod status: the container keeps crashing, Kubernetes waits longer before each restart | P3 3.1 |
| **Apply** (`terraform apply`) | Carry out a plan: call the providers' APIs, then save the result in the state | P4 4.1 |
| **Backend** (Terraform) | Where the state file is stored: `local` (a file), or `azurerm` (a blob in an Azure Storage Account, Phase 8 layers 1–2) | P4 4.3, 4.11, P8 8.2 |
| **Cattle, not pets** | Treat servers/clusters as replaceable (rebuild from code) instead of hand-caring for each one | P4 4.5 |
| **`count`** (Terraform) | Create 0..N copies of a resource; `count = 0` = don't create it (optional resource) | P4 4.6 |
| **CRD** (CustomResourceDefinition) | Adds a new object type to Kubernetes (e.g. `Gateway`); objects of that type can only exist after the CRD is installed | P3 3.7, P4 4.7 |
| **Data source** (Terraform) | Something Terraform only reads, never creates (`data "terraform_remote_state" …`) | P4 4.1 |
| **Declarative vs imperative** | Declarative = describe WHAT should exist (Terraform, Kubernetes YAML); imperative = list the steps HOW (a bash script) | P4 4.1 |
| **Agent** (k3s) | A k3s worker node: runs pods, joins the server with a token | P5 5.6 |
| **Agentless** (Ansible) | Nothing to install on managed hosts: Ansible only needs SSH + Python there | P5 5.1 |
| **Ansible** | Tool that configures machines over SSH from YAML playbooks, idempotently | P5 5.1 |
| **ansible-core** vs **ansible** | `ansible-core` = the engine (what we pin); `ansible` = a big bundle of engine + many collections (what the apt PPA installs) | P5 5.3 |
| **ansible-lint** | Linter for playbooks/roles; `production` = its strictest profile | P5 5.9 |
| **`assert`** (Ansible) | A task that fails the run unless a condition is true; our safety nets | P5 5.5 |
| **Auto-deploying manifests** (k3s) | YAML files in `/var/lib/rancher/k3s/server/manifests/` that k3s applies by itself | P5 5.6 |
| **`become`** (Ansible) | Run a task as root via `sudo` | P5 5.1 |
| **Break-glass access** | A spare way in for emergencies (here: the `ubuntu` user + `multipass shell`) | P5 5.2 |
| **Bridge** (network) | A virtual switch connecting VMs to each other and to the host (`mpqemubrzone1`) | P5 5.2 |
| **Check mode** (`--check`) | Ansible dry run: report what would change, change nothing; `command` tasks are skipped unless `check_mode: false` | P5 5.8 |
| **CIDR** | A network written as address/prefix, e.g. `10.97.0.0/24` = 256 addresses `10.97.0.0`–`10.97.0.255` | P5 5.4 |
| **Cloud image** | A ready-to-boot OS disk image, the same one clouds start VMs from | P5 5.2 |
| **cloud-init** | Program in cloud images that applies "user data" (users, keys, packages) once at first boot | P5 5.2 |
| **Collection** (Ansible) | A package of modules/roles from Ansible Galaxy, e.g. `community.general` | P5 5.1 |
| **Control node** | The machine that runs Ansible (our WSL virtualenv) | P5 5.1 |
| **CRLF / LF** | Windows vs Linux line endings; `\r` (CR) breaks bash scripts (`$'\r': command not found`) | P5 5.2 |
| **AppProject** (Argo CD) | A fence around Applications: allowed repos, namespaces and object kinds | P6 6.3 |
| **App of apps** | One Argo CD Application whose files are other Applications (our `root` → `gitops/apps/`) | P6 6.2 |
| **Application** (Argo CD) | "Render this path of this repo at this branch and keep this namespace equal to it" | P6 6.1 |
| **Argo CD** | GitOps controller running inside the cluster; pulls from Git and reconciles | P6 6.1 |
| **Auto-sync** | Argo CD syncs by itself when Git changes, no button | P6 6.3 |
| **CD** (Continuous Delivery/Deployment) | Every change that passes CI is released automatically (to dev) or with one approval (prod) | P6 6.7 |
| **Adopt** (Argo CD) | Take over objects that already exist (made by Helm) instead of recreating them | P6 6.5 |
| **CRD catalog** | Community collection of JSON schemas for custom resource types, used by kubeconform | P6 6.7 |
| **ACR (Azure Container Registry)** | Azure's image registry, inside Azure next to the cluster. Ours: `acrdevopslabvf8a2`, Basic, admin user off | P8 8.4 |
| **AcrPull / AcrPush** | Azure roles on a registry: may pull images / may push and pull. AKS's nodes have AcrPull, the CI identity AcrPush | P8 8.4 |
| **`az acr import`** | Azure copies an image from another registry (GHCR) into ACR server-side: no `docker pull/push` on your machine | P8 8.4, 8.7 |
| **AKS (Azure Kubernetes Service)** | Managed Kubernetes: Azure runs the control plane (free on the Free tier), you pay for the node VMs | P8 8.1 |
| **Azure CLI (`az`)** | Azure's command-line tool: log in, check quota, import images, get kubectl credentials. Terraform uses its login | P8 8.3 |
| **Azure CNI overlay** | AKS networking where pods get IPs from a private range (10.244.0.0/16) that doesn't use VNet addresses; only nodes take VNet IPs | P8 8.4 |
| **Budget (Azure)** | Spending threshold that sends e-mails (actual or forecast %). An alert, not a hard stop | P8 8.4 |
| **Cilium** | eBPF-based networking for Kubernetes: routes pod traffic and enforces NetworkPolicy. AKS: `network_data_plane = "cilium"` | P8 8.4 |
| **ClusterSecretStore** | External Secrets Operator object: "where secrets come from, and how to log in", for the whole cluster (can be limited to namespaces) | P8 8.6 |

## D–H

| Term | Plain-English meaning | Where |
|---|---|---|
| **Dependabot** | GitHub bot that opens PRs to update dependencies | P2 2.8 |
| **Dependency** | A library your code uses (e.g. FastAPI) | P1 1.5 |
| **Digest** (`@sha256:…`) | The content hash of an image; unlike a tag, it can never point to something else | P2 2.6 |
| **Docker Desktop** | Windows/Mac app that runs the Docker engine inside a small Linux VM (WSL2) | P0 0.2 |
| **`.dockerignore`** | Files never sent to Docker builds (e.g. `.env`) | P1 1.8 |
| **Dockerfile** | Recipe to build an image, one instruction per line | P1 1.7 |
| **`.env` / `.env.example`** | Local secrets file (never committed) / its committed template | P1 1.10 |
| **Environment variable** | A named setting passed to a process from outside (`APP_DATABASE_URL`) | P1 1.1 |
| **Exec form vs shell form** | `CMD ["uvicorn", …]` (app is PID 1, gets signals) vs `CMD uvicorn …` (runs via `sh`) | P1 1.7 |
| **Exit code** | Number a command returns: `0` = success, anything else = failure. CI uses it to decide ✅/❌ | P1, P2 |
| **Exporter** | A small program that translates something's numbers (Linux, Kubernetes, a database) into Prometheus' text format, for scraping | P7 7.1 |
| **Fail fast** | Run cheap checks first and stop early on failure | P2 2.7 |
| **Bisect** (`git bisect`) | Binary search through commits to find the one that broke something | HB 2.9 |
| **Blame** (`git blame`) | Shows who last changed each line of a file | HB 2.9 |
| **CODEOWNERS** | File that auto-assigns required reviewers per folder | HB D8 |
| **Environment** (GitHub) | Named deploy target (dev/prod) with approvals and its own secrets | HB D9 |
| **Fast-forward** | Updating a branch by just moving its label forward (no merge needed) | Git §7 |
| **Fixture** (pytest) | Reusable setup/cleanup code for tests | P1 1.6 |
| **Fetch** vs **Pull** | fetch = download news only; pull = fetch + update your branch and files | HB 2.2 |
| **Force-with-lease** | A safer force push: refuses if someone else pushed meanwhile | HB P3 |
| **Formatter** | Tool that rewrites code layout consistently (`ruff format`) | P2 2.2 |
| **Gauge** | A metric that goes up and down (memory used, pods available) | P7 7.1 |
| **gitleaks** | Scanner that finds secrets (passwords, keys) in Git history | P2 2.4 |
| **`.gitattributes`** | Tells Git how to treat files; ours forces Linux (LF) line endings | P0 0.5, P1 |
| **`.gitignore`** | Files Git must never track | P0 0.5 |
| **GHCR** | GitHub Container Registry, where our images are published | P2 2.10 |
| **`GITHUB_TOKEN`** | Automatic, short-lived token GitHub gives each workflow run | P2 2.7 |
| **Grafana** | Web UI for dashboards and for exploring metrics (Prometheus) and logs (Loki); stores no data itself | P7 7.6 |
| **hadolint** | Linter for Dockerfiles | P2 2.3 |
| **HEAD** (Git) | "Where I am now": the current branch/commit | Git §4 |
| **Health check** | A periodic test that a container is working (`/health`) | P1 1.8 |
| **Helm** | Package manager for Kubernetes (Phase 3) | P0 0.4 |
| **Histogram** | A metric made of counters per value range ("bucket"), e.g. request durations ≤ 5 ms, ≤ 10 ms…; lets Prometheus compute percentiles | P7 7.1 |
| **Hyper-V** | Windows' built-in virtualization; minikube's old VM used it | P0 0.2c |
| **Deployment** | Kubernetes object that keeps N identical pods running and rolls out new versions | P3 3.6 |
| **DNS search list / `ndots`** | Short names (`postgres`) are tried with each suffix in `/etc/resolv.conf` first; can be slow when the name doesn't exist. A trailing dot (`postgres.ns.svc.cluster.local.`) skips it | P3 3.8 E |
| **EndpointSlice** | The live list of pod IPs behind a Service, each marked ready or not | P3 3.6 |
| **Envoy / Envoy Gateway** | Envoy = a fast proxy; Envoy Gateway = runs Envoy as the cluster's Gateway API implementation | P3 3.7 |
| **Gateway API** (`GatewayClass`, `Gateway`, `HTTPRoute`) | The modern Kubernetes way to route outside traffic into the cluster; successor of Ingress | P3 3.7 |
| **Helm chart / release / values** | Chart = templated package of manifests; release = one installed copy; values = the settings filled into the templates | P3 3.9 |
| **Helm hook** | A template Helm runs at a specific moment (e.g. `pre-upgrade`), used for migrations and tests | P3 3.9 |
| **HPA** (HorizontalPodAutoscaler) | Adds/removes pods automatically based on CPU (or other) usage | P3 3.8 G |
| **Destroy** (`terraform destroy`) | Delete everything in a state, in reverse dependency order | P4 4.9 |
| **Drift** | Reality no longer matches the code because someone changed it by hand; `terraform plan` shows it | P4 4.9 |
| **`dynamic` block** | Terraform loop that writes N nested blocks (our N worker `node { }` blocks) | P4 4.4 |
| **`for_each`** | Create one copy of a resource per item of a map/set, keyed by name (stable, unlike `count`) | P4 4.6 |
| **HCL** | HashiCorp Configuration Language: the syntax of `.tf` files | P4 4.1 |
| **deadsnakes PPA** | Ubuntu package source with newer Python versions (`python3.13`) next to the system one | P5 5.3 |
| **`delegate_to`** (Ansible) | Run this task on another host on behalf of the current one (e.g. on `localhost`) | P5 5.6 |
| **`--diff`** (Ansible) | Show the line-by-line changes of every file Ansible changes (or would change) | P5 5.5 |
| **ed25519** | Modern SSH key type: short, fast, secure | P5 5.2 |
| **Execution environment** (Ansible) | A container image with ansible-core + collections + dependencies; ours = the CI "checks image" | P5 5.3 |
| **Facts** (Ansible) | What Ansible discovers about a host before the tasks (OS, IPs, RAM): `ansible_facts.*` | P5 5.1 |
| **flannel / VXLAN** | k3s's pod network; VXLAN wraps pod-to-pod traffic between nodes in UDP (port 8472) | P5 5.5 |
| **`flush_handlers`** | Run the notified handlers NOW instead of at the end of the play | P5 5.5 |
| **Group vars** (`group_vars/`) | Variables for every host of an inventory group | P5 5.4 |
| **Handler** (Ansible) | A task that runs only when notified (e.g. restart sshd after its config changed), once | P5 5.1 |
| **HelmChartConfig** (k3s) | k3s object that passes extra values to a chart k3s installs itself (Traefik) | P5 5.6 |
| **Host key / known_hosts** | A server's SSH identity, and the file where your SSH client remembers it | P5 5.2 |
| **Hypervisor** | Software that runs virtual machines (KVM, Hyper-V, VirtualBox, VMware) | P5 5.1 |
| **Hyper-V** (Phase 5) | Owns the CPU's virtualization on a PC with WSL2/Docker, so VirtualBox must run on top of it (slow, "NEM" mode) | P5 5.2 |
| **Deploy key** | An SSH key that gives access to ONE repository; ours lets CI push the dev tag to `main` | P6 6.7 |
| **Drift** (GitOps) | The cluster differs from Git (hand edit, or nobody redeployed); dev ran chart 0.1.0 vs Git's 0.1.1 | P6 6.4 |
| **Environment** (GitHub) | Named deploy target with its own secrets and branch rules (ours: `dev`, main only) | P6 6.7 |
| **Finalizer** | A marker that makes Kubernetes wait for a controller before deleting an object; Argo CD's one cascades the delete | P6 6.3 |
| **GitOps** | Desired state in Git, changed only through Git, pulled and reconciled by an in-cluster agent | P6 6.1 |
| **Health status** (Argo CD) | Is it working? Healthy, Progressing, Degraded, Missing | P6 6.1 |
| **Hook** (Argo CD) | One-off object run at a moment of a sync: PreSync, Sync, PostSync | P6 6.4 |
| **Delegated subnet** | A subnet handed to one Azure service (here PostgreSQL Flexible Server), which places its private IPs there | P8 8.4 |
| **DNS label (public IP)** | A free name for a public IP: `<label>.<region>.cloudapp.azure.com`. Ours: `taskapi-vf8a2.westeurope.cloudapp.azure.com` | P8 8.4 |
| **Entra ID** | Microsoft's identity system (formerly Azure AD): users, apps, managed identities, logins and tokens | P8 8.1 |
| **External Secrets Operator (ESO)** | Kubernetes controller that reads ExternalSecret orders and writes normal Secrets from a vault (Key Vault, AWS, Vault…) | P8 8.6 |
| **ExternalSecret** | "ESO, keep a Secret called X with the value of key Y from store Z." Git holds the order, never the value | P8 8.6 |
| **Federated credential** | A rule on an Azure identity: "accept OIDC tokens from issuer X with subject Y as proof that you are me". Logins with no stored secret | P8 8.4 |
| **Flexible Server (PostgreSQL)** | Azure Database for PostgreSQL: Azure runs backups, patches and the VM; you get a host name | P8 8.4 |
| **Health probe (load balancer)** | The load balancer's regular check of each backend (TCP: port open? HTTP: a 200?) before sending it traffic | P8 8.5 |

## I–N

| Term | Plain-English meaning | Where |
|---|---|---|
| **Idempotent** | Running it twice gives the same result as once (safe to re-run) | P0 0.4 |
| **Image** (container image) | A packaged, read-only filesystem + start command; containers are created from it | P1 |
| **Integration test** | A test of several real pieces together (API + real database) | P1 1.6 |
| **kind** | Tool that creates Kubernetes clusters where each node is a Docker container | P0 0.6 |
| **`kind load docker-image`** | Copies a local Docker image into the kind nodes, so pods can run it without a registry (testing only) | P7 7.4 |
| **kubectl** | The command-line "remote control" for Kubernetes | P0 0.4 |
| **kube-state-metrics** | Exporter that turns Kubernetes objects into metrics (`kube_deployment_status_replicas_available`…) | P7 7.1 |
| **Label (Prometheus/Loki)** | A `key="value"` pair on a time series or log stream (`route="/tasks"`); used to select and group | P7 7.1 |
| **Layer** (image layer) | Each Dockerfile instruction produces a cached layer | P1 1.7 |
| **Least privilege** | Give every component only the permissions it needs | P2 2.7 |
| **Linter** | Tool that finds bugs and bad patterns without running code (`ruff check`) | P2 2.2 |
| **Liveness probe** (`/health`) | "Is the process alive?" Failure → restart | P1 1.3 |
| **Lock file** (`requirements.txt`) | Exact versions of every dependency, so installs are reproducible | P1 1.5 |
| **LogQL** | Loki's query language: `{namespace="taskapi-dev"} |= "error"` | P7 7.6 |
| **Loki** | Grafana's log database; indexes only a few labels and scans the text at query time (cheap) | P7 7.3 |
| **Merge** | Combining a branch's changes into another branch | Git §7 |
| **Metric** | A number measured over time (requests, latency, memory), stored as time series | P7 7.1 |
| **Middleware** | Code that runs around every HTTP request (before and after the endpoint); ours counts and times requests | P7 7.2 |
| **Migration** | A versioned script that changes the database schema | P1 1.4 |
| **Mocking / monkeypatch** | Replacing a real function with a fake one in a test | P1 1.6 |
| **Multi-source Application** | An Argo CD Application with several sources, e.g. a chart from its publisher + our values file from our repo (`ref: values`, `$values/…`) | P7 7.3 |
| **Multi-stage build** | Dockerfile with several `FROM` stages; the final image copies only what it needs | P1 1.8 |
| **Named volume** | Docker-managed storage that survives container removal (`db-data`) | P1 1.14 |
| **NetworkPolicy** | A firewall rule inside Kubernetes: which pods may talk to which. Checked when a connection is opened | P7 7.7 |
| **Node** (Kubernetes) | A machine (VM, or a container in kind) that runs pods | P0 0.6 |
| **node-exporter** | Exporter that runs on every node and reports CPU, memory, disk, network of the machine | P7 7.1 |
| **Non-root user** | Running the app as an unprivileged user (UID 10001), not as root | P1 1.8 |
| **ImagePullBackOff** | Pod status: the image can't be downloaded (wrong tag, private registry…); Kubernetes keeps retrying | P3 3.8 D |
| **Ingress / ingress-nginx** | The older way to route HTTP into a cluster; the popular ingress-nginx controller was retired in March 2026 | P3 3.7 |
| **Init container** | A container that runs to completion BEFORE the main containers start (e.g. wait for the database) | P3 3.5 |
| **Job** | Kubernetes object that runs a pod until it succeeds once (migrations, batch work) | P3 3.5 |
| **Manifest** | A YAML file describing Kubernetes objects; `kubectl apply -f` sends it to the cluster | P3 3.3 |
| **metrics-server** | Cluster add-on that collects CPU/memory per pod; needed by `kubectl top` and the HPA | P3 3.8 G |
| **Namespace** (Kubernetes) | A "folder" inside the cluster that groups and isolates objects | P3 3.3 |
| **NodePort** | A Service type that opens the same port (30000–32767) on every node | P3 3.7 |
| **IaC** (Infrastructure as Code) | Describing servers, clusters, networks… in reviewed code files instead of clicking or typing commands | P4 4.1 |
| **Import** (Terraform) | Adopt something that already exists into the state, so Terraform manages it from now on | P4 4.5, 4.9 |
| **Init** (`terraform init`) | Download providers + modules, create/check the lock file, set up the backend | P4 4.5 |
| **Layer** (Terraform) | A root module with its own state; ours: `cluster` → `platform`, applied in order | P4 4.2 |
| **Lock file** (`.terraform.lock.hcl`) | Exact provider versions + hashes, committed so every machine downloads the same build | P4 4.3 |
| **Module** (Terraform) | A folder of `.tf` files. Root module = where you run Terraform; child module = called with `module "x" { source = … }` | P4 4.1, 4.6 |
| **Inventory** (Ansible) | The list of hosts and groups Ansible works on (`ansible/inventory/`) | P5 5.1 |
| **k3s** | A small, certified Kubernetes in one binary; server + agent nodes | P5 5.6 |
| **KVM** | Linux's built-in hypervisor (`/dev/kvm`); Multipass uses it through QEMU | P5 5.1 |
| **local-path** (StorageClass) | k3s's default storage: a folder on the node's disk (data tied to that node) | P5 5.7 |
| **Managed node** (Ansible) | A host Ansible configures (our 3 VMs) | P5 5.1 |
| **Management network** | The only network allowed to reach admin ports (SSH): VPN, bastion, or here the lab bridge | P5 5.5 |
| **Module** (Ansible) | One idempotent unit of work run on a host, e.g. `ansible.builtin.apt` | P5 5.1 |
| **Multipass** | Canonical's tool to create Ubuntu VMs with one command; on Linux it uses QEMU + KVM | P5 5.2 |
| **Nested virtualization** | A VM (WSL2) that may run VMs itself | P5 5.2 |
| **NEM / WHP** | VirtualBox's mode for running on top of Hyper-V (Windows Hypervisor Platform); very slow on our AMD laptop | P5 5.2 |
| **`no_log`** (Ansible) | Hide a task's values from output and logs (tokens, keys) | P5 5.6 |
| **Node token / join token** (k3s) | The secret an agent uses to join the server; read at run time, never stored | P5 5.6 |
| **ignoreDifferences** | Argo CD setting: don't compare (and with `RespectIgnoreDifferences`, don't overwrite) some fields | P6 6.4 |
| **kubeconform** | Validates Kubernetes YAML against the API's JSON schemas (`-strict`: no unknown fields) | P6 6.7 |
| **Key Vault** | Azure's safe for secrets, keys and certificates; every access needs a login and a role, and is logged | P8 8.4 |
| **Managed identity** | An identity for a program, created and rotated by Azure, with no password: system-assigned (belongs to one resource, e.g. AKS) or user-assigned (a resource of its own) | P8 8.1 |
| **Node pool** | A group of identical VMs that run pods in AKS. Ours: `system`, 2 × Standard_B2s | P8 8.4 |

## O–R

| Term | Plain-English meaning | Where |
|---|---|---|
| **Operator** | A program in the cluster that manages an app from custom objects, e.g. the Prometheus Operator turns a `Prometheus` object into a running Prometheus | P7 7.1 |
| **ORM** | Library that maps database tables to code classes (SQLAlchemy) | P1 1.3 |
| **`origin`** | Conventional name for the GitHub copy of your repo | Git §5 |
| **Percentile (p50/p95/p99)** | p95 = 0.36 s means 95 % of requests were faster than 0.36 s. Latency is given as percentiles because averages hide slow requests | P7 7.1 |
| **PID 1** | The first process in a container; receives stop signals | P1 1.7 |
| **Pinning** | Fixing an exact version/digest/SHA instead of "latest" | P0 0.4, P2 2.6 |
| **Pod** | The smallest unit Kubernetes runs: one or more containers | P0 0.6 |
| **PPA** | Extra Ubuntu package source (we used Ansible's official PPA) | P0 0.4 |
| **Profile** (Compose) | A group of services only started when asked (`tests`, `test-db`) | P1 1.10 |
| **Prometheus** | Monitoring server that pulls metrics from targets every few seconds, stores them as time series and evaluates alert rules | P7 7.1 |
| **PrometheusRule** | Kubernetes object (CRD) holding alert rules; the app ships its own | P7 7.5 |
| **PromQL** | Prometheus' query language: `sum by (route) (rate(http_requests_total[5m]))` | P7 7.6 |
| **promtool** | Prometheus' command-line tool; `promtool test rules` unit-tests alert rules with fake time series | P7 7.5 |
| **Prune** (Docker) | Delete unused containers/images/cache | P0 0.2b |
| **Pull model (monitoring)** | Prometheus calls `/metrics` on each target; the app sends nothing. "Target doesn't answer" becomes a signal (`up == 0`) | P7 7.1 |
| **Pull request (PR)** | A GitHub request to merge a branch, with review + CI checks | Git §6, P2 2.13 |
| **Push / pull / fetch** | Upload commits / download + update / download only | Git §5 |
| **`rate()`** | PromQL function: per-second increase of a counter over a time window, e.g. `rate(x[5m])` | P7 7.1 |
| **Rebase** | Replay your commits on top of another branch (straight history) | HB 2.3, 2.5 |
| **Receiver** | Where Alertmanager sends notifications (Slack, e-mail, PagerDuty…); none configured in this lab | P7 7.5 |
| **RED method** | Measure every service by **R**ate (req/s), **E**rrors (failed req/s), **D**uration (latency percentiles) | P7 7.1 |
| **Release** (GitHub) | A version (tag) with notes and downloads | HB D4 |
| **Retention** | How long data is kept before it's deleted (ours: 3 days of metrics and logs) | P7 7.3 |
| **Revert** | A new commit that undoes an earlier one (safe for pushed commits) | HB 2.6 |
| **Readiness probe** (`/ready`) | "Can it serve traffic now?" Failure → no traffic, no restart | P1 1.3 |
| **Registry** | A server that stores images (Docker Hub, GHCR) | P2 |
| **Regression test** | A test that ensures a fixed bug never comes back | P2 2.12 |
| **Repository (repo)** | A project tracked by Git (locally and on GitHub) | Git §1 |
| **ruff** | Fast Python linter + formatter | P2 2.2 |
| **Runbook** | A short page per alert: what it means, what to check, how to fix. Linked from the alert (`runbook_url`) | P7 7.5 |
| **Runner** | The fresh VM GitHub lends to run a CI job | P2 2.1 |
| **OOMKilled** | The container used more memory than its limit and was killed | P3 3.6 |
| **Panic mode** (Envoy) | When too few backends are healthy, Envoy ignores health and sends traffic to all of them; we turned it off | P3 3.8 E |
| **PersistentVolume (PV) / Claim (PVC)** | PV = a piece of storage; PVC = a pod's request for storage, bound to a PV | P3 3.4 |
| **Pod Security Admission** | Built-in check that rejects pods breaking a security level (`restricted` = non-root, no privileges…) | P3 3.3 |
| **PodDisruptionBudget** | "Keep at least N pods running" during voluntary disruptions like node drains | P3 3.9 |
| **Port-forward** | `kubectl port-forward`: a temporary tunnel from your laptop to a pod/Service, for debugging | P3 3.6 |
| **ReplicaSet** | Created by a Deployment; keeps a fixed number of pods of ONE version. One per rollout revision | P3 3.8 C |
| **Requests / limits** | Request = CPU/RAM reserved for scheduling; limit = hard maximum | P3 3.6 |
| **Rollout / rollback** | Rollout = replacing pods with a new version step by step; rollback (`rollout undo`) = go back to the previous one | P3 3.8 C–D |
| **Orphan resource** | Something that exists but is in no Terraform state (e.g. after a killed `apply`); invisible to `plan`, still costs money in a cloud | P4 4.5 |
| **OpenTofu** | Open-source fork of Terraform (since 2023); runs the same code with `tofu` instead of `terraform` | P4 4.1 |
| **Output** (Terraform) | A value a module exposes: printed after apply, readable by another layer | P4 4.4 |
| **Plan** (`terraform plan`) | The list of changes Terraform would make (`+` create, `~` update, `-` destroy, `-/+` replace) | P4 4.1, 4.5 |
| **Provider** (Terraform) | A plugin that talks to one system's API (kind, Helm, Kubernetes, Azure) | P4 4.1 |
| **Remote state** (`terraform_remote_state`) | Reading another layer's outputs from its state file | P4 4.7 |
| **Replace** (`-/+`) | A change that can't be made in place: Terraform deletes and recreates the resource | P4 4.9 |
| **Resource** (Terraform) | One thing Terraform creates and owns, e.g. `kind_cluster.this` | P4 4.1 |
| **Play / Playbook** | Play = "on these hosts, run these roles/tasks"; playbook = a YAML file of plays | P5 5.1 |
| **Pod eviction** (node lost) | When a node is unreachable, its pods are moved after a toleration timeout (~5 min by default) | P5 5.8 |
| **QEMU** | The machine emulator that, with KVM, runs our VMs | P5 5.2 |
| **Race condition** | A bug that depends on timing: it only appears when two things happen in an unlucky order (our app deploy vs k3s's background CRD install) | P5 5.8 D |
| **Rate limiting** (`ufw limit`) | Refuse an IP after too many new connections in a short time; locked us out once | P5 5.5 |
| **Role** (Ansible) | A reusable folder (tasks, defaults, templates, handlers) for one job, e.g. `firewall` | P5 5.1 |
| **Promotion** | Moving a version that works in one environment to the next (dev → prod), here by PR | P6 6.8 |
| **Prune** | Argo CD deletes objects that were removed from Git | P6 6.6 E |
| **Pull-based deployment** | The cluster fetches what to run (Argo CD) instead of a tool pushing into it (`helm upgrade`) | P6 6.1 |
| **Reconcile** | Compare desired (Git) with actual (cluster) and fix the difference, in a loop | P6 6.1 |
| **Refresh** (Argo CD) | Re-read Git now instead of waiting for the next poll | P6 6.4 |
| **OIDC token** | A short-lived signed note "I am this workload" from an issuer (GitHub, AKS). Fields: issuer, subject (who), audience (for whom) | P8 8.1, 8.7 |
| **Partial backend configuration** | `backend "azurerm" { key = … }` in code, the rest from a file at init: `terraform init -backend-config=../backend.hcl` | P8 8.2 |
| **Private DNS zone** | DNS names that resolve only inside linked VNets; the DB's name points to its private IP | P8 8.4 |
| **Purge protection** | Key Vault setting: deleted vaults/secrets can't be permanently removed during the soft-delete period. Off in the lab, on in production | P8 8.4 |
| **Quota (Azure)** | Max vCPUs a subscription may run per region and VM family. Can't be raised on a free trial | P8 8.3 |
| **Region** | Where a data center is (`westeurope` = Amsterdam). Prices differ per region | P8 8.1 |
| **Resource group** | A folder of Azure resources; deleting it deletes everything inside. AKS also makes its own `MC_…` group for its VMs | P8 8.1 |
| **Resource provider** | An Azure service's API namespace (`Microsoft.ContainerService`…); registered once per subscription before use | P8 8.3 |
| **Role assignment (Azure RBAC)** | "Identity X has role Y on scope Z" (subscription, resource group or one resource). Azure's way to grant access | P8 8.1 |

## S–Z

| Term | Plain-English meaning | Where |
|---|---|---|
| **SARIF** | Standard file format for scanner results; GitHub shows it in the Security tab | P2 2.7 |
| **SAST** | Static Application Security Testing: analyzing code without running it (CodeQL) | P2 2.8 |
| **Scrape** | One `GET /metrics` by Prometheus; the scrape interval is how often (30 s) | P7 7.1 |
| **Script injection** (Actions) | Attacker-controlled text (e.g. a branch name) executed inside a workflow script | P2 2.7 |
| **Secret scanning** | Searching code/history for leaked passwords and keys | P2 2.4 |
| **Server-side apply** | `kubectl apply` mode where the API server tracks field owners; no `last-applied-configuration` annotation, so huge objects (CRDs) fit | P7 7.4 |
| **Service container** (Actions) | A container running next to a CI job (our PostgreSQL) | P2 2.7 |
| **ServiceMonitor** | Kubernetes object (CRD) telling Prometheus which Service's pods to scrape, on which port and path | P7 7.3 |
| **Severity** | How bad a vulnerability is: LOW / MEDIUM / HIGH / CRITICAL | P2 2.5 |
| **SHA** (commit SHA) | A commit's unique ID, e.g. `2c0c748` | Git §3 |
| **Sidecar** | A helper container next to the main one in the same pod; Grafana's sidecar loads dashboards from labelled ConfigMaps | P7 7.3 |
| **Silence** | An Alertmanager rule "don't notify about alerts matching X for N hours" (planned work) | P7 7.5 |
| **Smoke test** | A quick check that the basics work | P0 0.6 |
| **SQL injection** | User input interpreted as SQL commands, letting attackers read or change data | P2 2.12 |
| **Stash** | Temporarily park uncommitted work | HB 2.7 |
| **Squash and merge** | Combine all branch commits into one commit on `main` | Git §7 |
| **Staging area** | Git's "basket" of changes for the next commit (`git add`) | Git §2 |
| **Status check** | A CI result (✅/❌) attached to a commit; rulesets can require them | P2 2.11 |
| **Supply-chain attack** | Compromising a dependency/tool you use, instead of you directly | P2 2.6 |
| **Tag** (Git tag) | A permanent name on a commit, e.g. `v1.0.0` | HB 2.8 |
| **Tag** (image tag) | A human name for an image version (`:main`, `:sha-2c0c748`); can be moved | P2 2.6 |
| **Terraform** | Tool that creates infrastructure from code files: you write what should exist, `plan` shows the changes, `apply` makes them | P0 0.4, P4 |
| **Time series** | One metric name + one set of label values, with a value per timestamp | P7 7.1 |
| **tmpfs** | Storage in RAM; fast and wiped on stop (our `test-db`) | P1 1.13 |
| **Trivy** | Vulnerability scanner for dependencies and images | P2 2.5 |
| **Trunk-based / GitHub Flow / Git Flow** | Team branching strategies | HB Part 4 |
| **12-factor app** | A checklist for cloud-friendly apps (config in env vars, logs to stdout…) | P1 1.1 |
| **Unit test** | A fast test of one piece of logic in isolation (no database) | P1 1.6 |
| **Vendored dependency** | A library copied *inside* another package (pip ships its own urllib3) | P2 2.5 |
| **Virtualenv (venv)** | An isolated folder of Python packages | P1 1.8 |
| **`.vhdx`** | A virtual hard disk file (Docker Desktop and WSL store data in one) | P0 0.2 |
| **Watchdog** | An alert that always fires on purpose, to prove the alerting path works | P7 7.5 |
| **Workflow** (Actions) | A YAML file in `.github/workflows/` describing a pipeline | P2 2.1 |
| **WSL2** | Windows Subsystem for Linux: a real Linux (Ubuntu) inside Windows | P0 0.3 |
| **Secret** (Kubernetes) | Like a ConfigMap but for sensitive values (base64-encoded, not encrypted by default) | P3 3.3 |
| **Self-healing** | Kubernetes constantly compares desired vs actual state and replaces missing/crashed pods | P3 3.8 A |
| **Service** (Kubernetes) | A stable name + IP in front of a changing set of pods, load-balancing between them | P3 3.6 |
| **StatefulSet** | Like a Deployment but for stateful apps: stable pod names and one disk per pod | P3 3.4 |
| **StorageClass** | Describes HOW volumes are created (kind: `standard` = a folder on the node) | P3 3.4 |
| **Startup probe** | Gives a slow app time to boot; liveness/readiness checks wait until it passes | P3 3.6 |
| **Topology spread** | Rule to spread pods across nodes so one node failure doesn't take all copies | P3 3.6 |
| **Sensitive** (Terraform output/variable) | Hidden on screen as `(sensitive value)`; still stored in plain text in the state | P4 4.4 |
| **State** (`terraform.tfstate`) | Terraform's memory of what it created and the real IDs; contains secrets, never committed | P4 4.1, 4.11 |
| **TFLint** | Linter for Terraform: unused variables, missing types/descriptions, naming… | P4 4.10 |
| **Trivy config** | Trivy's misconfiguration scanner for IaC (Terraform, Helm, Kubernetes YAML, Dockerfiles) | P4 4.10 |
| **Validation** (Terraform variable) | A rule checked at plan time that rejects bad input values | P4 4.4 |
| **Variable** (Terraform) | An input of a module (`var.cluster_name`), set by default, tfvars file, `-var` or `TF_VAR_…` | P4 4.4 |
| **Server** (k3s) | A k3s node running the control plane + datastore | P5 5.6 |
| **ServiceLB** (k3s) | k3s's simple LoadBalancer: every node's IP forwards ports 80/443 to Traefik | P5 5.6 |
| **Single point of failure (SPOF)** | One component whose loss stops everything (our 1-replica Traefik, Experiment C) | P5 5.8 |
| **snap** | Ubuntu's sandboxed packages; a snap can't read `/tmp` or `/mnt/c` | P5 5.2 |
| **`sshd -T`** | Prints the SSH server's effective settings (all config files merged) | P5 5.5 |
| **SSH hardening** | Keys only, no root, few attempts, only an allowed group may log in | P5 5.5 |
| **systemd unit** | The file describing how Linux starts/stops/restarts a service (`k3s.service`) | P5 5.6 |
| **Taint / toleration** | Taint = "no pods here unless they tolerate it"; our server has `CriticalAddonsOnly` | P5 5.6 |
| **TOFU** (trust on first use) | Accept a server's SSH key the first time, refuse if it changes (`accept-new`) | P5 5.2 |
| **Traefik** | k3s's built-in reverse proxy / ingress; here it implements our Gateway `main` | P5 5.6 |
| **UFW** | Uncomplicated FireWall: Ubuntu's simple front-end to the kernel firewall | P5 5.5 |
| **Unattended upgrades** | Ubuntu's automatic daily security updates (we forbid automatic reboots) | P5 5.5 |
| **Virtual machine (VM)** | A whole computer simulated in software, with its own kernel | P5 5.1 |
| **Self-heal** (Argo CD) | Also sync when the cluster was changed by hand: the hand change is undone | P6 6.6 B |
| **`[skip ci]`** | Text in a commit message that tells GitHub Actions not to start workflows for it | P6 6.7 |
| **Sync** (Argo CD) | One operation that applies Git to the cluster, in waves; can be terminated | P6 6.1 |
| **Sync status** | Synced (cluster = Git) or OutOfSync | P6 6.1 |
| **Sync wave** | Order number on an object; lower waves are applied first and must be healthy before the next | P6 6.4 |
| **Terminate** (sync) | Stop a running Argo CD sync; needed when it's stuck on an old (bad) commit | P6 6.4 |
| **Worktree** (git) | A second folder with its own checked-out branch, sharing one repository | P6 6.9 |
| **yq** | Command-line YAML editor (like `jq` for YAML); edits one key, keeps comments | P6 6.7 |
| **Soft delete** | Deleted items are kept (Key Vault: 7–90 days; blobs: 7 days here) and can be recovered before they're really gone | P8 8.3, 8.4 |
| **Static public IP** | A public IP address that stays the same until you delete it; the Gateway's Service uses ours through an annotation | P8 8.4, 8.5 |
| **Subscription** | The Azure billing container; the free trial is one ($200 for 30 days). Holds resource groups | P8 8.1 |
| **Tenant** | Your organisation in Entra ID (users, identities); made when you sign up. Holds subscriptions | P8 8.1 |
| **Workload identity** | AKS feature: pods get OIDC tokens for their service account and trade them at Entra ID for Azure tokens. No secret in the cluster | P8 8.4, 8.6 |
