# Phase 2 commands: CI checks + Git/PR flow (cheat sheet)

Short version of [02-ci.md](02-ci.md): only the commands, grouped by what you want to do.
Run everything **inside Ubuntu (WSL)**, in the **project root**. The tool versions below are the ones pinned in
[`scripts/ci-local.sh`](../scripts/ci-local.sh) (same as CI); if they change there, use the new ones.

## ✅ Run all CI checks locally (before you push)

```bash
bash scripts/ci-local.sh              # everything, same checks as GitHub Actions
bash scripts/ci-local.sh terraform    # only the Terraform checks
bash scripts/ci-local.sh ansible      # only the Ansible checks
```

## 🔍 One tool at a time

```bash
docker build -q --target test -t taskapi:test app              # ruff + pytest live in this image

# ruff: Python lint + format
docker run --rm taskapi:test ruff check .                       # lint
docker run --rm taskapi:test ruff format --check .              # would anything be reformatted?
docker run --rm -v "$PWD/app:/app" taskapi:test ruff format .   # FIX the formatting in your files

# hadolint: Dockerfile lint
docker run --rm -i hadolint/hadolint:v2.15.1 < app/Dockerfile

# gitleaks: secrets in Git history / files
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 git /repo --no-banner
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 dir /repo --no-banner --redact

# Trivy: known vulnerabilities (CVEs)
TRIVY="docker run --rm -v trivy-cache:/root/.cache/ -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.76.2"
$TRIVY -v "$PWD:/src" fs --scanners vuln --severity HIGH,CRITICAL /src/app          # dependency files
docker build -t taskapi:local app
$TRIVY image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 taskapi:local   # the image (CI gate)
```

## 🌿 Daily Git/PR flow (`main` is protected)

```bash
git switch main && git pull --ff-only          # start from the latest main
git switch -c feature/<name>                   # new branch
# ... change code ...
bash scripts/ci-local.sh                       # catch problems before CI does
git add -A && git commit -m "<message>"
git push -u origin feature/<name>              # then open the PR on GitHub
```

On GitHub: open the PR (it must have a `#number`) → wait for all checks ✅ → **Squash and merge** → **Delete branch**.

```bash
# After the merge: sync the laptop
git switch main && git pull --ff-only
git fetch --prune                              # forget branches deleted on GitHub
git branch -D feature/<name>                   # -D: squash hides the "merged" status
```

Worked on `main` by accident? See [git-commit-on-main.md](git-commit-on-main.md).

## 📦 The published image (GHCR)

```bash
git log --oneline -1 origin/main                           # e.g. 14b696a → newest image is sha-14b696a
docker pull ghcr.io/valinfernanda/taskapi:sha-<7 chars>    # Public package: no login needed
```

All tags + dates: GitHub → repo page → **Packages** → **taskapi**.

## 🔴 CI is red: where to look

| Step | Where |
|---|---|
| 1. Which check failed? | PR page → bottom: the ❌ check → **Details** |
| 2. Which step, which line? | The job log: open the red step |
| 3. Error on your code? | PR → **Files changed** (annotations) |
| 4. Security findings | Repo → **Security** → Code scanning (CodeQL, Trivy) |
| 5. Reproduce locally | `bash scripts/ci-local.sh` |
| Flaky (network) failure only | Run page → **Re-run failed jobs** |

From the terminal (public repo, no login):

```bash
R=https://api.github.com/repos/valinfernanda/devops-project
curl -s "$R/commits/<sha>/check-runs" | grep -E '"name"|"conclusion"'
curl -s "$R/pulls/<number>" | grep -E '"(state|merged|mergeable_state)"'
```
