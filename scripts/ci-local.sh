#!/usr/bin/env bash
# =============================================================================
# Run the SAME checks as the GitHub Actions CI pipeline, locally, before pushing.
#
# Usage (inside WSL Ubuntu, from the project root):
#   bash scripts/ci-local.sh              # everything (app + Terraform + Ansible + Helm)
#   bash scripts/ci-local.sh terraform    # only the Terraform checks (step 9), ~1 min
#   bash scripts/ci-local.sh ansible      # only the Ansible checks (step 10), ~30 s once built
#   bash scripts/ci-local.sh helm         # only the Helm chart + gitops/ checks (step 11), ~20 s
#
# Uses the same tool versions as .github/workflows/ci.yml. Stops at the first failure.
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."

HADOLINT_IMAGE=hadolint/hadolint:v2.15.1
GITLEAKS_IMAGE=zricethezav/gitleaks:v8.30.1
TRIVY_IMAGE=aquasec/trivy:0.76.2
TERRAFORM_IMAGE=hashicorp/terraform:1.17.2
TFLINT_IMAGE=ghcr.io/terraform-linters/tflint:v0.66.0
HELM_IMAGE=alpine/helm:4.3.2
KUBECONFORM_IMAGE=ghcr.io/yannh/kubeconform:v0.8.0
YQ_IMAGE=mikefarah/yq:4.54.3
PROMTOOL_IMAGE=prom/prometheus:v3.16.0
CRD_SCHEMAS='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
ANSIBLE_CHECKS_IMAGE=devops-ansible:local   # built here from ansible/Dockerfile, like in CI
TRIVY="docker run --rm -v trivy-cache:/root/.cache/ -v /var/run/docker.sock:/var/run/docker.sock"

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

terraform_checks() {
  step "9/11 Terraform: fmt, validate, tflint, Trivy config"
  docker run --rm -v "$PWD:/src" -w /src "$TERRAFORM_IMAGE" fmt -check -recursive -diff terraform && echo "fmt: ok"
  for dir in terraform/local/cluster terraform/local/platform \
             terraform/azure/bootstrap terraform/azure/infra terraform/azure/platform; do
    docker run --rm -v "$PWD:/src" -w "/src/$dir" -e TF_DATA_DIR=/tmp/tfdata -e TF_IN_AUTOMATION=1 \
      --entrypoint sh "$TERRAFORM_IMAGE" -c \
      "terraform init -backend=false -input=false -lockfile=readonly >/dev/null && terraform validate -no-color" \
      | sed "s|^|$dir: |"
  done
  docker run --rm -v "$PWD:/data" -w /data "$TFLINT_IMAGE" \
    --chdir=terraform --recursive --config=/data/terraform/.tflint.hcl && echo "tflint: no issues"
  # --skip-files: a saved plan (terraform plan -out=tfplan) left in your folder is not part of the code
  $TRIVY -v "$PWD:/src" "$TRIVY_IMAGE" config --quiet --severity HIGH,CRITICAL --exit-code 1 \
    --skip-files '**/tfplan' /src/terraform
}

