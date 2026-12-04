# Phase 2 commands: CI checks + Git/PR flow (cheat sheet)

Every command from [02-ci.md](02-ci.md), step by step. Each line has a comment that says what it does, and each
step ends with **✅ Expect**: what you should see if it worked.
Run everything **inside Ubuntu (WSL)**, in the **project root**. The tool versions are the ones pinned in
[`scripts/ci-local.sh`](../scripts/ci-local.sh) (same as CI); if they change there, use the new ones.

## ⚡ Daily quick flow

```bash
git switch main && git pull --ff-only        # start from the newest main
git switch -c feature/<name>                 # make a new branch (main is protected)
bash scripts/ci-local.sh                     # run all CI checks on your laptop first
git add -A && git commit -m "<message>"      # save your changes in a commit
git push -u origin feature/<name>            # upload the branch, then open the PR on GitHub
```

✅ Expect: `ci-local.sh` ends with `All CI checks passed locally.` and the push prints a link to open the PR.

---

## Step 2.2: ruff (Python lint + format)

```bash
docker build -q --target test -t taskapi:test app        # build the test image (ruff + pytest live in it)
docker run --rm taskapi:test ruff check .                 # lint: look for bugs and bad style
docker run --rm taskapi:test ruff format --check .        # only CHECK the formatting, change nothing
docker run --rm -v "$PWD/app:/app" taskapi:test ruff format .   # FIX the formatting in your real files
```

✅ Expect: `ruff check` says `All checks passed!` and `format --check` says `... files already formatted`.
If it says `Would reformat`, run the last command, then commit.

## Step 2.3: hadolint (Dockerfile lint)

```bash
docker run --rm -i hadolint/hadolint:v2.15.1 < app/Dockerfile          # check the real Dockerfile
docker run --rm -i hadolint/hadolint:v2.15.1 < app/Dockerfile.naive    # check the bad example, for comparison
```

✅ Expect: no output for `Dockerfile` (= no findings). The naive one prints warnings like `DL3042` and `DL3025`.

## Step 2.4: gitleaks (secrets)

```bash
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 git /repo --no-banner           # scan every commit in Git history
docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:v8.30.1 dir /repo --no-banner --redact  # scan the files on disk (hides found values)
```

✅ Expect: `no leaks found` for the Git history. The `dir` scan may find your `.env`: that's fine, it's never
committed (CI only scans the history).

## Step 2.5: Trivy (known vulnerabilities, CVEs)

```bash
# Save the long docker command in a variable, so the next lines stay short
TRIVY="docker run --rm -v trivy-cache:/root/.cache/ -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.76.2"
$TRIVY -v "$PWD:/src" fs --scanners vuln --severity HIGH,CRITICAL /src/app          # scan the dependency files
$TRIVY image --scanners vuln taskapi:local                                            # scan the image: show everything
$TRIVY image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 taskapi:local   # the CI gate
# Where do packages we never installed come from? Search the whole image for them
docker run --rm --entrypoint "" taskapi:local sh -c 'find / -name "msgpack*" -o -name "urllib3*" | grep -v __pycache__'
```

✅ Expect: `requirements.txt ... 0` in the `fs` scan. The gate line ends with exit code 0: check with `echo $?`
right after it (`0` = pass, `1` = a fixable HIGH/CRITICAL was found). Build `taskapi:local` first if it's missing:
`docker build -t taskapi:local app`.

## Step 2.7: actionlint (the workflow files)

```bash
docker run --rm -v "$PWD:/repo" -w /repo rhysd/actionlint:latest -color=false   # check .github/workflows/*.yml
```

✅ Expect: no output (`echo $?` → `0`).

## Step 2.9: All checks in one command

```bash
bash scripts/ci-local.sh              # everything, the same checks as GitHub Actions
bash scripts/ci-local.sh terraform    # only the Terraform checks (Phase 4)
bash scripts/ci-local.sh ansible      # only the Ansible checks (Phase 5)
```

✅ Expect: steps `1/10` to `10/10` run one by one, and the last line is `All CI checks passed locally.`
If it stops early, the last step shown is the one that failed.

