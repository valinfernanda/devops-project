# Phase 5: Ansible (provision VMs + install k3s)

> 🎯 **Phase objective:** work the way you work with **real servers**. Create 3 Ubuntu **virtual machines**
> on the laptop, then let **Ansible** configure them from the outside, over SSH: updates, users, SSH
> hardening, a firewall, then a 3-node **k3s** Kubernetes cluster, then our app on top. Everything is written
> as code, can be re-run at any time, and a second run changes **nothing** (idempotency).

**Status:** ✅ done and verified locally (30 Nov 2026; the last fix, a wait for k3s's add-ons, was verified on the
running cluster, not by a second rebuild from zero: Step 5.8 D) · 👤 still yours: open the PR, add the new CI check to
the ruleset (Step 5.9)

**Legend:** ✅ done · ⏳ waiting · ⚠️ problem found · 👤 you must do this · 🧪 experiment

> New words (VM, hypervisor, KVM, cloud-init, inventory, playbook, role, handler, idempotent…) are explained
> in **Step 5.1** and **Step 5.2**, and all of them are in the [glossary](glossary.md).
> Owner of this phase: **🛠️ DevOps / platform team**.

---

## 🧭 Programmer or DevOps? How to read this phase

This phase is **DevOps work**: servers, SSH, firewalls, packages. No application code changes. A programmer
mostly sees the result (a cluster to deploy to) and the PR check.

| Step | Owner | What a programmer should know | What a DevOps engineer takes from it |
|---|---|---|---|
| 5.1 Ansible + VMs in plain words | 🛠️ DevOps | ⭐ "Servers are configured by code, reviewed in PRs" | Every word: control node, inventory, module, play, role, handler, idempotency |
| 5.2 Real VMs on a Windows laptop | 🛠️ DevOps | — | ⭐ Hypervisors, why VirtualBox hung, Multipass + KVM inside WSL, cloud-init |
| 5.3 The control node | 🛠️ DevOps | — | Pinned toolchain, virtualenv, why the container couldn't reach the VMs |
| 5.4 The project, file by file | 🛠️ DevOps | — | `ansible.cfg`, inventory + `group_vars`, collections |
| 5.5 Provision: base, SSH, firewall | 🛠️ DevOps | — | ⭐ Hardening without locking yourself out (we did lock ourselves out once) |
| 5.6 k3s with Ansible | 🛠️ DevOps | Which cluster your app runs on | Server/agent, join token, systemd, auto-deploy manifests |
| 5.7 Deploy the app | 🤝 Shared | ⭐ Same chart, one more values file (`values-k3s.yaml`) | Helm from Ansible, smoke test |
| 5.8 🧪 Experiments | 🛠️ DevOps | — | Idempotency, drift + dry run, a node dies and comes back |
| 5.9 Ansible in CI | 🛠️ DevOps | Your PR gets one more check | ansible-lint, syntax check, Dependabot, ruleset |

**Fast reading path:** 5.1 → 5.2 → 5.5 → 5.6 → 5.8. Come back to 5.4 with the files open next to the guide.

---

## Where are we now?

```mermaid
flowchart TD
    P4(["Phase 4: Terraform ✅<br/>(kind cluster as code)"]) --> A
    A["5.1 Ansible + VMs in plain words"] --> B["5.2 Real VMs: VirtualBox ❌ → Multipass ✅"]
    B --> C["5.3 The control node (Python 3.13 virtualenv)"]
    C --> D["5.4 The project, file by file"]
    D --> E["5.5 provision.yml: base, SSH, firewall"]
    E --> F["5.6 k3s.yml: the cluster"]
    F --> G["5.7 deploy-app.yml: taskapi on k3s"]
    G --> H["5.8 🧪 Experiments"]
    H --> I["5.9 Ansible in CI"]
    I --> P6(["Phase 6: ArgoCD"])

    classDef done fill:#2e7d32,color:#fff
    class A,B,C,D,E,F,G,H,I,P4 done
```

### What we end up with

```mermaid
flowchart LR
    subgraph win["Windows 11"]
        subgraph wsl["WSL2 Ubuntu (Linux)"]
            you["you: bash"]
            venv["control node<br/>~/.venvs/devops-ansible<br/>ansible-core 2.22"]
            mp["Multipass + KVM"]
            br(["bridge mpqemubrzone1<br/>10.97.0.1/24"])
            subgraph vms["3 VMs, Ubuntu 24.04 LTS"]
                s1["k3s-server-1<br/>control plane<br/>Traefik, CoreDNS…"]
                a1["k3s-agent-1<br/>worker"]
                a2["k3s-agent-2<br/>worker"]
            end
            you --> venv
            mp -. creates .-> vms
            venv -- "SSH as ops (key)" --> br
            br --- s1 & a1 & a2
            venv -- "Kubernetes API :6443<br/>(helm, kubeconfig)" --> s1
        end
        dd["Docker Desktop<br/>(kind cluster of Phase 4,<br/>Ansible checks image)"]
    end
    gh["GitHub Actions<br/>job: Ansible (lint, syntax check)"]
    a1 & a2 -- "pull image" --> ghcr["GHCR<br/>taskapi:sha-2273a31"]
```

| Who | Does what | Tool |
|---|---|---|
| Multipass | **creates** the machines (CPU, RAM, disk, network, admin user + SSH key) | `scripts/lab-vms.sh` + `lab/cloud-init.yaml` |
| Ansible `provision.yml` | **configures** the OS: updates, users, SSH, firewall | roles `base`, `ssh_hardening`, `firewall` |
| Ansible `k3s.yml` | installs **Kubernetes** (k3s) on the machines | role `k3s` |
| Ansible `deploy-app.yml` | installs **our app** with Helm, checks `/health` | role `taskapi` |

> 💡 That split is exactly the real world: a **cloud** (or Terraform talking to it) creates VMs, **Ansible**
> configures them. In Phase 8 Terraform will create Azure VMs/AKS; the "configure" half stays Ansible's job.

### New files in this phase

```
lab/
└── cloud-init.yaml              ← what every VM gets at birth: admin user "ops" + your SSH key
scripts/
├── lab-vms.sh                   ← create / status / ssh-test / stop / destroy the 3 VMs (Multipass)
├── ansible-setup.sh             ← builds the control node: Python 3.13 virtualenv with pinned Ansible
└── ansible-env.sh               ← "source" it: activates the virtualenv, sets ANSIBLE_CONFIG
ansible/
├── ansible.cfg                  ← Ansible settings (inventory path, SSH options, output)
├── .ansible-lint                ← linter settings (production profile)
├── Dockerfile                   ← pinned "checks image" for CI + ci-local (lint, syntax check)
├── requirements.in / .txt       ← Python packages: ansible-core, ansible-lint, kubernetes (locked)
├── requirements.yml             ← Ansible collections, pinned
├── inventory/
│   ├── hosts.yml                ← machines + groups (k3s_servers, k3s_agents)
│   ├── lab-ips.yml              ← GENERATED by lab-vms.sh, git-ignored (VM IPs on YOUR laptop)
│   └── group_vars/              ← variables per group: all, k3s_cluster, k3s_servers, k3s_agents
├── site.yml                     ← everything: provision → k3s → app
├── provision.yml                ← playbook 1: base + ssh_hardening + firewall
├── k3s.yml                      ← playbook 2: k3s server, then agents
├── deploy-app.yml               ← playbook 3: Helm release + smoke test
└── roles/
    ├── base/                    ← updates, packages, timezone, admin users, unattended upgrades, no swap
    ├── ssh_hardening/           ← keys only, no root, AllowGroups, with a lock-out guard
    ├── firewall/                ← UFW: deny incoming, allow-list
    ├── k3s/                     ← pinned + checksummed k3s, server/agent, Traefik Gateway
    └── taskapi/                 ← helm install of helm/taskapi + /health smoke test
helm/taskapi/values-k3s.yaml     ← the app's settings for this cluster (Gateway in kube-system)
```

Changed files: [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) (new `ansible` job),
[`scripts/ci-local.sh`](../scripts/ci-local.sh) (step 10 + `ansible` mode),
[`.github/dependabot.yml`](../.github/dependabot.yml) (pip + docker for `/ansible`),
[`.gitignore`](../.gitignore) (generated inventory, lint cache).

---

## Step 5.1: Ansible and VMs in plain words

### 🎯 Objective
Understand what a VM is, what Ansible does and its core words **before** reading any YAML.

### 📚 Concept: container vs virtual machine (VM)

| | Container (Phases 1–4) | Virtual machine (this phase) |
|---|---|---|
| What it is | An isolated **process** on the host's Linux kernel | A whole **computer simulated in software**: its own kernel, disk, network card |
| Starts in | ~1 second | ~30–60 seconds (boots a real OS) |
| Made by | Docker / containerd | A **hypervisor** (KVM, Hyper-V, VirtualBox, VMware…) |
| Example here | kind "nodes" are containers | `k3s-server-1` is a VM with its own Ubuntu |
| In the cloud | AKS pods | Azure VMs, AWS EC2 |

A **hypervisor** is the program that runs VMs. It needs help from the CPU (**hardware virtualization**: Intel
VT-x / AMD-V). On Windows the built-in hypervisor is **Hyper-V**; WSL2 and Docker Desktop run on it.
On Linux it is **KVM** (Kernel-based Virtual Machine), usually driven by **QEMU**.

**Why VMs at all, if we have Kubernetes?** Because somebody has to run the machines Kubernetes runs on.
In a company that's often hundreds of servers (or cloud VMs) that need the same packages, users, SSH rules and
firewall. Doing that by hand on each one doesn't scale and drifts apart. That's Ansible's job.

### 📚 Concept: what Ansible does

**Ansible** logs into machines over **SSH** and brings them into a **described state**, from a list of tasks
written in YAML. Nothing has to be installed on the machines except SSH and Python (Ubuntu has both):
Ansible is **agentless**.

```mermaid
flowchart LR
    subgraph ctl["Control node (WSL: your venv)"]
        pb["playbook.yml<br/>+ roles"]
        inv["inventory<br/>(which hosts)"]
    end
    pb & inv --> eng["ansible-playbook"]
    eng -- "SSH: copy a small Python<br/>program (module), run it, read JSON result" --> h1["host 1"]
    eng -- SSH --> h2["host 2"]
    eng -- SSH --> h3["host 3"]
```

For every task, Ansible copies a small Python program (a **module**, e.g. "make sure package X is
installed") to each host, runs it, and reads back a JSON answer: `ok` (already like that), `changed` (I fixed
it), `failed`, or `skipped`.

### 📚 Concept: the 14 words you need

| Word | Meaning | In our project |
|---|---|---|
| **Control node** | The machine that runs Ansible | WSL Ubuntu (a Python 3.13 virtualenv) |
| **Managed node / host** | A machine Ansible configures | the 3 VMs |
| **Inventory** | The list of hosts and their **groups** | `ansible/inventory/` |
| **Module** | One unit of work, idempotent, e.g. `ansible.builtin.apt`, `community.general.ufw` | every task uses one |
| **Task** | One call of a module with arguments + a `name` | "Install base packages" |
| **Play** | "On **these hosts**, run **these tasks/roles**" | `hosts: k3s_cluster` + roles |
| **Playbook** | A YAML file with one or more plays, run with `ansible-playbook` | `provision.yml`, `k3s.yml`, `site.yml` |
| **Role** | A reusable folder of tasks + defaults + templates + handlers for **one job** | `roles/firewall/` |
| **Handler** | A task that runs **only when notified**, once, at a chosen point | "Restart sshd" after its config changed |
| **Facts** | What Ansible discovers about a host first (OS, IPs, RAM…) | `ansible_facts.default_ipv4.network` |
| **Variables** + precedence | Values for templates/tasks; many places can set them, a fixed order decides who wins | role `defaults/` < `group_vars/all` < `group_vars/<group>` < `-e` |
| **become** | Run the task as root via `sudo` | `become: true` in the plays |
| **Collection** | A package of modules/roles from **Ansible Galaxy** (like a pip package) | `community.general`, `kubernetes.core` |
| **Idempotent** | Running it again changes nothing if everything is already right | 2nd run of `site.yml` → `changed=0` |

Two run modes you'll use a lot:
- `--check` = **dry run**: report what *would* change, change nothing.
- `--diff` = show the **line-by-line difference** for every file Ansible changes (or would change).

### 📚 Concept: Ansible vs Terraform (we have both now)

| | Terraform (Phase 4) | Ansible (Phase 5) |
|---|---|---|
| Main job | **Create** infrastructure through APIs (cluster, VM, network) | **Configure** what's inside a machine (packages, files, services) |
| Remembers what it did | Yes: a **state** file | No state: it **asks the host** every run (facts + module checks) |
| Style | Declarative: "this should exist" | Mostly declarative tasks, run **in order** |
| Typical pair | Terraform creates 10 Azure VMs… | …then Ansible installs and hardens them |