ansible_checks() {
  step "10/11 Ansible: hadolint, ansible-lint, syntax check"
  docker run --rm -i "$HADOLINT_IMAGE" < ansible/Dockerfile && echo "hadolint: no findings"
  docker build -q -t "$ANSIBLE_CHECKS_IMAGE" ansible/ >/dev/null
  # Your own UID + HOME=/tmp: ansible-lint writes a cache (ansible/.ansible/) into the repo
  local run=(docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/work" "$ANSIBLE_CHECKS_IMAGE")
  "${run[@]}" ansible-lint
  "${run[@]}" ansible-playbook --syntax-check site.yml
}

helm_checks() {
  step "11/11 Helm chart + gitops/: lint, render, kubeconform, alert rules (promtool)"
  # A "set" = the values files Argo CD layers for one environment: "dev+aks-dev" = values-dev.yaml,
  # then values-aks-dev.yaml on top (Phase 8). Namespace = taskapi-<first name>.
  local set f files
  for set in dev prod k3s dev+aks-dev prod+aks-prod; do
    files=()
    for f in ${set//+/ }; do files+=(-f "helm/taskapi/values-$f.yaml"); done
    docker run --rm -v "$PWD:/src" -w /src "$HELM_IMAGE" lint --strict --quiet helm/taskapi "${files[@]}"
    docker run --rm -v "$PWD:/src" -w /src "$HELM_IMAGE"       template taskapi helm/taskapi -n "taskapi-${set%%+*}" "${files[@]}"       | docker run --rm -i "$KUBECONFORM_IMAGE" -strict -summary           -schema-location default -schema-location "$CRD_SCHEMAS" - | sed "s|^|values $set: |"
  done
  docker run --rm -v "$PWD:/src" "$KUBECONFORM_IMAGE" -strict -summary     -schema-location default -schema-location "$CRD_SCHEMAS" /src/gitops/apps /src/gitops/aks | sed "s|^|gitops: |"
  # Phase 7: alert rules rendered from the chart → promtool check + unit tests (tests/alerts/)
  docker run --rm -v "$PWD:/src" -w /src "$HELM_IMAGE"     template taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --show-only templates/prometheusrule.yaml     | docker run --rm -i "$YQ_IMAGE" '.spec' > tests/alerts/rendered-rules.yaml
  docker run --rm -v "$PWD/tests/alerts:/t" -w /t --entrypoint promtool "$PROMTOOL_IMAGE" check rules rendered-rules.yaml
  docker run --rm -v "$PWD/tests/alerts:/t" -w /t --entrypoint promtool "$PROMTOOL_IMAGE" test rules taskapi-alerts.test.yaml
}

if [ "${1:-}" = "helm" ]; then
  helm_checks
  printf '
[1;32mHelm checks passed locally.[0m
'
  exit 0
fi

if [ "${1:-}" = "ansible" ]; then
  ansible_checks
  printf '\n\033[1;32mAnsible checks passed locally.\033[0m\n'
  exit 0
fi

if [ "${1:-}" = "terraform" ]; then
  terraform_checks
  printf '\n\033[1;32mTerraform checks passed locally.\033[0m\n'
  exit 0
fi

step "1/11 Build test image"
docker build -q --target test -t taskapi:test app >/dev/null

step "2/11 ruff check + ruff format --check"
docker run --rm taskapi:test ruff check .
docker run --rm taskapi:test ruff format --check .

step "3/11 hadolint"
docker run --rm -i "$HADOLINT_IMAGE" < app/Dockerfile && echo "no findings"

step "4/11 gitleaks (git history)"
docker run --rm -v "$PWD:/repo" "$GITLEAKS_IMAGE" git /repo --no-banner --redact

step "5/11 Trivy dependency scan"
$TRIVY -v "$PWD:/src" "$TRIVY_IMAGE" fs --quiet --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 /src/app

step "6/11 Unit + integration tests (own throwaway database)"
docker compose run --build --rm tests   # --build: never test a stale image (real problem, docs/07 Step 7.2)
docker compose rm -sf test-db >/dev/null 2>&1

step "7/11 Build runtime image"
# --no-cache-filter runtime: re-run the runtime stage's `apt-get upgrade` every time (same as CI),
# so a cached layer can't hide new Debian security fixes from the Trivy scan below.
docker build -q --no-cache-filter runtime -t taskapi:ci app >/dev/null && echo "built taskapi:ci"

step "8/11 Trivy image scan (fixable HIGH/CRITICAL)"
$TRIVY "$TRIVY_IMAGE" image --quiet --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 taskapi:ci

terraform_checks
ansible_checks
helm_checks

printf '\n\033[1;32mAll CI checks passed locally.\033[0m\n'