## Step 2.10: First push and the published image

```bash
git add -A && git commit -m "Phase 2: CI pipeline with GitHub Actions"   # save all changes in one commit
git push                                                                  # upload: this starts CI on GitHub
docker pull ghcr.io/valinfernanda/taskapi:sha-21292e7                     # download the image CI published
```

✅ Expect: on GitHub → **Actions**, a new run appears and turns green. The `docker pull` works without logging in
(the package is Public). Your newest tag: `git log --oneline -1 origin/main` → `sha-` + the first 7 characters.

## Step 2.11: Protect `main` (ruleset)

```bash
curl -s https://api.github.com/repos/valinfernanda/devops-project/rules/branches/main   # show the rules active on main
```

✅ Expect: the JSON contains `deletion`, `non_fast_forward`, `pull_request` and `required_status_checks`
(7 checks). A direct `git push` to `main` is now refused.

## Step 2.12: A pull request that CodeQL blocks (SQL injection)

```bash
git switch -c feature/search-tasks          # new branch for the feature
git commit -am "Add task search endpoint"   # commit the (vulnerable) endpoint
git push -u origin feature/search-tasks     # upload; -u = remember this remote branch for later pushes

docker compose up -d --build api                                               # run the new code locally
curl -s -G localhost:8000/tasks/search --data-urlencode "q=docker"             # a normal search
curl -s -G localhost:8000/tasks/search --data-urlencode "q=nomatch' OR '1'='1' --"   # the attack

git commit -am "Fix SQL injection in task search"   # commit the fix on the SAME branch
git push                                            # same branch → the PR updates → CI runs again

# After the PR is merged on GitHub: sync the laptop
git switch main                       # go back to main
git pull --ff-only                    # download the merge (refuse anything that isn't a clean fast-forward)
git branch -D feature/search-tasks    # delete the local branch (-D: after a squash Git can't see it as merged)
```

✅ Expect: before the fix, the attack returns **every** task (that's the hole). After the fix it returns `[]`.
On GitHub, CodeQL turns red on the first push and green after the fix.

## Step 2.13: Is the PR mergeable yet?

```bash
# Ask GitHub's API for the PR state (replace 3 with your PR number)
curl -s https://api.github.com/repos/valinfernanda/devops-project/pulls/3 | grep -E '"(state|merged|mergeable_state)"'
git switch main; git pull --ff-only; git fetch --prune; git branch -D <branch>   # clean up after the merge
```

✅ Expect: `mergeable_state: unstable` = checks still running (wait). `clean` = ready to merge.
After merging: `"merged": true`.

## Step 2.14: CI is red: read why from the terminal

```bash
R=https://api.github.com/repos/valinfernanda/devops-project           # save the API address in a variable
curl -s "$R/commits/<sha>/check-runs" | grep -E '"name"|"conclusion"'   # every check of a commit + its result
curl -s "$R/check-runs/<check-run-id>/annotations"                    # the error messages of one check
curl -s "$R/pulls/<number>" | grep -E '"(state|merged|mergeable_state)"'   # is the PR mergeable yet?
```

✅ Expect: each check shows `"conclusion": "success"`. The one with `"failure"` is the one to open.

| Where to look in the browser | |
|---|---|
| Which check failed? | PR page → bottom: the ❌ check → **Details** |
| Which step, which line? | The job log: open the red step |
| Error on your code? | PR → **Files changed** (annotations) |
| Security findings | Repo → **Security** → Code scanning (CodeQL, Trivy) |
| Flaky (network) failure only | Run page → **Re-run failed jobs** |

---

## 🌿 After every merge: sync the laptop

```bash
git switch main && git pull --ff-only && git fetch --prune   # newest main + forget branches deleted on GitHub
git branch -D feature/<name>                                  # delete your local copy of the merged branch
```

✅ Expect: `git status` says `Your branch is up to date with 'origin/main'`.
Worked on `main` by accident? See [git-commit-on-main.md](git-commit-on-main.md).