> 📚 **Why no state file?** Each module checks the real situation on the host before acting ("is `ufw`
> installed?"). So Ansible can't "forget" a host, but it also can't notice something you **removed from the
> playbook**: deleting a task doesn't undo what it did. To undo, you write a task with the opposite state
> (we do that in Step 5.5 for an old firewall rule).

### 🛠️ Tool

| Tool | Version (pinned) | Where |
|---|---|---|
| ansible-core | 2.22.0 | `ansible/requirements.txt` |
| ansible-lint | 26.11.1 | `ansible/requirements.txt` |
| Collections | ansible.posix 2.2.2, community.general 14.0.1, kubernetes.core 6.6.0 | `ansible/requirements.yml` |
| Multipass | 1.17.2 (snap) | WSL Ubuntu |
| VM image | Ubuntu 24.04 LTS (kernel 6.8.0-151 after updates) | Multipass `24.04` |
| k3s | v1.37.2+k3s1 (+ SHA-256) | `ansible/inventory/group_vars/k3s_cluster.yml` |

---

## Step 5.2: Real VMs on a Windows laptop

### 🎯 Objective
Get 3 Ubuntu VMs that WSL can reach over SSH, created by a script, with only an admin user and your key inside.

### ❓ Why this step had a story
The roadmap said "Multipass (Hyper-V)". The laptop also already had **Vagrant 2.4.3 + VirtualBox 7.1.4** with an
Ubuntu box downloaded, so we tried that first because nothing had to be installed. It failed, and the reason
is worth knowing.

### 🧯 Real problem #1: VirtualBox hangs on a Windows PC that runs WSL2/Docker

We wrote a `Vagrantfile` (3 VMs on VirtualBox's host-only network) and ran `vagrant up`:

```text
==> k3s-server-1: Booting VM...
==> k3s-server-1: Waiting for machine to boot. This may take a few minutes...
Timed out while waiting for the machine to boot. This means that
Vagrant was unable to communicate with the guest machine within
the configured ("config.vm.boot_timeout" value) time period.
real	5m41.070s
```

The VM's log (`VirtualBox VMs/devops-lab-k3s-server-1/Logs/VBox.log`) explained it:

```text
HM: HMR3Init: Attempting fall back to NEM: AMD-V is not available
NEM: WHvCapabilityCodeHypervisorPresent is TRUE, so this might work...
```

and a screenshot of the VM's screen showed the Linux kernel stuck at second ~104 of booting:

```text
[  104.749492] Trying to unpack rootfs image as initramfs...
[  104.808307] rcu: INFO: rcu_sched detected stalls on CPUs/tasks:
```

**What it means.** A CPU's virtualization feature (AMD-V here) can be owned by **one** hypervisor at a time. WSL2
and Docker Desktop need **Hyper-V**, so Hyper-V owns it. VirtualBox then falls back to running **on top of**
Hyper-V through Microsoft's API (**NEM** = "native execution manager", using **WHP**, the Windows Hypervisor
Platform). On this AMD laptop that mode is so slow that the guest kernel stalls ("rcu stall" = a CPU didn't
respond for a long time).

**Fix:** stop the VM (`vagrant halt --force`), drop VirtualBox for this lab. Turning Hyper-V off would make
VirtualBox fast, but would break WSL2 and Docker: not an option.

> 💡 **Lesson:** on Windows, "which hypervisor owns the CPU?" decides which VM tools work. With WSL2/Docker
> it's Hyper-V, so pick tools that use Hyper-V or run **inside** WSL.

### 📚 Concept: nested virtualization and KVM inside WSL

WSL2 Ubuntu is itself a VM (on Hyper-V). Windows 11 can give that VM the CPU's virtualization feature too
(**nested virtualization**), so Linux inside WSL can run its **own** VMs with KVM. Check:

```bash
ls -la /dev/kvm
```
```text
crw-rw---- 1 root kvm 10, 232 Nov 28 14:45 /dev/kvm
```

The device exists → KVM works inside WSL. That gives us a clean design: **Multipass runs inside WSL Ubuntu,
using KVM**. The VMs then sit on a network bridge **inside** WSL, which WSL reaches directly, with no Windows
firewall or Hyper-V switch in between.

### 📚 Concept: Multipass, snap, cloud images, cloud-init

| Word | Meaning |
|---|---|
| **Multipass** | Canonical's tool to create Ubuntu VMs with one command (`multipass launch`). On Linux it uses QEMU + KVM. |
| **snap** | Ubuntu's sandboxed app packages (`snap install …`). Apps run **confined**: they only see allowed folders. |
| **Cloud image** | A ready-made Ubuntu disk image, the same one Azure/AWS start from. No installer, boots in seconds. |
| **cloud-init** | The program in every cloud image that runs **once at first boot** and applies "user data" you pass: users, SSH keys, packages, files. Azure calls it *custom data*, AWS *user data*. |

### 👤 Install Multipass (needs your sudo password, so you do it)

> 🧯 **Real mistake #2: the wrong terminal.** The first try was typed in **Git Bash** (window title
> `MINGW64`), which runs on **Windows**:
> ```text
> $ sudo snap install multipass
> Sudo is disabled on this machine. To enable it, go to the Developer Settings page in the Settings app
> ```
> That's **Windows' own `sudo`** answering. Don't enable it; it's not what we need. Ubuntu commands go in the
> **Ubuntu (WSL) terminal**: Start menu → **Ubuntu 22.04** (or type `wsl` in PowerShell/Git Bash). The prompt
> then looks like `valin@DESKTOP-VMJSNLD:~$`.
>
> | Terminal | Prompt looks like | Runs on |
> |---|---|---|
> | Git Bash | `Valin@DESKTOP-… MINGW64 ~ $` | Windows (Git's mini-Linux tools) |
> | PowerShell | `PS C:\Users\Valin>` | Windows |
> | **Ubuntu (WSL)** | `valin@DESKTOP-…:~$` | **Linux** ← every command in this guide |

In the **Ubuntu** terminal:

```bash
sudo snap install multipass        # asks your Ubuntu password
multipass version
```
```text
multipass   1.17.2
multipassd  1.17.2
```

Two more checks:

```bash
multipass get local.driver         # which hypervisor Multipass uses
multipass networks
```
```text
qemu
Name            Type       Description
eth0            ethernet   Ethernet device
mpqemubrzone1   bridge     Network bridge
mpqemubrzone2   bridge     Network bridge
mpqemubrzone3   bridge     Network bridge
```

`qemu` = QEMU with KVM, as planned. The `mpqemubrzone*` bridges are Multipass's private networks (its "zones").

> 🧯 **If `multipass: command not found`** right after installing: snap puts commands in `/snap/bin`, which is
> added to your `PATH` by `/etc/profile.d/apps-bin-path.sh` **when a terminal starts**. Close the Ubuntu
> terminal and open a new one. (Scripts started with `wsl -- bash -c …` also don't load it; `bash -lc` does.)

### 📄 File: [`lab/cloud-init.yaml`](../lab/cloud-init.yaml), line by line

```yaml
#cloud-config
users:
  - default                 # keep Multipass's "ubuntu" user: "multipass shell" is your break-glass door
  - name: ops               # the admin account Ansible logs in with
    groups: [sudo]
    shell: /bin/bash
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    lock_passwd: true       # no password at all: SSH keys only
    ssh_authorized_keys:
      - __LAB_PUBKEY__
package_update: false       # updates are Ansible's job (role "base"), not first boot's
```

| Line | Why |
|---|---|
| `#cloud-config` | Must be the **first line**: tells cloud-init "this is YAML config" (not a shell script) |
| `- default` | Keep the image's default user (`ubuntu`). Without it, our `users:` list **replaces** it and `multipass shell` stops working |
| `name: ops` + `sudo: … NOPASSWD` | One admin account for automation; Ansible can't type passwords |
| `lock_passwd: true` | The account has no usable password: only the key logs in |
| `__LAB_PUBKEY__` | A placeholder: `scripts/lab-vms.sh` puts **your** public key there at launch time, so no personal key is in Git |

This is deliberately tiny, like a real cloud VM: "a user and a key". Everything else is Ansible's job, so it's
visible, reviewable and repeatable.

### 📄 File: [`scripts/lab-vms.sh`](../scripts/lab-vms.sh), the important parts

```bash
IMAGE="24.04"                                          # Ubuntu 24.04 LTS (multipass find)
NODES=(k3s-server-1 k3s-agent-1 k3s-agent-2)
CPUS=2 MEMORY=2G DISK=12G
KEY="${LAB_SSH_KEY:-$HOME/.ssh/devops-lab_ed25519}"   # private key: stays in WSL, mode 600
KNOWN_HOSTS="$HOME/.ssh/known_hosts.devops-lab"        # separate file: lab VMs come and go
INVENTORY_IPS="ansible/inventory/lab-ips.yml"          # generated, git-ignored
```

- **A dedicated lab key** (`ssh-keygen -t ed25519 -N ""`): *ed25519* is the modern, short, fast key type.
  No passphrase, because automation has nobody to type it; acceptable for a throwaway lab, **not** for a key that
  opens production (there you'd use an SSH agent or a vault).
- **A separate `known_hosts` file.** SSH remembers each server's identity (its *host key*) in `known_hosts`. Lab VMs
  are destroyed and recreated with new host keys; in your normal file that would cause scary
  "REMOTE HOST IDENTIFICATION HAS CHANGED" errors. `destroy` clears the lab file instead.

The `up` command, for each VM:

```bash
state="$(state_of "$n")"                    # Running / Stopped / Missing
case "$state" in
  Running) echo "==> $n already running" ;;
  Missing) sed "s|__LAB_PUBKEY__|$(cat "$KEY.pub")|" lab/cloud-init.yaml \
             | multipass launch "$IMAGE" --name "$n" --cpus "$CPUS" --memory "$MEMORY" \
                 --disk "$DISK" --cloud-init - --timeout 600 ;;
  *)       multipass start "$n" ;;
esac
```

So `up` is itself **idempotent**: run it twice, nothing is created twice. At the end it asks Multipass for each
VM's IP (`multipass info --format json`) and writes the **generated inventory** `ansible/inventory/lab-ips.yml`.

### ⌨️ Commands

```bash
cd /mnt/c/Users/Valin/Downloads/devops-project
time bash scripts/lab-vms.sh up
```

> 🧯 **Real error #3: Multipass can't read `/tmp`.** Our first version wrote the filled-in cloud-init to a temp
> file and passed its path:
> ```text
> Could not load cloud-init configuration: bad file: /tmp/tmp.6buClcRsKu
> Please ensure that Multipass can read it.
> ```
> Multipass is a **snap**, and its sandbox can't see `/tmp` (nor `/mnt/c`). **Fix:** `--cloud-init -` = read it
> from **stdin** (the pipe `sed … | multipass launch …`), so no file path is involved at all.

> 🧯 **Real error #4: `$'{\r'`.**
> ```text
> scripts/lab-vms.sh: line 30: syntax error near unexpected token `$'{\r''
> ```
> `\r` is the invisible "carriage return" of **Windows line endings (CRLF)**. A script edited by a Windows
> program had saved CRLF; bash reads `{\r` as a strange word. The repo's `.gitattributes` converts files to LF
> **when they're committed**, but a file you edit and run **before** committing can still have CRLF. Fix: convert
> it (`sed -i 's/\r$//' scripts/lab-vms.sh`) or set your editor to LF for this repo.

### 📤 Output (shortened: the progress spinners removed)

```text
==> creating the lab SSH key /home/valin/.ssh/devops-lab_ed25519 (ed25519, no passphrase: lab automation only)
==> launching k3s-server-1
Retrieving image: 100%
Launched: k3s-server-1 in zone1
==> launching k3s-agent-1
Launched: k3s-agent-1 in zone1
==> launching k3s-agent-2
Launched: k3s-agent-2 in zone1
==> wrote ansible/inventory/lab-ips.yml
  hosts:
    k3s-server-1:
      ansible_host: 10.97.0.210
    k3s-agent-1:
      ansible_host: 10.97.0.6
    k3s-agent-2:
      ansible_host: 10.97.0.253

real	7m24.035s
```

(7½ minutes the first time, including the one-time download of the Ubuntu 24.04 image.)

### ✅ Verify

```bash
bash scripts/lab-vms.sh status
bash scripts/lab-vms.sh ssh-test
```
```text
Name                    State             IPv4             Image               Zone
k3s-agent-1             Running           10.97.0.6        Ubuntu 24.04 LTS    zone1
k3s-agent-2             Running           10.97.0.253      Ubuntu 24.04 LTS    zone1
k3s-server-1            Running           10.97.0.210      Ubuntu 24.04 LTS    zone1
Warning: Permanently added '10.97.0.210' (ED25519) to the list of known hosts.
k3s-server-1: ssh ok, sudo=yes
Warning: Permanently added '10.97.0.6' (ED25519) to the list of known hosts.
k3s-agent-1: ssh ok, sudo=yes
Warning: Permanently added '10.97.0.253' (ED25519) to the list of known hosts.
k3s-agent-2: ssh ok, sudo=yes
```

"Permanently added" appears **once** per VM: that's `StrictHostKeyChecking=accept-new`, also called **TOFU**
(*trust on first use*): trust a new host's key the first time, refuse if it ever changes later.

> 📚 Your IPs will differ (Multipass hands them out). That's why they live in a **generated, git-ignored**
> file and never in committed code.

### 🧯 If you get stuck

| Symptom | First command | Likely cause |
|---|---|---|
| `launch failed: … KVM` / very slow | `ls -la /dev/kvm` | Nested virtualization off (old Windows 10, or WSL1) |
| `multipass: command not found` | open a new Ubuntu terminal | `/snap/bin` not in PATH yet |
| `Could not load cloud-init configuration: bad file` | — | A file path in `/tmp` or `/mnt/c`: pass it on stdin |
| `ssh-test`: `Connection timed out` | `multipass list` | VM not Running yet, or IP changed: run `up` again (rewrites `lab-ips.yml`) |
| `Permission denied (publickey)` | `multipass exec k3s-server-1 -- sudo cat /home/ops/.ssh/authorized_keys` | VM created with another key: `destroy` + `up` |

---

## Step 5.3: The control node

### 🎯 Objective
A control node with **exactly** the pinned versions, the same ones CI uses, that can reach the VMs.

### ❓ Why not the Ansible that's already in WSL?
Phase 0 installed Ansible from Ubuntu's PPA: `ansible [core 2.17.14]`. That version is **end-of-life** (no more
fixes) and isn't pinned anywhere in the repo. The current **ansible-core 2.22.0** needs **Python ≥ 3.13** on the
control node, but Ubuntu 22.04 (our WSL) has Python **3.10**.

### Attempt 1: a "toolbox" container (failed, and why)

The idea: put ansible-core, ansible-lint and the collections in a Docker image (Ansible's own name for that is an
**execution environment**). Same image on the laptop and in CI, nothing installed in WSL. We built it
(2 min 34 s, 622 MB) and asked it to ping the VMs:

```text
k3s-agent-1 | UNREACHABLE! => {
    "msg": "Task failed: Failed to connect to the host via ssh: ssh: connect to host 10.97.0.6 port 22: Connection timed out",
```

Also with `docker run --network host`. **Why:** Docker Desktop's engine runs in **its own** small VM with its own
network. The Multipass bridge `mpqemubrzone1` (`10.97.0.1/24`) exists only inside the Ubuntu distro, so a
container has no route to it.

**Decision:** the image stays, but only for the **checks** (lint + syntax check need no network: CI and
`ci-local.sh` use it, Step 5.9). Real runs use a **virtualenv in WSL**, installed from **the same two lock
files**, so the versions are identical.

### 👤 Install Python 3.13 (needs your sudo password, so you do it)

In the **Ubuntu** terminal (the *deadsnakes* PPA is the usual place for newer Pythons on Ubuntu, the same way
Phase 0 used the Ansible PPA):

```bash
sudo add-apt-repository -y ppa:deadsnakes/ppa
sudo apt-get update
sudo apt-get install -y python3.13 python3.13-venv
python3.13 --version
```
```text
Python 3.13.18
```

> 📚 This adds `python3.13` **next to** Ubuntu's `python3` (3.10). Nothing that uses `python3` changes.

### 📚 Concept: virtualenv

A **virtualenv** (venv) is a folder with its own Python and its own installed packages, separate from the
system. "Activating" it puts its `bin/` first in your `PATH`, so `ansible` means **the venv's** ansible.
`deactivate` switches back. Ours lives in WSL's own disk (`~/.venvs/devops-ansible`), not on `/mnt/c`, because
Linux files on the Windows disk are slow and have no real permissions.

### 📄 File: [`scripts/ansible-setup.sh`](../scripts/ansible-setup.sh)

```bash
python3.13 -m venv "$VENV"                                             # once
"$VENV/bin/pip" install -r ansible/requirements.txt                    # exact versions
export ANSIBLE_COLLECTIONS_PATH="$VENV/collections"
"$VENV/bin/ansible-galaxy" collection install -r ansible/requirements.yml -p "$VENV/collections" --upgrade
```

Re-run it after any version bump (e.g. a Dependabot PR on `ansible/requirements.txt`).

```bash
time bash scripts/ansible-setup.sh
```
```text
==> creating virtualenv /home/valin/.venvs/devops-ansible
==> installing Python packages (ansible/requirements.txt)
==> installing collections (ansible/requirements.yml) into /home/valin/.venvs/devops-ansible/collections
ansible [core 2.22.0]
ansible.posix                            2.2.2
community.general                        14.0.1
community.library_inventory_filtering_v1 1.1.5
kubernetes.core                          6.6.0
==> done. Now: source scripts/ansible-env.sh
real	1m35.392s
```

(`community.library_inventory_filtering_v1` wasn't asked for: `community.general` depends on it, so Galaxy
installs it too, like pip does with sub-dependencies.)

> 🧯 **Small real warning, fixed:** the first version printed `[WARNING]: The specified collections path
> '…/collections' is not part of the configured Ansible collections paths`. True: Ansible only looks there when
> `ANSIBLE_COLLECTIONS_PATH` says so. The script now sets it, and so does `ansible-env.sh`.

### 📄 File: [`scripts/ansible-env.sh`](../scripts/ansible-env.sh): `source`, don't run

```bash
source scripts/ansible-env.sh
```
```text
Ansible ready: ansible [core 2.22.0] | config: /mnt/c/Users/Valin/Downloads/devops-project/ansible/ansible.cfg
```

It activates the venv, sets two variables and `cd`s into `ansible/`. **`source`** (not `bash …`) because a script
started with `bash` runs in a **child** shell: its `activate`, `export` and `cd` would vanish when it ends.

| Variable | Why |
|---|---|
| `ANSIBLE_CONFIG` | On `/mnt/c` **every folder looks world-writable** to Linux. Ansible then **ignores** an `ansible.cfg` it finds in the current folder (someone else could have planted it), silently. Naming the file explicitly is allowed. |
| `ANSIBLE_COLLECTIONS_PATH` | Use our pinned collections, not the old ones bundled with the apt `ansible` package |

### ✅ Verify: the inventory and a first contact

```bash
ansible-inventory --graph
ansible all -m ansible.builtin.ping
```
```text
@all:
  |--@ungrouped:
  |--@k3s_cluster:
  |  |--@k3s_servers:
  |  |  |--k3s-server-1
  |  |--@k3s_agents:
  |  |  |--k3s-agent-1
  |  |  |--k3s-agent-2
k3s-server-1 | SUCCESS => {
    "ansible_facts": {
        "discovered_interpreter_python": "/usr/bin/python3.12"
    },
    "changed": false,
    "ping": "pong"
}
k3s-agent-2 | SUCCESS => { … "ping": "pong" }
k3s-agent-1 | SUCCESS => { … "ping": "pong" }
```

`ping` here is **not** the network ping: it's a module that logs in over SSH, runs Python and answers `pong`. If it
works, everything Ansible needs works. `discovered_interpreter_python` = Ansible found Python 3.12 on Ubuntu
24.04 by itself.

---

## Step 5.4: The project, file by file

### 🎯 Objective
Know where every setting lives, so you can change one thing without reading everything.

### 📄 File: [`ansible/ansible.cfg`](../ansible/ansible.cfg)

```ini
[defaults]
inventory = inventory/                 # the whole folder: hosts.yml + lab-ips.yml + group_vars/
roles_path = roles
result_format = yaml                   # readable output
callbacks_enabled = ansible.posix.profile_tasks   # timestamp per task + "slowest tasks" table at the end
gathering = smart                      # gather facts once, cache them (1 h, /tmp/ansible-facts)
interpreter_python = auto_silent
forks = 10                             # up to 10 hosts in parallel

[ssh_connection]
ssh_args = -o ControlMaster=auto -o ControlPersist=60s -o UserKnownHostsFile=~/.ssh/known_hosts.devops-lab -o StrictHostKeyChecking=accept-new -o IdentitiesOnly=yes
pipelining = true
```

- `ControlMaster`/`ControlPersist`: open **one** SSH connection per host and reuse it for 60 s (much faster).
- `IdentitiesOnly=yes`: offer **only** the key we configured, not every key in your SSH agent (servers count
  failed key offers as failed logins).
- `pipelining`: send modules through the open connection instead of copying temp files: ~2× faster.

### 📄 Files: the inventory

[`inventory/hosts.yml`](../ansible/inventory/hosts.yml), committed, says **who is in which group**:

```yaml
k3s_cluster:
  children:
    k3s_servers:
      hosts:
        k3s-server-1:
    k3s_agents:
      hosts:
        k3s-agent-1:
        k3s-agent-2:
```

`inventory/lab-ips.yml`, generated, git-ignored, says **where** they are (`ansible_host: 10.97.0.210`). Ansible
reads both files from the folder and **merges** hosts with the same name.

### 📄 Files: `group_vars/`: the variables, by group

| File | Applies to | Holds |
|---|---|---|
| [`all.yml`](../ansible/inventory/group_vars/all.yml) | every host, also `localhost` | login user `ops`, SSH key path, lab network CIDR (from facts), k3s API URL, kubeconfig path |
| [`k3s_cluster.yml`](../ansible/inventory/group_vars/k3s_cluster.yml) | the 3 VMs | `k3s_version` + `k3s_sha256`, pod/service CIDRs, **firewall rules** |
| [`k3s_servers.yml`](../ansible/inventory/group_vars/k3s_servers.yml) | server | `k3s_role: server`, taint `CriticalAddonsOnly=true:NoExecute` |
| [`k3s_agents.yml`](../ansible/inventory/group_vars/k3s_agents.yml) | agents | `k3s_role: agent` |

Two lines worth reading closely in `all.yml`:

```yaml
lab_network_cidr: "{{ ansible_facts.default_ipv4.network }}/{{ ansible_facts.default_ipv4.prefix }}"
k3s_server_ip: "{{ hostvars[groups['k3s_servers'][0]].ansible_host }}"
```

- The lab subnet is **read from each VM's facts** (`10.97.0.0` + `24` → `10.97.0.0/24`), so the firewall
  rules work on any laptop, whatever subnet Multipass picked.
- `hostvars[…]` = "the variables of **another** host": every host (and `localhost`) can find the server's IP
  without typing it twice.

> 📚 **Variable precedence, the short version** (lowest → highest): role `defaults/main.yml` → inventory
> `group_vars/all` → `group_vars/<group>` → `host_vars/<host>` → play `vars:` → task `vars:` → `-e` on the
> command line. Roles put **safe defaults** in `defaults/`; the inventory overrides them per environment.

### 📄 Files: pinned versions

- [`requirements.in`](../ansible/requirements.in) → [`requirements.txt`](../ansible/requirements.txt): same
  `pip-compile` pattern as `app/` (Phase 1). The `.in` says *what* (`ansible-core`, `ansible-lint`,
  `kubernetes`), the `.txt` pins *exactly* which versions of everything, including ~50 sub-dependencies (54 pinned packages in total).
- [`requirements.yml`](../ansible/requirements.yml): the collections, each with an exact `version:`.

### 📄 The three playbooks

```yaml
# provision.yml
- name: Provision every lab server
  hosts: k3s_cluster
  become: true
  roles: [base, ssh_hardening, firewall]
```

`k3s.yml` has **three plays**: first `hosts: k3s_servers`, then `hosts: k3s_agents` (agents need a running server
to join), then a short play back on the server that **waits until the platform add-ons are usable** (added after
Experiment D, Step 5.8). `deploy-app.yml` runs on `hosts: localhost` with `connection: local`: no SSH, it talks to the
Kubernetes API. `site.yml` just imports all three in order.

---

## Step 5.5: `provision.yml`: base, SSH hardening, firewall

### 🎯 Objective
Turn 3 fresh VMs into up-to-date, hardened servers: security updates on, only key logins, only one group may log
in, a firewall that blocks everything except what we list.

### ❓ Why
A fresh cloud VM is reachable by the whole internet within minutes. Bots try passwords on port 22 all day. The
order of business on any new server: **patch, lock SSH, firewall**, before installing anything valuable.

### 📄 Role `base` ([`roles/base/tasks/main.yml`](../ansible/roles/base/tasks/main.yml)), task by task

| Task | Module | What and why |
|---|---|---|
| Apply pending package updates | `ansible.builtin.apt` `upgrade: safe`, `cache_valid_time: 3600` | Like `apt-get update && apt-get upgrade`; skips the `update` if the package list is < 1 h old (faster re-runs) |
| Install base packages | `apt` `state: present` | `ca-certificates curl jq unattended-upgrades`. *present* = install if missing, **never** upgrade by surprise |
| Set the timezone | `community.general.timezone` | `Etc/UTC`: servers log in UTC, no daylight-saving jumps |
| Unattended upgrades (2 files) | `copy` + `template` | Security updates **daily**, but `Automatic-Reboot "false"`: a Kubernetes node must not reboot by itself (pods would die without warning) |
| SSH group + admin users | `group`, `user` (`append: true`, `password_lock: true`) | Creates `ssh-users`; puts `ops` in `sudo` + `ssh-users`; `append` = *add* groups, don't remove others |
| Exactly one key | `ansible.posix.authorized_key` `exclusive: true` | Any **other** key in `ops`'s `authorized_keys` is **removed**: a forgotten key can't stay |
| Break-glass user | `user` | `ubuntu` (used by `multipass shell`) also joins `ssh-users` |
| Swap off | `command: swapoff --all` only `when: swaptotal_mb > 0` + `replace` in `/etc/fstab` | Kubernetes expects no swap (predictable memory). Cloud images have none, so these **skip** |
| Reboot if required | `stat` `/var/run/reboot-required` → `ansible.builtin.reboot` | Only when an update asked for it (new kernel). `reboot` waits until SSH is back |

### 📄 Role `ssh_hardening`: lock SSH **without** locking yourself out

The setting file ([`templates/00-hardening.conf.j2`](../ansible/roles/ssh_hardening/templates/00-hardening.conf.j2)):

```text
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AuthenticationMethods publickey
AllowGroups ssh-users
MaxAuthTries 3
LoginGraceTime 30
ClientAliveInterval 300
ClientAliveCountMax 2
X11Forwarding no
AllowAgentForwarding no
PermitTunnel no
```

> 📚 **Why the file is called `00-…`.** `sshd_config` includes `/etc/ssh/sshd_config.d/*.conf` in **alphabetical
> order**, and for each setting the **first** value sshd sees wins. Ubuntu 24.04's image ships
> `60-cloudimg-settings.conf`. A file named `99-hardening.conf` would lose every conflict; `00-` wins all of
> them. This is the #1 "my hardening doesn't work" trap.

The tasks are built around **4 safety nets**:

1. **Guard:** read `id -nG ops`; `assert` that `ops` is in `ssh-users`. If not, stop **before** writing a file that
   would lock Ansible out (`AllowGroups` would refuse it).
2. **Validate before install:** `template: … validate: /usr/sbin/sshd -t -f %s`. Ansible writes the new file to a
   temp path, asks sshd to test it, and only then moves it in place. A typo never reaches the real file.
3. **Handler** `Restart sshd`, flushed right after (`meta: flush_handlers`). Restarting sshd does **not** cut open
   sessions, so Ansible's own connection survives.
4. **Prove it:** `sshd -T` prints the **effective** settings (all files merged). `assert` that they say what we
   want. That's what catches the "`99-` loses" trap.

### 📄 Role `firewall`: UFW

**UFW** (*Uncomplicated FireWall*) is Ubuntu's friendly front-end to the kernel's packet filter (iptables /
nftables). Our policy: **deny all incoming, allow all outgoing**, then an allow-list. The allow-list is in
`group_vars/k3s_cluster.yml` (it depends on what the servers *do*), the logic in the role:

| Port | From | For |
|---|---|---|
| 22/tcp | lab network only | SSH (Ansible, you, Multipass) |
| 6443/tcp | lab network | k3s API server (agents join, kubectl, helm) |
| 10250/tcp | lab network | kubelet (logs, exec, metrics) |
| 8472/udp | lab network | flannel **VXLAN**: pod-to-pod traffic between nodes, wrapped in UDP |
| 80, 443/tcp | lab network | Traefik: the app's front door |
| any | `10.42.0.0/16` (pods), `10.43.0.0/16` (services) | pods talking to their own node (DNS, API) |

> ⚠️ **Order matters:** the SSH rule is added **before** `state: enabled`. The other way round, "deny incoming"
> switches on while no SSH rule exists, and the next task can't connect.

### ⌨️ Commands

```bash
source scripts/ansible-env.sh          # if not done in this terminal yet
time ansible-playbook provision.yml
```

### 📤 Output, run 1 (shortened)

```text
PLAY [Provision every lab server] **********************************************

TASK [Gathering Facts] *********************************************************
ok: [k3s-server-1]
ok: [k3s-agent-1]
ok: [k3s-agent-2]

TASK [base : Apply pending package updates (safe upgrade, like "apt-get upgrade")] ***
changed: [k3s-server-1]
changed: [k3s-agent-2]
changed: [k3s-agent-1]
…
TASK [base : Turn swap off now (the kubelet expects predictable memory)] *******
skipping: [k3s-server-1]
…
TASK [base : Reboot (new kernel or core library)] ******************************
changed: [k3s-server-1]
…
TASK [ssh_hardening : Install the hardening drop-in (validated by sshd before it's put in place)] ***
changed: [k3s-server-1]
…
RUNNING HANDLER [ssh_hardening : Restart sshd] *********************************
changed: [k3s-server-1]
…
TASK [firewall : Allow the ports this server's role needs] *********************
changed: [k3s-server-1] => (item=6443/tcp from 10.97.0.0/24)
changed: [k3s-server-1] => (item=10250/tcp from 10.97.0.0/24)
changed: [k3s-server-1] => (item=8472/udp from 10.97.0.0/24)
[ERROR]: Task failed: Module failed: Invalid command syntax in run_command: No closing quotation
failed: [k3s-server-1] (item=80/tcp from 10.97.0.0/24) => {… "comment": "Traefik HTTP (the app's front door)", …}
…
PLAY RECAP *********************************************************************
k3s-agent-1                : ok=21   changed=11   unreachable=0    failed=1    skipped=1    rescued=0    ignored=0
k3s-agent-2                : ok=21   changed=11   unreachable=0    failed=1    skipped=1    rescued=0    ignored=0
k3s-server-1               : ok=21   changed=11   unreachable=0    failed=1    skipped=1    rescued=0    ignored=0

TASKS RECAP ********************************************************************
base : Apply pending package updates (safe upgrade, like "apt-get upgrade") - 595.51s
base : Reboot (new kernel or core library) ----------------------------- 80.41s
```

How to read it:
- Every task prints one line per host: `ok` (already right), `changed` (fixed it), `skipping`, `failed`.
- **`PLAY RECAP`** is the score card. **`TASKS RECAP`** (from the `profile_tasks` callback) lists the slowest
  tasks: here, 10 minutes of package updates (the image was ~6 weeks old) and a reboot for the new kernel.
- `[WARNING]: Module remote_tmp /root/.ansible/tmp did not exist and was created…` also appeared once: Ansible
  made its temp folder for root the first time it used `become`. Harmless, one-time.

> 🧯 **Real error #5: an apostrophe in a firewall comment.** `"Traefik HTTP (the app's front door)"` →
> `No closing quotation`. The `ufw` module builds a command line and splits it like a shell does; a lone `'`
> opens a quote that never closes. **Fix:** no apostrophes in UFW comments (now
> `"Traefik HTTP, the front door of the app"`, with a warning in the role's defaults). Good news: the task failed
> **before** "Turn the firewall on", so nothing was half-applied.

Run 2, after the fix:

```text
changed: [k3s-server-1] => (item=80/tcp from 10.97.0.0/24)
…
k3s-agent-1                : ok=20   changed=2    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0
k3s-agent-2                : ok=20   changed=2    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0
k3s-server-1               : ok=20   changed=2    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0
real	1m18.094s
```

`changed=2` = the missing port-80 rule + switching UFW on. **Everything else was already right**, so Ansible
didn't touch it: that's idempotency at work.

### ✅ Verify (from WSL, as an outsider would)

To keep the commands short below, `LAB_SSH` stands for
`ssh -i ~/.ssh/devops-lab_ed25519 -o UserKnownHostsFile=~/.ssh/known_hosts.devops-lab`:

```bash
LAB_SSH="ssh -i $HOME/.ssh/devops-lab_ed25519 -o UserKnownHostsFile=$HOME/.ssh/known_hosts.devops-lab"
$LAB_SSH ops@10.97.0.210 "sudo ufw status verbose"
```
```text
Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), disabled (routed)

To                         Action      From
--                         ------      ----
22/tcp                     LIMIT IN    Anywhere                   # SSH (Ansible + admins), rate-limited
6443/tcp                   ALLOW IN    10.97.0.0/24               # k3s API server (agents + kubectl)
10250/tcp                  ALLOW IN    10.97.0.0/24               # kubelet (metrics, logs, exec)
8472/udp                   ALLOW IN    10.97.0.0/24               # flannel VXLAN: pod-to-pod across nodes
443/tcp                    ALLOW IN    10.97.0.0/24               # Traefik HTTPS
Anywhere                   ALLOW IN    10.42.0.0/16               # pods talking to the node
Anywhere                   ALLOW IN    10.43.0.0/16               # services talking to the node
80/tcp                     ALLOW IN    10.97.0.0/24               # Traefik HTTP, the front door of the app
22/tcp (v6)                LIMIT IN    Anywhere (v6)              # SSH (Ansible + admins), rate-limited
```

(That's the first version's SSH rule, `LIMIT`. Keep reading: it bit us a minute later.)

```bash
$LAB_SSH ops@10.97.0.210 "sudo sshd -T | grep -E '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|allowgroups|maxauthtries|x11forwarding) '"
$LAB_SSH ops@10.97.0.210 "ls /etc/ssh/sshd_config.d/"
ssh -o UserKnownHostsFile=~/.ssh/known_hosts.devops-lab -o PubkeyAuthentication=no -o PreferredAuthentications=password ops@10.97.0.210   # try a password
$LAB_SSH root@10.97.0.210                                                                       # try root
```
```text
maxauthtries 3
permitrootlogin no
passwordauthentication no
kbdinteractiveauthentication no
x11forwarding no
allowgroups ssh-users

00-hardening.conf
60-cloudimg-settings.conf

ops@10.97.0.210: Permission denied (publickey).
root@10.97.0.210: Permission denied (publickey).
```

Passwords and root are refused; the server only offers `publickey`.

### 🧯 Real mistake #6: our own firewall locked us out

The **6th** SSH command of that check, a few seconds later:

```text
ssh: connect to host 10.97.0.210 port 22: Connection refused
```

and even the break-glass door failed: `multipass exec k3s-server-1 -- …` → `exec failed: ssh connection failed:
'Connection refused'` (Multipass also uses SSH, from the same IP). One of the other VMs showed us the mechanism:

```bash
$LAB_SSH ops@10.97.0.6 "sudo iptables -S ufw-user-input | grep 22; sudo iptables -S ufw-user-limit"
```
```text
-A ufw-user-input -p tcp -m tcp --dport 22 -m conntrack --ctstate NEW -m recent --set --name DEFAULT --mask 255.255.255.255 --rsource
-A ufw-user-input -p tcp -m tcp --dport 22 -m conntrack --ctstate NEW -m recent --update --seconds 30 --hitcount 6 --name DEFAULT --mask 255.255.255.255 --rsource -j ufw-user-limit
-A ufw-user-limit -m limit --limit 3/min -j LOG --log-prefix "[UFW LIMIT BLOCK] "
-A ufw-user-limit -j REJECT --reject-with icmp-port-unreachable
```

**What happened.** `ufw limit` = "remember every **new** connection's source IP; the **6th** within **30 s** is
rejected". Rejected with `icmp-port-unreachable`, which SSH reports as *Connection refused*. Every tool here
(our checks, Ansible, `multipass exec`) connects **from the same IP**, `10.97.0.1` (the WSL side of the bridge).
And every refused retry counts again, so retrying keeps the door shut. Once we stopped for 30 s, it opened, and
the server's kernel log confirmed it:

```text
Nov 30 01:40:13 k3s-server-1 kernel: [UFW LIMIT BLOCK] IN=eth0 OUT= … SRC=10.97.0.1 DST=10.97.0.210 …
```

**Fix (in the role, so it's fixed everywhere):** rate-limiting is the wrong tool when all admin traffic comes from
one address. The pro pattern: **SSH only from the management network** (in a company: the VPN or bastion subnet),
and keys-only already makes password guessing useless.

```yaml
- name: Allow SSH from the management network first, so turning the firewall on can't lock us out
  community.general.ufw:
    rule: allow
    from_ip: "{{ firewall_ssh_from }}"        # default: lab_network_cidr
    port: "{{ firewall_ssh_port }}"
    proto: tcp
    comment: "SSH from the management network (Ansible, admins, multipass)"

- name: Remove the old rate-limited SSH rule
  community.general.ufw:
    rule: limit
    port: "{{ firewall_ssh_port }}"
    proto: tcp
    delete: true
```

> 📚 **Removing something with Ansible.** Deleting the old task from the role would **not** remove the rule from
> the servers: Ansible has no state, it only does what tasks say. So we keep a task that says "this rule must be
> **absent**". Note the order: the new `allow` first, the `delete` second, so SSH is never closed in between.

Run 3, with `--diff` (show the changed lines of every file):

```bash
ansible-playbook provision.yml --diff
```
```text
TASK [ssh_hardening : Install the hardening drop-in (validated by sshd before it's put in place)] ***
--- before: /etc/ssh/sshd_config.d/00-hardening.conf
+++ after: /home/valin/.ansible/tmp/ansible-local-23308r6km8cn0/tmpkrycda5f/00-hardening.conf.j2
-# FIRST value it sees for a setting wins. Ubuntu's cloud image ships
-# 50-cloud-init.conf; a "99-hardening.conf" would lose to it. "00-" always wins.
+# FIRST value it sees for a setting wins. Ubuntu 24.04's cloud image ships
+# 60-cloudimg-settings.conf; a "99-hardening.conf" would lose to it. "00-" always wins.
changed: [k3s-agent-1]
…
TASK [firewall : Allow SSH from the management network first, so turning the firewall on can't lock us out] ***
changed: [k3s-agent-2]
…
TASK [firewall : Remove the old rate-limited SSH rule] *************************
changed: [k3s-server-1]
…
k3s-agent-1                : ok=22   changed=4    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0
real	1m35.885s
```

(The comment fix in the sshd file came from what we saw in `ls /etc/ssh/sshd_config.d/` above: the file is called
`60-cloudimg-settings.conf` on 24.04, not `50-cloud-init.conf` as our first comment said.)

### 🧯 If you get stuck

| Symptom | First command | Likely cause |
|---|---|---|
| `UNREACHABLE … Connection refused` right after many SSH commands | wait 30 s, try once | An old `ufw limit` rule (fixed in the role; re-run `provision.yml`) |
| `UNREACHABLE … Permission denied (publickey)` for `ops` | `multipass exec <vm> -- id ops` | `ops` not in `ssh-users` (someone edited groups): `multipass shell <vm>`, then `sudo usermod -aG ssh-users ops` |
| `ops is not in group ssh-users: hardening now would lock Ansible out` | — | The guard worked: run the full `provision.yml` (role `base` first) |
| `failed to validate` on the sshd template | read the message | A typo in the template: sshd refused it, the live file is untouched |
| `No closing quotation` (ufw) | — | An apostrophe in a rule comment |
| Every host `changed` on every run | `ansible-playbook provision.yml --diff` | A task isn't idempotent: the diff shows what flips back and forth |

---

## Step 5.6: `k3s.yml`: a Kubernetes cluster on the VMs

### 🎯 Objective
Install a 3-node Kubernetes cluster (1 server, 2 agents) on the hardened VMs, with nothing downloaded that isn't
pinned and checksummed, and copy its admin access to WSL.

### 📚 Concept: k3s

**k3s** is a full, certified Kubernetes in **one ~70 MB binary**, made for small machines (edge, labs, CI).
Same API, same `kubectl`, same Helm charts as kind or AKS. Its words:

| Word | Meaning | Here |
|---|---|---|
| **server** | A node running the control plane (API server, scheduler, controllers) + the datastore | `k3s-server-1` |
| **agent** | A worker node: kubelet + container runtime, runs pods | `k3s-agent-1`, `k3s-agent-2` |
| **join token** | Secret an agent presents to the server to join | generated by the server on first start |
| **packaged add-ons** | What k3s installs by itself: CoreDNS, **Traefik** (ingress/gateway), **ServiceLB** (LoadBalancer on node IPs), local-path storage, metrics-server | all used below |
| **auto-deploying manifests** | Every YAML file in `/var/lib/rancher/k3s/server/manifests/` is applied by k3s **itself**, at start and on every change | our Traefik settings + Gateway |
| **HelmChartConfig** | k3s object to pass extra values to a packaged chart (Traefik) | turns on Gateway API |

### ❓ Why not `curl -sfL https://get.k3s.io | sh -`?
That's the official quick start: download a script from the internet and run it as root. Fine to try k3s once;
wrong for automation: **what** runs depends on what the server sends **today**, nothing is pinned, nothing is
reviewed. Our role does what the script does, visibly: download one **pinned** binary, **verify** its SHA-256,
write a config file and a systemd unit.

### 📄 Role `k3s`, file by file

**[`tasks/main.yml`](../ansible/roles/k3s/tasks/main.yml)**: one role for both kinds of node. `assert` that
`k3s_role` is `server` or `agent`, `import_tasks: install.yml` (shared), then `include_tasks: server.yml` *or*
`agent.yml`.

**[`tasks/install.yml`](../ansible/roles/k3s/tasks/install.yml)**:

```yaml
- name: Download the pinned k3s binary, refused if its SHA-256 doesn't match {{ k3s_version }}
  ansible.builtin.get_url:
    url: "https://github.com/k3s-io/k3s/releases/download/{{ k3s_version | urlencode }}/k3s"
    dest: "{{ k3s_bin }}"                       # /usr/local/bin/k3s
    checksum: "sha256:{{ k3s_sha256 }}"
    mode: "0755"
  notify: Restart k3s
```

- `urlencode`: the version `v1.37.2+k3s1` contains `+`, which must be written `%2B` in a URL.
- `checksum:` the file is refused if its fingerprint doesn't match the one in `group_vars` (copied from the
  release's `sha256sum-amd64.txt`). It also makes the task idempotent: a file with the right checksum is `ok`.
- Then: symlinks `kubectl`, `crictl`, `ctr` → `k3s` (one binary, many commands), `/etc/rancher/k3s/`, and the
  systemd unit from [`templates/k3s.service.j2`](../ansible/roles/k3s/templates/k3s.service.j2) (the same unit the
  official script writes: `Type=notify`, `KillMode=process`, `Restart=always`…).

> 🧯 **Caught before it ran: comments in systemd files.** Our first unit template had
> `KillMode=process # on stop, kill k3s only…`. systemd has **no end-of-line comments**: the `# …` would have
> become part of the value. Comments go on their own line.

**[`templates/config.yaml.j2`](../ansible/roles/k3s/templates/config.yaml.j2)**: k3s reads
`/etc/rancher/k3s/config.yaml` at start; each key = one command-line flag. Rendered on the **server**:

```yaml
node-ip: 10.97.0.210
advertise-address: 10.97.0.210
tls-san:
  - 10.97.0.210              # the API certificate is valid for this IP (kubectl from WSL)
cluster-cidr: 10.42.0.0/16
service-cidr: 10.43.0.0/16
write-kubeconfig-mode: "0600"
secrets-encryption: true     # Secrets are encrypted inside the datastore (otherwise only base64)
node-taint:
  - CriticalAddonsOnly=true:NoExecute
```

On an **agent** it's just `node-ip`, `server: https://10.97.0.210:6443` and `token: …` (file mode `0600`, and the
task has `no_log: true` so the token never appears in output, not even with `--diff`).

> 📚 **Why `node-ip` explicitly?** A machine with **two** network cards (very common: Vagrant/VirtualBox VMs have a
> NAT card with the **same** IP `10.0.2.15` on every VM, plus a private one) makes k3s pick the wrong one, and the
> nodes can't reach each other. Multipass VMs have one card, so it'd work here by luck; we never rely on luck.

> 📚 **Why the taint?** `CriticalAddonsOnly=true:NoExecute` keeps **our** pods off the control plane; only k3s's
> own add-ons (which tolerate it) run there. Same idea as AKS's separate "system" and "user" node pools: an app
> eating all memory can't take the API server down with it.

**[`tasks/server.yml`](../ansible/roles/k3s/tasks/server.yml)**, in order: config → manifests folder → the two
platform manifests → **flush handlers** (start/restart) → "keep running + enabled at boot" → wait until
`k3s kubectl get --raw=/readyz` answers `ok` (`until`/`retries`/`delay` = poll, up to 30 × 5 s) → read
`/etc/rancher/k3s/k3s.yaml` (`slurp`) → write it on the control node (`delegate_to: localhost`) with two changes:
`https://127.0.0.1:6443` → the server's IP, and the names `default` → `devops-lab-k3s`.

**[`tasks/wait_platform.yml`](../ansible/roles/k3s/tasks/wait_platform.yml)** (3rd play of `k3s.yml`, added after
Experiment D found a race condition): wait until the `HTTPRoute` CRD is `Established` and the Gateway `main` is
`Programmed`, so "k3s.yml finished" means "you can deploy now".

**[`tasks/agent.yml`](../ansible/roles/k3s/tasks/agent.yml)**:

```yaml
- name: Read the join token from the server
  ansible.builtin.slurp:
    src: /var/lib/rancher/k3s/server/node-token
  delegate_to: "{{ groups['k3s_servers'][0] }}"   # run THIS task on the server…
  run_once: true                                  # …once, not once per agent
  register: k3s_node_token
  no_log: true
```

The token is **never stored** in Git, the inventory or a vault: it's read from the server at run time, used,
forgotten. Then config → flush handlers → running + enabled → wait until the **server** says the node is `Ready`
(`kubectl wait node/<name> --for=condition=Ready`, delegated to the server).

**The platform manifests** (templates, copied to the auto-deploy folder):

```yaml
# traefik-config.yaml: values for k3s's packaged Traefik chart
apiVersion: helm.cattle.io/v1
kind: HelmChartConfig
metadata: { name: traefik, namespace: kube-system }
spec:
  valuesContent: |-
    providers:
      kubernetesGateway:
        enabled: true          # Traefik understands Gateway API objects (Gateway, HTTPRoute)
    gateway:
      enabled: false           # we write our own Gateway:
```
```yaml
# gateway-main.yaml: the front door, same NAME as on kind (k8s/platform/gateway.yaml)
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: { name: main, namespace: kube-system }
spec:
  gatewayClassName: traefik
  listeners:
    - name: web
      protocol: HTTP
      port: 8000               # Traefik's "web" entrypoint inside its pod; its Service maps node port 80 → 8000
      allowedRoutes:
        namespaces: { from: All }
```

> 💡 This is the payoff of **Gateway API** (Phase 3): on kind, Envoy Gateway implemented the Gateway `main`; here
> Traefik does. Our chart's `HTTPRoute` doesn't care which one: only the Gateway's **namespace** differs.

### ⌨️ Commands

```bash
time ansible-playbook k3s.yml
```

### 📤 Output (shortened)

```text
PLAY [Install the k3s server (control plane)] **********************************
TASK [k3s : Download the pinned k3s binary, refused if its SHA-256 doesn't match v1.37.2+k3s1] ***
changed: [k3s-server-1]
TASK [k3s : Add kubectl, crictl and ctr (all three are the same k3s binary)] ***
changed: [k3s-server-1] => (item=kubectl)
changed: [k3s-server-1] => (item=crictl)
changed: [k3s-server-1] => (item=ctr)
…
TASK [k3s : Platform manifests (Traefik with Gateway API, Gateway "main")] *****
changed: [k3s-server-1] => (item=traefik-config.yaml)
changed: [k3s-server-1] => (item=gateway-main.yaml)
TASK [k3s : Start k3s now and at every boot] ***********************************
changed: [k3s-server-1]
RUNNING HANDLER [k3s : Restart k3s] ********************************************
changed: [k3s-server-1]
TASK [k3s : Wait until the API server answers "ok"] ****************************
ok: [k3s-server-1]
TASK [k3s : Save it on the control node, pointing at this server's IP] *********
changed: [k3s-server-1 -> localhost]

PLAY [Install the k3s agents (workers) and join them to the server] ************
…
TASK [k3s : Read the join token from the server] *******************************
ok: [k3s-agent-1 -> k3s-server-1]
…
TASK [k3s : Wait until the server reports this node Ready] *********************
ok: [k3s-agent-2 -> k3s-server-1(10.97.0.210)]
ok: [k3s-agent-1 -> k3s-server-1(10.97.0.210)]

PLAY RECAP *********************************************************************
k3s-agent-1                : ok=11   changed=7    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0
k3s-agent-2                : ok=10   changed=7    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0
k3s-server-1               : ok=14   changed=10   unreachable=0    failed=0    skipped=1    rescued=0    ignored=0

TASKS RECAP ********************************************************************
k3s : Start the k3s agent now and at every boot ----------------------- 131.37s
k3s : Start k3s now and at every boot ---------------------------------- 33.72s
k3s : Restart k3s ------------------------------------------------------ 30.65s
k3s : Restart k3s ------------------------------------------------------ 22.44s
real	5m3.124s
```

- `-> localhost` / `-> k3s-server-1`: that task ran **somewhere else** on behalf of this host (`delegate_to`).
- `agent-2` has one `ok` less: the token task ran only once (`run_once`), on behalf of `agent-1`.

> 🧯 **Real waste #7: start, then restart.** Look at the order: "Start k3s" (34 s) and **right after** "Restart
> k3s" (31 s). The handler had been **notified** by the binary/config/unit tasks, so after starting k3s for the
> first time, Ansible restarted it. Harmless, but one start too many (≈1 min per run on a fresh cluster).
> **Fix:** flush handlers **before** the "keep it running" task. On a first run, the handler's
> `state: restarted` also **starts** a stopped service; afterwards "started" just reports `ok`.

### ✅ Verify: the cluster, from WSL

Ansible wrote `~/.kube/devops-lab-k3s.yaml` (mode 600). Use it **explicitly**, so your Phase 4 kind cluster in
`~/.kube/config` is never touched:

```bash
export KUBECONFIG=~/.kube/devops-lab-k3s.yaml
kubectl config get-contexts
kubectl get nodes -o wide
```
```text
CURRENT   NAME             CLUSTER          AUTHINFO         NAMESPACE
*         devops-lab-k3s   devops-lab-k3s   devops-lab-k3s
NAME           STATUS   ROLES           AGE     VERSION        INTERNAL-IP   EXTERNAL-IP   OS-IMAGE             KERNEL-VERSION              CONTAINER-RUNTIME
k3s-agent-1    Ready    <none>          2m19s   v1.37.2+k3s1   10.97.0.6     <none>        Ubuntu 24.04.5 LTS   6.8.0-151-generic (amd64)   containerd://2.3.7-k3s1
k3s-agent-2    Ready    <none>          2m19s   v1.37.2+k3s1   10.97.0.253   <none>        Ubuntu 24.04.5 LTS   6.8.0-151-generic (amd64)   containerd://2.3.7-k3s1
k3s-server-1   Ready    control-plane   4m3s    v1.37.2+k3s1   10.97.0.210   <none>        Ubuntu 24.04.5 LTS   6.8.0-151-generic (amd64)   containerd://2.3.7-k3s1
```

```bash
kubectl get pods -A -o wide
```
```text
NAMESPACE     NAME                                      READY   STATUS      RESTARTS      AGE     IP          NODE
kube-system   coredns-577d995dff-znmqx                  1/1     Running     0             3m29s   10.42.0.4   k3s-server-1
kube-system   helm-install-gateway-api-crd-l5pgg        0/1     Completed   0             3m29s   <none>      k3s-agent-2
kube-system   helm-install-traefik-27w4m                0/1     Completed   2 (91s ago)   3m29s   <none>      k3s-agent-2
kube-system   helm-install-traefik-crd-czxv8            0/1     Completed   0             3m29s   <none>      k3s-agent-2
kube-system   local-path-provisioner-56c6584955-qg5v4   1/1     Running     0             3m29s   10.42.0.3   k3s-server-1
kube-system   metrics-server-778c4649b4-7s76v           1/1     Running     0             3m29s   10.42.0.2   k3s-server-1
kube-system   svclb-traefik-9c8bc945-dx8wx              2/2     Running     0             75s     10.42.2.5   k3s-agent-2
kube-system   svclb-traefik-9c8bc945-fgknn              2/2     Running     0             75s     10.42.1.2   k3s-agent-1
kube-system   svclb-traefik-9c8bc945-m54c8              2/2     Running     0             75s     10.42.0.5   k3s-server-1
kube-system   traefik-8598c58f68-cnvqb                  1/1     Running     0             75s     10.42.1.3   k3s-agent-1
```

How to read it:
- Each node got its own pod subnet: `10.42.0.x` server, `10.42.1.x` agent-1, `10.42.2.x` agent-2 (flannel).
- k3s's add-ons (CoreDNS, local-path, metrics-server) run on the **tainted** server: they tolerate the taint.
- `helm-install-*` are **one-shot Jobs** of k3s's built-in Helm controller, installing the packaged charts. The
  Traefik one restarted twice: it waited for the CRDs chart to finish. Normal.
- `svclb-traefik-*` on **every** node = **ServiceLB**: k3s's simple LoadBalancer. It makes port 80/443 of **each
  node's IP** forward to Traefik.

```bash
kubectl get gatewayclass,gateway -A
kubectl get svc -n kube-system traefik
kubectl get helmchart -n kube-system
```
```text
NAME                                             CONTROLLER                      ACCEPTED   AGE
gatewayclass.gateway.networking.k8s.io/traefik   traefik.io/gateway-controller   True       75s

NAMESPACE     NAME                                     CLASS     ADDRESS       PROGRAMMED   AGE
kube-system   gateway.gateway.networking.k8s.io/main   traefik   10.97.0.210   True         67s

NAME      TYPE           CLUSTER-IP      EXTERNAL-IP                         PORT(S)                      AGE
traefik   LoadBalancer   10.43.250.106   10.97.0.210,10.97.0.253,10.97.0.6   80:30095/TCP,443:32702/TCP   77s

NAME                                       REPO   CHART                                                                        VERSION   TARGETNAMESPACE   BOOTSTRAP   FAILED
helmchart.helm.cattle.io/gateway-api-crd          https://%{KUBERNETES_API}%/static/charts/gateway-api-crd-1.6.301.tgz                                                 False
helmchart.helm.cattle.io/traefik                  https://%{KUBERNETES_API}%/static/charts/traefik-41.6.101+up41.6.1.tgz                                               False
helmchart.helm.cattle.io/traefik-crd              https://%{KUBERNETES_API}%/static/charts/traefik-crd-41.6.101+up41.6.1.tgz                                           False
```

- `PROGRAMMED True` = Traefik accepted our Gateway and is serving it.
- k3s 1.37 ships a `gateway-api-crd` chart: the Gateway API types come **with** k3s; we didn't have to install them
  (on kind, Envoy Gateway's chart brought them).

### 🧯 If you get stuck

| Symptom | First command | Likely cause |
|---|---|---|
| `Wait until the API server answers "ok"` fails after 30 retries | `multipass exec k3s-server-1 -- sudo journalctl -u k3s -n 50` | Bad config value, or not enough RAM |
| Agent never `Ready` | `multipass exec k3s-agent-1 -- sudo journalctl -u k3s-agent -n 50` | Can't reach `:6443` (firewall rule missing) or wrong token |
| `get_url` … `checksum mismatch` | compare with the release's `sha256sum-amd64.txt` | `k3s_version` bumped without `k3s_sha256` (always both) |
| `kubectl` from WSL: `x509: certificate is valid for …, not 10.x.y.z` | `grep -A2 tls-san /etc/rancher/k3s/config.yaml` | Server IP changed (VM recreated): re-run `k3s.yml` |
| `kubectl` talks to the **kind** cluster | `kubectl config current-context` | `KUBECONFIG` not exported in this terminal |
| Gateway `PROGRAMMED False` | `kubectl describe gateway main -n kube-system` | Listener port isn't Traefik's entrypoint port (8000) |

---

## Step 5.7: `deploy-app.yml`: our app on the k3s cluster

### 🎯 Objective
Deploy the **same** `helm/taskapi` chart (image from GHCR) on k3s, and prove it answers through the front door.

### 📄 File: [`helm/taskapi/values-k3s.yaml`](../helm/taskapi/values-k3s.yaml): only the differences

```yaml
httpRoute:
  hostname: taskapi.k3s.lab
  gateway:
    name: main
    namespace: kube-system     # on kind it was envoy-gateway-system
  disablePanicMode: false      # that switch is an Envoy Gateway object (BackendTrafficPolicy); Traefik has no such type
podDisruptionBudget:
  enabled: true                # 2 replicas on 2 workers: draining one node keeps 1 pod serving
```

> 🧯 **Avoided by reading the chart first:** `values.yaml` has `disablePanicMode: true`, which renders a
> `BackendTrafficPolicy`, a type that exists **only** where Envoy Gateway is installed. On k3s, Helm would fail with
> "no matches for kind BackendTrafficPolicy". Turning it off here is a per-cluster choice, so it lives in the
> per-cluster values file.

### 📄 Role `taskapi` ([`tasks/main.yml`](../ansible/roles/taskapi/tasks/main.yml))

```yaml
- name: Install or upgrade the taskapi Helm release
  kubernetes.core.helm:
    kubeconfig: "{{ taskapi_kubeconfig }}"            # ~/.kube/devops-lab-k3s.yaml
    name: taskapi
    chart_ref: "{{ playbook_dir }}/../helm/taskapi"   # the chart in this repo
    release_namespace: taskapi
    create_namespace: true
    values_files: ["{{ taskapi_chart_path }}/values-k3s.yaml"]
    wait: true                                       # success = every pod Ready, migration Job done
    timeout: 10m
    atomic: true                                     # a failed upgrade rolls itself back

- name: Smoke test, GET /health through the Gateway
  ansible.builtin.uri:
    url: "http://{{ k3s_server_ip }}/health"
    headers: { Host: taskapi.k3s.lab }               # the HTTPRoute matches on this hostname
    status_code: 200
  retries: 12
  delay: 5
  until: taskapi_health.status == 200
```

`kubernetes.core.helm` runs the `helm` CLI (v4.3.2, already in WSL since Phase 0) with these arguments, and is
idempotent: if the release already has this chart + these values, it reports `ok` and does nothing.

### ⌨️ Commands + 📤 Output

```bash
time ansible-playbook deploy-app.yml
```
```text
PLAY [Deploy the app with Helm] ************************************************
TASK [taskapi : Install or upgrade the taskapi Helm release] *******************
[DEPRECATION WARNING]: The 'wait_timeout' parameter is deprecated and will be removed in version 7.0.0. Use 'timeout'
instead. This feature will be removed from collection 'kubernetes.core' version 7.0.0.
[DEPRECATION WARNING]: The 'status.values' return value is deprecated and will be removed in version 8.0.0. Use
'status.release_values' instead. This feature will be removed from collection 'kubernetes.core' version 8.0.0.
changed: [localhost]
TASK [taskapi : Smoke test, GET /health through the Gateway] *******************
ok: [localhost]
TASK [taskapi : Show what /health answered] ************************************
ok: [localhost] => {
    "msg": "http://10.97.0.210/health (Host: taskapi.k3s.lab) → {'status': 'ok', 'version': 'sha-2273a31'}"
}
PLAY RECAP *********************************************************************
localhost                  : ok=3    changed=1    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
real	2m16.484s
```

- The first deprecation warning was ours (`wait_timeout:`): renamed to `timeout:` right after. Read deprecation
  warnings when they appear: they are next year's errors.
- The second one comes from inside the collection itself (a return value it still fills in); nothing to do on our
  side.

### ✅ Verify from WSL (as a user of the app would)

```bash
export KUBECONFIG=~/.kube/devops-lab-k3s.yaml
helm list -n taskapi
kubectl get pods,pvc,httproute -n taskapi -o wide
```
```text
NAME   	NAMESPACE	REVISION	UPDATED                                	STATUS  	CHART        	APP VERSION
taskapi	taskapi  	1       	2026-11-30 02:48:54.454390167 +0100 CET	deployed	taskapi-0.1.0	sha-2273a31

NAME                           READY   STATUS      RESTARTS   AGE     IP          NODE
pod/taskapi-74c77664cf-h5bfp   1/1     Running     0          2m26s   10.42.2.6   k3s-agent-2
pod/taskapi-74c77664cf-spnfr   1/1     Running     0          2m25s   10.42.1.4   k3s-agent-1
pod/taskapi-migrate-swkvv      0/1     Completed   0          64s     10.42.1.5   k3s-agent-1
pod/taskapi-postgres-0         1/1     Running     0          2m24s   10.42.2.8   k3s-agent-2

NAME                                            STATUS   VOLUME                                     CAPACITY   ACCESS MODES   STORAGECLASS
persistentvolumeclaim/data-taskapi-postgres-0   Bound    pvc-0192c3ea-6dd3-4d9f-b4c2-f799424d21cd   1Gi        RWO            local-path

NAME                                          HOSTNAMES             AGE
httproute.gateway.networking.k8s.io/taskapi   ["taskapi.k3s.lab"]   2m24s
```

- No app pod on `k3s-server-1`: the taint works. One API pod per worker.
- The database volume comes from k3s's **local-path** provisioner: a folder on the node's disk. Simple, but tied to
  that node (if `k3s-agent-2` died for good, so would the data: Experiment C shows what that means).

Now write and read data **through different nodes** (ServiceLB answers on every node IP):

```bash
curl -s -H 'Host: taskapi.k3s.lab' http://10.97.0.6/health
curl -s -H 'Host: taskapi.k3s.lab' -H 'Content-Type: application/json' -d '{"title":"learn ansible"}' http://10.97.0.253/tasks
curl -s -H 'Host: taskapi.k3s.lab' http://10.97.0.210/tasks
curl -s -o /dev/null -w '%{http_code}\n' -H 'Host: wrong.example' http://10.97.0.210/health
```
```text
{"status":"ok","version":"sha-2273a31"}
{"id":1,"title":"learn ansible","done":false,"created_at":"2026-11-30T01:51:21.428530Z"}
[{"id":1,"title":"learn ansible","done":false,"created_at":"2026-11-30T01:51:21.428530Z"}]
404
```

Written via agent-2's IP, read back via the server's IP: the request crossed nodes through flannel's VXLAN tunnel
(port 8472/udp, allowed by our firewall), and PostgreSQL kept it. A hostname the Gateway doesn't know → `404`
from Traefik.

> 💡 **Why `-H 'Host: …'`?** There's no DNS name for the lab. The `Host` header is what a browser sends for
> `http://taskapi.k3s.lab/`; Traefik routes on it. To use a browser, you could add `10.97.0.210 taskapi.k3s.lab` to
> WSL's `/etc/hosts` (from Windows, the VMs aren't reachable: their network lives inside WSL).

### 📚 Programmer vs DevOps: what changed for the app team?

Nothing in the code, nothing in the chart's templates. One new **values file** per cluster, the same pattern as
`values-dev.yaml` / `values-prod.yaml`. The chart runs on kind (Envoy Gateway) and on k3s (Traefik) because it
speaks the **standard** Gateway API; the platform team owns which implementation sits behind the Gateway `main`.

---

## Step 5.8: 🧪 Experiments: break things on purpose

### 🎯 Objective
See with your own eyes the promises of configuration management: **re-running is safe**, **hand changes are
found and repaired**, **the system survives losing a machine** (or shows you where it doesn't), and **the code is
enough to rebuild everything**.

| # | Experiment | Question it answers |
|---|---|---|
| A | Idempotency | "Can I run the whole thing again at any time without breaking anything?" |
| B | Drift + dry run | "Someone changed a server by hand. Does Ansible see it **before** touching anything? Can it fix it?" |
| C | A node dies | "A worker loses power. What happens to the app, and when? Does it come back by itself?" |
| D | Rebuild from nothing | "Delete every VM. Does the code alone bring everything back, and how long does it take?" |

### Experiment A: idempotency: run everything again

```bash
time ansible-playbook site.yml
```
```text
PLAY RECAP *********************************************************************
k3s-agent-1                : ok=31   changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0
k3s-agent-2                : ok=30   changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0
k3s-server-1               : ok=34   changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0
localhost                  : ok=3    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
real	2m35.156s
```

**`changed=0` on all 4 hosts.** 98 tasks checked the real state (packages, files, users, keys, firewall rules,
the k3s binary's checksum, the Helm release…) and found nothing to do. This is what makes Ansible safe to run on a
schedule, or after every merge: it only acts where reality differs from the code.

> 📚 What makes a task idempotent: modules compare **before acting** (`apt state: present`, `template`,
> `ufw`, `get_url checksum`…). Plain `command`/`shell` tasks can't know, so they always say `changed`, unless you
> tell them: `changed_when: false` (read-only commands) or `creates:`/`when:` (run only if needed). ansible-lint's
> `no-changed-when` rule enforces that.

### Experiment B: drift, found by a dry run, repaired by a real run

A colleague "tests something" on `k3s-agent-1` and forgets to undo it: turns password logins back on and deletes
the HTTPS firewall rule.

```bash
$LAB_SSH ops@10.97.0.6 "sudo sed -i 's/^PasswordAuthentication no/PasswordAuthentication yes/' /etc/ssh/sshd_config.d/00-hardening.conf \
  && sudo ufw delete allow from 10.97.0.0/24 to any port 443 proto tcp"
```
```text
Rule deleted
```

**Dry run first** (`--check`: change nothing, `--diff`: show the lines, `--limit`: only this host):

```bash
ansible-playbook provision.yml --check --diff --limit k3s-agent-1
```

> 🧯 **Real error #8: the dry run itself failed.**
> ```text
> TASK [ssh_hardening : Refuse to continue if that user would be locked out by AllowGroups] ***
> [ERROR]: Task failed: Action failed: ops is not in group ssh-users: hardening now would lock Ansible out. Run role
> "base" first (it adds the admin users to that group).
> fatal: [k3s-agent-1]: FAILED! => {"assertion": "ssh_hardening_allow_group in ssh_hardening_my_groups.stdout.split()", …}
> k3s-agent-1                : ok=11   changed=0    unreachable=0    failed=1    skipped=3    rescued=0    ignored=0
> ```
> `ops` **is** in `ssh-users`. But in check mode Ansible **skips `command` tasks** (it can't know what an
> arbitrary command would do), so `id -nG ops` never ran, its output was empty, and our guard fired.
> **Fix:** a command that only **reads** may run even in a dry run: `check_mode: false` on `id -nG` and on
> `sshd -T`. And the final "prove the effective settings" assert is skipped in check mode
> (`when: not ansible_check_mode`): in a dry run nothing was changed, so the drift is (rightly) still there.
> Lesson: **test your playbooks in check mode too**, not just for real.

After the fix:

```text
TASK [ssh_hardening : Install the hardening drop-in (validated by sshd before it's put in place)] ***
--- before: /etc/ssh/sshd_config.d/00-hardening.conf
+++ after: /home/valin/.ansible/tmp/ansible-local-25639h5an42mi/tmplx9n74vq/00-hardening.conf.j2
@@ -6,7 +6,7 @@
-PasswordAuthentication yes
+PasswordAuthentication no
TASK [firewall : Allow the ports this server's role needs] *********************
changed: [k3s-agent-1] => (item=443/tcp from 10.97.0.0/24)
k3s-agent-1                : ok=21   changed=3    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0
```

The report is exact: one line in one file, one firewall rule. And **nothing was changed** yet:

```bash
$LAB_SSH ops@10.97.0.6 "sudo grep PasswordAuthentication /etc/ssh/sshd_config.d/00-hardening.conf"
```
```text
PasswordAuthentication yes
```

Now for real:

```bash
ansible-playbook provision.yml --limit k3s-agent-1
$LAB_SSH ops@10.97.0.6 "sudo sshd -T | grep ^passwordauthentication; sudo ufw status | grep 443"
```
```text
changed: [k3s-agent-1]
RUNNING HANDLER [ssh_hardening : Restart sshd] *********************************
changed: [k3s-agent-1]
changed: [k3s-agent-1] => (item=443/tcp from 10.97.0.0/24)
k3s-agent-1                : ok=22   changed=3    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0
passwordauthentication no
443/tcp                    ALLOW       10.97.0.0/24               # Traefik HTTPS
```

Repaired, and sshd restarted only because its file changed (handler).

> 💡 **In a team:** run `ansible-playbook site.yml --check --diff` on a schedule (e.g. nightly in CI against
> staging). Any `changed` in a dry run = someone changed a server by hand = a drift report, before it becomes an
> incident.

### Experiment C: a worker loses power

**Prediction first** (write yours down): the API runs 2 replicas, one per worker. If `k3s-agent-1` dies, the
replica on `k3s-agent-2` keeps serving, so users notice nothing. Right?

The test: a loop prints, every ~12 s, agent-1's `Ready` status, the HTTP code of `/health` (through the server's
IP) and which nodes run Traefik and the API. Then we cut agent-1's power (`multipass stop --force` = pull the plug,
no clean shutdown), wait, and plug it back in.

```text
### before
kube-system  traefik-8598c58f68-cnvqb                 k3s-agent-1
taskapi      taskapi-74c77664cf-h5bfp                 k3s-agent-2
taskapi      taskapi-74c77664cf-spnfr                 k3s-agent-1
taskapi      taskapi-postgres-0                       k3s-agent-2
03:03:28  agent-1=True       health=200  traefik@k3s-agent-1(Running)   api@k3s-agent-2(Running) k3s-agent-1(Running)
### 03:03:30 multipass stop --force k3s-agent-1   (power cut)
03:03:34  agent-1=True       health=000  traefik@k3s-agent-1(Running)   api@k3s-agent-2(Running) k3s-agent-1(Running)
03:04:19  agent-1=True       health=000  …
03:04:40  agent-1=Unknown    health=000  traefik@k3s-agent-1(Running)   api@k3s-agent-2(Running) k3s-agent-1(Running)
…           (6 more minutes of health=000)
03:09:34  agent-1=Unknown    health=000  traefik@k3s-agent-2(Pending) k3s-agent-1(Running)   api@k3s-agent-2(Running) k3s-agent-2(Running) k3s-agent-1(Running)
03:09:50  agent-1=Unknown    health=000  traefik@k3s-agent-2(Running) k3s-agent-1(Running)   …
03:10:06  agent-1=Unknown    health=200  traefik@k3s-agent-2(Running) k3s-agent-1(Running)   …
### 03:13:52 multipass start k3s-agent-1
03:14:55  agent-1=True       health=200  traefik@k3s-agent-2(Running)   api@k3s-agent-2(Running) k3s-agent-2(Running)
```

(`000` = curl got no answer at all within 3 s.)

**The prediction was wrong: 6½ minutes of total outage** (03:03:34 → 03:10:06), although an API pod was
running fine on agent-2 the whole time. Read the timeline:

| Time | What happened | Why |
|---|---|---|
| +0 s | every request fails | **Traefik**, the front door, had **1 replica**, and it was on agent-1. No door, no app |
| +70 s | agent-1 `Unknown` | the server stopped getting the node's heartbeats (~40 s grace) and marked it |
| +6 min | new Traefik + API pods created on agent-2 | pods on an unreachable node are only **evicted after 300 s** (the default `tolerationSeconds` for `node.kubernetes.io/unreachable`) |
| +6½ min | `200` again | the new Traefik is ready |
| power back | agent-1 `Ready` ~1 min later, **by itself** | `k3s-agent` is a systemd service `enabled` at boot (our role). No Ansible needed |

The pods on the dead node still say `(Running)` in the middle: that's their **last reported** status. A dead node
can't report anything else, which is why Kubernetes waits before believing it's gone.

> 💡 **The lesson: one replica of anything = a single point of failure (SPOF).** Our app was redundant, the
> component in front of it wasn't. Redundancy only counts for the **whole path** of a request: DNS → load
> balancer → ingress/gateway → app → database.

**Fix, in the role** ([`templates/traefik-config.yaml.j2`](../ansible/roles/k3s/templates/traefik-config.yaml.j2)):

```yaml
    deployment:
      replicas: {{ k3s_traefik_replicas }}        # 2 (role default)
    topologySpreadConstraints:                    # never 2 Traefik pods on the same node
      - maxSkew: 1
        topologyKey: kubernetes.io/hostname
        whenUnsatisfiable: DoNotSchedule
        labelSelector:
          matchLabels:
            app.kubernetes.io/name: traefik
    podDisruptionBudget:                          # a planned drain keeps 1 serving
      enabled: true
      minAvailable: 1
```

(The key names were checked against the real chart k3s ships: `kubectl get --raw
'/static/charts/traefik-41.6.101+up41.6.1.tgz'` → `helm show values`.)

```bash
ansible-playbook k3s.yml --diff
```
```text
TASK [k3s : Platform manifests (Traefik with Gateway API, Gateway "main")] *****
--- before: /var/lib/rancher/k3s/server/manifests/traefik-config.yaml
+++ after: /home/valin/.ansible/tmp/ansible-local-28898mbk4xsdn/tmpkjy9hkpj/traefik-config.yaml.j2
+    deployment:
+      replicas: 2
+    # Never 2 Traefik pods on the same node.
+    topologySpreadConstraints:
…
changed: [k3s-server-1] => (item=traefik-config.yaml)
k3s-agent-1                : ok=10   changed=0    …
k3s-agent-2                : ok=9    changed=0    …
k3s-server-1               : ok=13   changed=1    …
```

One file changed on one server; k3s noticed it (auto-deploying manifests) and rolled Traefik out with 2 replicas.

> 🧯 **Real surprise #9: both API pods on the same node.** After the power cut both API pods were on agent-2
> (Kubernetes **never moves pods back** by itself when a node returns). A `kubectl rollout restart
> deployment/taskapi -n taskapi` should have spread them again… and put **both on agent-1**:
> ```text
> taskapi       taskapi-66484df7c8-t77jx   1/1     Running       0          28s   10.42.1.9    k3s-agent-1
> taskapi       taskapi-66484df7c8-trcw4   1/1     Running       0          13s   10.42.1.11   k3s-agent-1
> taskapi       taskapi-74c77664cf-h5bfp   1/1     Terminating   0          31m   10.42.2.6    k3s-agent-2
> ```
> The chart's spreading rule counts **all** pods with the app's labels, including the **old** ones still running
> on agent-2 during the rolling update, so the scheduler "balanced" by avoiding agent-2. **Fix in the chart**
> ([`deployment.yaml`](../helm/taskapi/templates/deployment.yaml), chart version 0.1.0 → **0.1.1** because a
> template changed):
> ```yaml
>           matchLabelKeys:
>             - pod-template-hash     # count only pods of the SAME version (ReplicaSet)
> ```
> Redeployed with `ansible-playbook deploy-app.yml` (`changed=1`, Helm revision 2): one API pod per worker.

**Round 2**, same power cut, after both fixes, sampling every ~3 s:

```text
### before
kube-system  traefik-df66df78b-72c8l   k3s-agent-1
kube-system  traefik-df66df78b-m4dt7   k3s-server-1
taskapi      taskapi-548496cfd8-m9cfm  k3s-agent-2
taskapi      taskapi-548496cfd8-qnrhh  k3s-agent-1
### 03:22:02 multipass stop --force k3s-agent-1   (power cut)
03:22:05 health=000
03:22:08 health=000
…            (one line per failed request)
03:22:49 health=000
03:22:52 health=000
### 150 s of requests: ok=100 failed=16
k3s-agent-1   NotReady   <none>   38m   v1.37.2+k3s1
### 03:24:33 multipass start k3s-agent-1
node/k3s-agent-1 condition met
```

**From 6½ minutes to ~50 seconds**, and the service stayed up for the rest of the outage, while agent-1 was still
dead. The 50 s that remain: until the node is declared `NotReady` (~40 s without heartbeats), its pods are still
listed as endpoints, and requests sent to them hang. Making that shorter is possible (shorter node grace periods,
retries/health checks in the proxy), each with costs; for a 3-VM lab, 50 s is a fine result to understand.

After power came back, the pods on agent-1 restarted **in place** and the data was still there (pod lines tidied to name, status, restarts, node):

```text
NAME           STATUS   ROLES           AGE   VERSION
k3s-agent-1    Ready    <none>          39m   v1.37.2+k3s1
k3s-agent-2    Ready    <none>          39m   v1.37.2+k3s1
k3s-server-1   Ready    control-plane   41m   v1.37.2+k3s1
kube-system  traefik-df66df78b-72c8l   Running  1 (restarts)  k3s-agent-1
taskapi      taskapi-548496cfd8-qnrhh  Running  1 (restarts)  k3s-agent-1
[{"id":1,"title":"learn ansible","done":false,"created_at":"2026-11-30T01:51:21.428530Z"}]
```

> ⚠️ **What we did NOT make redundant:** PostgreSQL (1 pod, data on agent-2's disk via `local-path`) and the k3s
> server (1 control plane). If agent-2 died, the database would be down until it came back; if its disk died, the
> data would be gone. Real setups use a managed database (Azure Database for PostgreSQL, Phase 8) or a replicated
> one, and 3 servers for the control plane. Knowing **where** your single points of failure are is the point of this
> experiment.

### Experiment D: rebuild from nothing

The real test of "infrastructure as code": delete every VM and let the code bring everything back.

```bash
echo y | bash scripts/lab-vms.sh destroy      # (normally you type y yourself)
time bash scripts/lab-vms.sh up
bash scripts/lab-vms.sh ssh-test
source scripts/ansible-env.sh
time ansible-playbook site.yml
```
```text
### 03:31:36 destroy
real	0m9.448s
No instances found.
### 03:31:47 up
==> launching k3s-server-1
==> launching k3s-agent-1
==> launching k3s-agent-2
==> wrote ansible/inventory/lab-ips.yml
  hosts:
    k3s-server-1:
      ansible_host: 10.97.0.194
    k3s-agent-1:
      ansible_host: 10.97.0.235
    k3s-agent-2:
      ansible_host: 10.97.0.147
real	4m28.907s
Warning: Permanently added '10.97.0.194' (ED25519) to the list of known hosts.
k3s-server-1: ssh ok, sudo=yes
…
```

- **New IPs** (`.194`, `.235`, `.147` instead of `.210`, `.6`, `.253`): nothing in the committed code had to change.
  `lab-ips.yml` was regenerated, the firewall CIDR comes from facts, the kubeconfig is rewritten by the role.
- **No "host key changed" warning**: `destroy` removed the old keys from the lab `known_hosts` file; the new VMs
  were accepted once (TOFU).
- `up` took 4½ min instead of 7½: the Ubuntu image was already downloaded.

Then `site.yml`, from zero:

```text
### 03:36:25 site.yml (from zero)
[ERROR]: Task failed: Module failed: Failure when executing Helm command. Exited 1.
fatal: [localhost]: FAILED! => {… "stderr": "Error: unable to build kubernetes objects from release manifest:
resource mapping not found for name: \"taskapi\" namespace: \"\" from \"\": no matches for kind \"HTTPRoute\" in
version \"gateway.networking.k8s.io/v1\"\nensure CRDs are installed first\n" …}
PLAY RECAP *********************************************************************
k3s-agent-1                : ok=34   changed=20   unreachable=0    failed=0    skipped=2    rescued=0    ignored=0
k3s-agent-2                : ok=33   changed=20   unreachable=0    failed=0    skipped=2    rescued=0    ignored=0
k3s-server-1               : ok=37   changed=23   unreachable=0    failed=0    skipped=2    rescued=0    ignored=0
localhost                  : ok=0    changed=0    unreachable=0    failed=1    skipped=0    rescued=0    ignored=0
TASKS RECAP ********************************************************************
base : Apply pending package updates (safe upgrade, like "apt-get upgrade") - 408.22s
k3s : Restart k3s ------------------------------------------------------ 59.97s
base : Reboot (new kernel or core library) ----------------------------- 57.86s
…
taskapi : Install or upgrade the taskapi Helm release ------------------- 8.85s
real	11m6.858s
```

> 🧯 **Real bug #10: a race condition, invisible until we started from zero.** The servers were provisioned and
> k3s was installed fine (`failed=0` on the 3 VMs). The app deploy failed **8 seconds** after the last agent
> became `Ready`: the type `HTTPRoute` didn't exist yet. Why: k3s installs its add-ons (the `gateway-api-crd`
> chart, Traefik) **in the background**, with `helm-install-*` Jobs that start after the nodes are up. In all our
> earlier runs, minutes passed between `k3s.yml` and `deploy-app.yml` (we were reading output), so the CRDs were
> always there. In one continuous `site.yml` run, they weren't.
>
> A second `site.yml`, 1 minute later, worked (`localhost changed=1`, everything else `changed=0`, 3 min 56 s),
> which proves the timing diagnosis but is **not** a fix: "run it twice" is not a deployment procedure.
>
> **Fix:** "k3s is installed" must mean "the platform is **usable**". `k3s.yml` got a 3rd play that waits, on the
> server, until the CRD is `Established` and the Gateway `main` is `Programmed`
> ([`tasks/wait_platform.yml`](../ansible/roles/k3s/tasks/wait_platform.yml)):
> ```yaml
> - name: Wait until the Gateway API types exist (CRD HTTPRoute established)
>   ansible.builtin.command: >-
>     {{ k3s_bin }} kubectl wait --for=condition=Established
>     crd/httproutes.gateway.networking.k8s.io --timeout=10s
>   register: k3s_crd_wait
>   until: k3s_crd_wait.rc == 0      # "wait" fails at once while the CRD doesn't exist yet
>   retries: 30
>   delay: 10
>   changed_when: false
>   check_mode: false
> ```
> (and the same for `gateway/main --for=condition=Programmed`). It runs **after** the agents joined, because
> k3s's install Jobs run on worker nodes (our server is tainted).
>
> ⚠️ **What was verified:** the new play on the running cluster (`ok` on both waits) and `site.yml --check`
> (below). The full from-zero rebuild was **not** repeated after this fix. If you rebuild the lab, you are the
> first to run it from zero: compare your output with this section.

> 🧯 **Real bug #11: `--check` on the whole `site.yml` failed in 3 more places.** Same trap as Experiment B, in
> the other roles: `Wait until the API server answers "ok"` failed after 30 retries with *"Command would have run if
> not in check mode"*, and the app's `/health` smoke test was skipped, so the next task failed with
> `object of type 'dict' has no attribute 'json'`. All are **read-only** (a `kubectl get`, a `kubectl wait`, an
> HTTP GET), so they got `check_mode: false`. Now:
> ```text
> $ ansible-playbook site.yml --check
> k3s-agent-1                : ok=30   changed=0    unreachable=0    failed=0    skipped=4    rescued=0    ignored=0
> k3s-agent-2                : ok=29   changed=0    unreachable=0    failed=0    skipped=4    rescued=0    ignored=0
> k3s-server-1               : ok=36   changed=0    unreachable=0    failed=0    skipped=4    rescued=0    ignored=0
> localhost                  : ok=3    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
> ```
> A dry run of **everything** that reports `changed=0`: the whole lab matches the code.

The rebuilt cluster, after the second run:

```text
NAME           STATUS   ROLES           AGE     VERSION
k3s-agent-1    Ready    <none>          4m48s   v1.37.2+k3s1
k3s-agent-2    Ready    <none>          4m45s   v1.37.2+k3s1
k3s-server-1   Ready    control-plane   5m41s   v1.37.2+k3s1
NAMESPACE     NAME                       READY   STATUS    RESTARTS   AGE     IP          NODE
kube-system   traefik-df66df78b-dhhfg    1/1     Running   0          3m45s   10.42.3.3   k3s-agent-2
kube-system   traefik-df66df78b-zzlkh    1/1     Running   0          3m45s   10.42.1.6   k3s-agent-1
taskapi       taskapi-5c9cbc5c97-bvrj6   1/1     Running   0          2m4s    10.42.1.7   k3s-agent-1
taskapi       taskapi-5c9cbc5c97-f99n6   1/1     Running   0          2m4s    10.42.3.4   k3s-agent-2
```

2 Traefik + 2 API pods, one of each per worker, from the first second (the fixes of Experiment C are in the code).
Total from nothing: **~20 minutes**, of which ~7 are package updates.

> 📚 The data is gone: the task "learn ansible" lived in the old VMs' disks. Rebuilding the **platform** from code
> is easy; **data** needs backups (and a database outside the cluster), which is a separate job.

### What these experiments teach

| # | Lesson |
|---|---|
| A | Idempotent code can run any time: on a schedule, after every merge, by a new colleague |
| B | Hand changes are found by a dry run (`--check --diff`) and undone by a real run. Write your playbooks so `--check` works |
| C | Redundancy counts for the whole request path. Defaults (1 Traefik, 300 s eviction) are not high availability |
| D | Only a run from **nothing** proves the code is complete. Timing bugs hide in runs that "worked on my cluster" |

---

## Step 5.9: Ansible in CI

### 🎯 Objective
Every PR checks the Ansible code automatically, with the same tool versions as your laptop, and the check becomes
required before merging.

### ❓ Why only lint + syntax check, not a real run?
A real run needs VMs, SSH keys and minutes of time. CI checks what can be checked **without** them, and catches
most mistakes: YAML errors, unknown modules, missing variables in a playbook's structure, bad practices. The real
run happens in the lab (this guide), and in a company in a staging environment.

| Check | Catches | Tool |
|---|---|---|
| **hadolint** | Dockerfile mistakes in `ansible/Dockerfile` | `hadolint/hadolint:v2.15.1` |
| **ansible-lint** (`production` profile, `strict`) | short module names (`copy` instead of `ansible.builtin.copy`), tasks without `name`, `command` where a module exists, files without explicit `mode`, Jinja in the middle of a task name, risky `shell` use… | `ansible-lint 26.11.1` |
| **`ansible-playbook --syntax-check site.yml`** | playbook structure: unknown keywords, missing roles, broken imports | `ansible-core 2.22.0` |

### 📄 File: [`ansible/Dockerfile`](../ansible/Dockerfile): the checks image

```dockerfile
FROM python:3.13-slim@sha256:e48f59cd…            # same pinned base as app/Dockerfile
COPY requirements.txt /tmp/requirements.txt
RUN pip install -r /tmp/requirements.txt          # ansible-core, ansible-lint, kubernetes: exact versions
COPY requirements.yml /tmp/requirements.yml
RUN ansible-galaxy collection install -r /tmp/requirements.yml -p /usr/share/ansible/collections
RUN useradd --create-home --uid 1000 --shell /bin/bash ansible
USER 1000:1000                                    # non-root
ENV ANSIBLE_CONFIG=/work/ansible/ansible.cfg
WORKDIR /work/ansible
```

The **same two lock files** feed this image and your WSL virtualenv, so "passes locally" means "passes in CI".

> 🧯 **Real lint findings while building this phase**
> 1. `name[template]: Jinja templates should only be at the end of 'name'` on
>    `- name: Download k3s {{ k3s_version }} (refused if …)`. Variables are allowed only **at the end** of a task
>    name (so names stay searchable in logs). Renamed to `…doesn't match {{ k3s_version }}`.
> 2. hadolint `DL3066 info: Non-numeric user-id may not be resolvable by host system` on `USER ansible`.
>    → `USER 1000:1000`: anything that checks "is this container root?" can tell from the number alone.

### 📄 The job: [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) → `ansible`

```yaml
  ansible:
    name: Ansible (lint, syntax check)
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5…  # v7.0.1
      - uses: docker/setup-buildx-action@f87e5991…  # v4.4.1
      - name: hadolint (ansible/Dockerfile)
        run: docker run --rm -i "$HADOLINT_IMAGE" < ansible/Dockerfile
      - name: Build the Ansible checks image (ansible-core, ansible-lint, collections)
        uses: docker/build-push-action@c3c9e263…  # v7.4.0
        with:
          context: ansible
          tags: devops-ansible:ci
          load: true
          cache-from: type=gha,scope=ansible
          cache-to: type=gha,scope=ansible,mode=max
      - name: ansible-lint (production profile)
        run: >-
          docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/work"
          devops-ansible:ci ansible-lint
      - name: Syntax check (every playbook, through site.yml)
        run: >-
          docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/work"
          devops-ansible:ci ansible-playbook --syntax-check site.yml
```

- Independent job (no `needs:`): runs in parallel with the others, needs no secrets, only `contents: read`.
- `cache-from/to: type=gha`: the image layers are cached in GitHub's Actions cache, so after the first run the
  build takes seconds, not 2 minutes.
- `--user "$(id -u):$(id -g)"` + `HOME=/tmp`: the container runs as the **runner's** user, so the cache folder
  ansible-lint writes into the checked-out repo (`ansible/.ansible/`) belongs to the right user, and its caches go
  to a writable home.
- The syntax check runs **without** `lab-ips.yml` (it doesn't exist in CI): it only checks structure, it never
  connects to a host.

### ⌨️ Run the same checks locally

```bash
bash scripts/ci-local.sh ansible       # only step 10, ~30 s once the image is built
bash scripts/ci-local.sh               # everything (now 10 steps)
```

### 📤 Output

```text
==> 10/10 Ansible: hadolint, ansible-lint, syntax check
hadolint: no findings
[WARNING]: Deprecation warnings can be disabled by setting `deprecation_warnings=False` in ansible.cfg.
[DEPRECATION WARNING]: oneline has been deprecated. Use another callback plugin, or vendor and/or move the oneline
callback to a collection. This feature will be removed from ansible-core version 2.23.
[DEPRECATION WARNING]: tree has been deprecated. …
Passed: 0 failure(s), 0 warning(s) in 42 files processed of 46 encountered. Profile 'production' was required, and it
passed.

playbook: site.yml

Ansible checks passed locally.
```

The **full** `bash scripts/ci-local.sh` (30 Nov 2026): steps 1–3 and 5–10 passed (12 tests, Trivy 0 findings,
Terraform and Ansible checks green). Step 4 (gitleaks over **all** local branches) still reports the one finding
Phase 4 already explained (docs/04, Step 4.10): commit `b7991c1` on the old **local** branch `phase-3-kubernetes`,
which is not on GitHub. Scanning only this phase's commits, the way CI scans a PR, is clean:

```bash
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 git /repo --no-banner --redact --log-opts="origin/main..feat/phase5-ansible"
```
```text
INF 6 commits scanned.
INF scanned ~184683 bytes (184.68 KB) in 4.82s
INF no leaks found
```

The two `DEPRECATION WARNING`s are **not** about our code: ansible-lint loads every plugin of ansible-core to know
them, and ansible-core 2.22 announces it will drop two of its own output plugins (`oneline`, `tree`) in 2.23. We
use neither. We leave deprecation warnings **on**: one day one of them will be about our code (like `wait_timeout`
in Step 5.7).

### Dependabot: [`.github/dependabot.yml`](../.github/dependabot.yml)

```yaml
  - package-ecosystem: pip
    directory: /ansible            # requirements.txt: ansible-core, ansible-lint, kubernetes (+ sub-deps)
    groups:
      ansible-toolchain:
        patterns: ["*"]
  - package-ecosystem: docker
    directory: /ansible            # the base image digest in ansible/Dockerfile
```

| Pinned thing | Bumped by |
|---|---|
| `ansible/requirements.txt` | Dependabot (pip) |
| `python:3.13-slim@sha256:…` in `ansible/Dockerfile` | Dependabot (docker) |
| collections in `ansible/requirements.yml` | **you**: Dependabot has no "ansible-galaxy" ecosystem. Check <https://galaxy.ansible.com> now and then |
| `k3s_version` + `k3s_sha256` | **you**: <https://github.com/k3s-io/k3s/releases>, then re-run the lab |
| Multipass image `24.04` | not pinned to a build: `multipass launch 24.04` takes the newest 24.04 image; Ansible updates it anyway |

After a Dependabot PR on `requirements.txt` is merged: `git pull`, then `bash scripts/ansible-setup.sh` to update
your virtualenv.

### 👤 GitHub web UI: see the new check, then make it required

After you push the branch and open the PR, the PR page lists one more CI check:
**CI / Ansible (lint, syntax check)**. It is **not required yet**: the `protect-main` ruleset (Step 2.11) only
knows the old names. To make it a gate:

1. Open <https://github.com/valinfernanda/devops-project/settings/rules> (signed in).
2. Click the ruleset **`protect-main`**.
3. Scroll to **Require status checks to pass** → **Add checks**.
4. Type `Ansible` → click **Ansible (lint, syntax check)**.
   (It only appears **after it has run once**, e.g. on this PR.)
5. While you're there: if **Terraform (fmt, validate, tflint, Trivy)** from Phase 4 isn't in the list yet, add
   it the same way.
6. Click **Save changes** at the bottom.

✅ Verify (no sign-in needed):

```bash
curl -s https://api.github.com/repos/valinfernanda/devops-project/rules/branches/main | grep -o '"context": "[^"]*"'
```

Before this phase (30 Nov 2026) it printed **7** contexts:

```text
"context": "Lint (ruff + hadolint)"
"context": "Secret scan (gitleaks)"
"context": "Dependency scan (Trivy fs)"
"context": "Tests (unit + integration)"
"context": "Build, scan & publish image"
"context": "Analyze (python)"
"context": "Analyze (actions)"
```

After steps 4–5 it should print **9**, including `"context": "Terraform (fmt, validate, tflint, Trivy)"` and
`"context": "Ansible (lint, syntax check)"`.

> 🧯 **Real doc bug found here:** Phase 4's verify command used `grep -o '"context":"[^"]*"'` (no space after the
> colon). GitHub's API answers `"context": "…"` **with** a space, so that command printed nothing even when the
> checks were there. Fixed in [docs/04](04-terraform.md) too. Lesson: run every command you write down.

> 🧯 If you get stuck: the check name must match **exactly** the job's `name:`. Rename the job later and every PR
> stays blocked with "Expected — Waiting for status to be reported" until the ruleset is updated.

---

## 🧯 Troubleshooting: symptom → first command

| Symptom | First command | Likely cause / fix |
|---|---|---|
| `vagrant up`: `Timed out while waiting for the machine to boot`; VM log `fall back to NEM` | — | VirtualBox on top of Hyper-V (WSL2/Docker). Use Multipass in WSL (Step 5.2) |
| `Sudo is disabled on this machine…` | look at the prompt | You're in Git Bash/PowerShell (Windows). Open the **Ubuntu** terminal |
| `multipass: command not found` | open a new Ubuntu terminal | `/snap/bin` is added to `PATH` at login |
| `Could not load cloud-init configuration: bad file` | — | snap sandbox can't read `/tmp`, `/mnt/c`: pipe it (`--cloud-init -`) |
| `syntax error near unexpected token $'{\r'` | `file scripts/x.sh` | CRLF line endings: `sed -i 's/\r$//' scripts/x.sh` |
| `ansible: command not found` / wrong version (2.17) | `which ansible` | venv not active: `source scripts/ansible-env.sh` |
| Ansible ignores `ansible.cfg` (wrong inventory, `Could not match supplied host pattern`) | `ansible --version \| grep 'config file'` | On `/mnt/c` the folder is "world-writable": `ANSIBLE_CONFIG` must be set (ansible-env.sh does it) |
| `UNREACHABLE … Connection timed out` | `bash scripts/lab-vms.sh status` | VM stopped / IP changed (`up` rewrites `lab-ips.yml`); or running Ansible from a Docker container |
| `UNREACHABLE … Connection refused` after many SSH commands | wait 30 s | Old `ufw limit` rule (Step 5.5): re-run `provision.yml` |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | `ssh-keygen -f ~/.ssh/known_hosts.devops-lab -R <ip>` | VM recreated with the same IP (`destroy` does this for you) |
| `--check` fails on an `assert` after a `command` | add `check_mode: false` to the read-only command | Check mode skips commands (Step 5.8 B) |
| `No closing quotation` from `ufw` | — | Apostrophe in a rule comment |
| k3s agent not `Ready` | `multipass exec k3s-agent-1 -- sudo journalctl -u k3s-agent -n 50` | Firewall (6443, 8472/udp) or token |
| `kubectl` shows the **kind** cluster | `kubectl config current-context` | `export KUBECONFIG=~/.kube/devops-lab-k3s.yaml` |
| Helm: `no matches for kind "BackendTrafficPolicy"` | — | `disablePanicMode` must be `false` on k3s (values-k3s.yaml) |
| `/health` times out after a node died | `kubectl get pods -n kube-system -l app.kubernetes.io/name=traefik -o wide` | Front door had 1 replica on the dead node (Step 5.8 C) |
| CI `ansible-lint` fails, local passes | `bash scripts/ci-local.sh ansible` | Image not rebuilt locally / uncommitted file |
| PR blocked "Waiting for status to be reported" | Settings → Rules → `protect-main` | Required check name ≠ job `name:` |

---

## ✅ Phase 5 summary

**What you have now**
- **3 real Ubuntu 24.04 VMs** made by one script (`scripts/lab-vms.sh`) with Multipass + KVM **inside WSL**, each
  born with only an admin user and your key (cloud-init), like a cloud VM.
- An **Ansible project** with 5 roles and 3 playbooks (`site.yml` runs all): patched, auto-security-updating,
  key-only, group-restricted SSH, deny-by-default firewall → a **3-node k3s cluster** (pinned + checksummed binary,
  join token never stored, Traefik with Gateway API, 2 front-door replicas) → **the same taskapi chart** deployed
  with Helm and smoke-tested.
- **Idempotent:** a second `site.yml` run reports `changed=0` on every host, and so does a dry run
  (`site.yml --check`).
- **Rebuildable:** `destroy` → `up` → `site.yml` brings everything back in ~20 minutes (Experiment D; see its note
  about the last fix).
- A **control node** with exactly pinned versions (Python 3.13 venv), and the **same versions** in a checks image
  for CI and `ci-local.sh`; a new CI job; Dependabot for the pip lock file and the image digest.

**Concepts you met**
VM vs container · hypervisor, Hyper-V, KVM, QEMU, nested virtualization, VirtualBox's NEM mode · Multipass, snap
confinement · cloud images, cloud-init, user data · SSH keys (ed25519), `known_hosts`, TOFU (`accept-new`) ·
control vs managed node, agentless · inventory (static + generated), groups, `group_vars`, `hostvars`, variable
precedence · module, task, play, playbook, role (`defaults/`, `tasks/`, `templates/`, `handlers/`, `meta/`) ·
handlers, `notify`, `flush_handlers` · facts, `gathering`, fact cache · `become` · `register`, `until`/`retries`,
`when`, `loop`, `delegate_to`, `run_once`, `no_log` · `assert` as a safety net · `--check`, `--diff`,
`check_mode: false` · idempotency, drift · removing things (`state: absent`/`delete: true`) · sshd drop-ins and
"first value wins", `sshd -T` · UFW policies, allow-lists, `limit` (rate limiting) · unattended upgrades · swap
and Kubernetes · k3s server/agent, join token, taints/tolerations, auto-deploying manifests, HelmChartConfig,
ServiceLB, local-path storage · flannel VXLAN · Gateway API with a second implementation (Traefik) · pod eviction
timing, single point of failure, topology spread, PodDisruptionBudget · ansible-lint profiles, syntax check ·
execution environments · virtualenv, deadsnakes PPA

**Real problems we found and fixed**
1. **VirtualBox hung at boot** (`rcu_sched detected stalls`) because it ran on top of Hyper-V (NEM mode) → Multipass
   + KVM inside WSL (Step 5.2).
2. **`sudo` typed in Git Bash** → Windows' own `sudo` answered → use the Ubuntu terminal (Step 5.2).
3. **Multipass (a snap) couldn't read the cloud-init file in `/tmp`** → pass it on stdin (Step 5.2).
4. **CRLF line endings** in a script → `$'{\r'` syntax error (Step 5.2).
5. **The toolbox container couldn't reach the VMs** (Docker Desktop's network ≠ WSL's) → venv in WSL for runs, the
   image only for checks (Step 5.3).
6. **WSL's Python 3.10 too old** for ansible-core 2.22 → Python 3.13 from deadsnakes (Step 5.3).
7. **An apostrophe in a UFW comment** → `No closing quotation` (Step 5.5).
8. **Our own `ufw limit` rule locked every tool out** (all come from one IP) → SSH allowed only from the management
   network, old rule removed by a `delete: true` task (Step 5.5).
9. **k3s started, then restarted right away** by its handler → flush handlers first (Step 5.6).
10. **`--check` failed** because check mode skips `command` tasks → `check_mode: false` on read-only commands
    (Step 5.8 B), and 3 more places found when dry-running the whole `site.yml` (Step 5.8 D).
11. **One dead node took the whole front door down for ~6½ minutes** (1 Traefik replica) → 2 replicas spread over
    nodes + a PDB, proven by repeating the experiment (Step 5.8 C).
12. **A race condition on a fresh cluster**: the app deploy ran before k3s had installed the Gateway API types
    (`no matches for kind "HTTPRoute"`) → `k3s.yml` waits for the CRD + the Gateway (Step 5.8 D). Only a rebuild
    from nothing showed it.
13. **Both API pods on one node** after a rollout restart (old pods counted by the spread rule) → chart 0.1.1 with
    `matchLabelKeys: [pod-template-hash]` (Step 5.8 C).
14. **`wait_timeout` deprecated** in kubernetes.core → `timeout` (Step 5.7).
15. **Phase 4's ruleset verify command printed nothing** (`"context":"` vs the API's `"context": "`) → fixed in
    docs/04 (Step 5.9).
16. Behind the scenes, while building this phase: a Python helper on **Windows** wrote a file in the Windows
    code page (cp1252), crashed on a `→` character and left `roles/taskapi/defaults/main.yml` **empty**
    (opening a file for writing empties it first). Rewritten; lesson: always `encoding="utf-8"` when a script
    writes text files.

**Redo-it-yourself checklist** (without looking at the steps)
1. Explain in your own words: control node, inventory, module, task, play, role, handler, idempotent.
2. Create the 3 VMs with `lab-vms.sh up`; log into one with your lab key as `ops`, then via `multipass shell`.
3. Build the venv, `source` the env script, show the inventory graph, `ping` all hosts.
4. Run `provision.yml`; prove from outside that passwords and root are refused and UFW denies by default.
5. Explain why the hardening file is called `00-…` and what `sshd -T` proves.
6. Run `k3s.yml`; show the nodes, the taint, the Gateway `PROGRAMMED`, and where the join token came from.
7. Run `deploy-app.yml`; create a task through one node's IP and read it through another.
8. Run `site.yml` twice; explain every `changed` of the first run and why the second shows `changed=0`.
9. Make drift by hand (an sshd setting, a UFW rule); find it with `--check --diff`; repair it.
10. Power off a worker; predict what happens to the app and when; check your prediction.
11. Run `bash scripts/ci-local.sh ansible`; break a lint rule on purpose (e.g. `copy:` instead of
    `ansible.builtin.copy:`) and watch it fail.

**Clean up / start again**

```bash
bash scripts/lab-vms.sh stop        # pause: VMs off, nothing lost (resume with "up")
bash scripts/lab-vms.sh destroy     # delete the VMs (asks first) + forget their host keys
bash scripts/lab-vms.sh up && source scripts/ansible-env.sh && ansible-playbook site.yml   # rebuild everything
rm ~/.kube/devops-lab-k3s.yaml      # optional: the old cluster's admin kubeconfig
```

> ⚠️ The Phase 4 kind cluster (Docker Desktop) and this k3s lab are independent: they can run side by side
> (≈ 3 GB + 6 GB RAM). `kubectl` talks to whichever `KUBECONFIG`/context you selected.

**Next → Phase 6: CD / GitOps with ArgoCD.** Today we deployed with a command (`helm upgrade --install`, from
Ansible). In Phase 6 **Git becomes the deploy button**: ArgoCD watches the repo and keeps the cluster equal to it,
the same way Ansible keeps servers equal to the playbook, but continuously.
