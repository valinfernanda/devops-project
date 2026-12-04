#!/usr/bin/env bash
# =============================================================================
# Promote to PROD the image that is running in DEV (GitOps style: through a PR).
#
#   bash scripts/promote.sh              # tag = what main's values-dev.yaml says now
#   bash scripts/promote.sh sha-98895cb  # or a specific tag (must exist in GHCR)
#
# What it does (nothing touches the cluster):
#   1. reads the dev tag from origin/main (the version CI deployed and you tested in dev)
#   2. checks the image exists in GHCR (a typo would otherwise only fail in the cluster)
#   3. makes a branch promote/prod-<tag> from origin/main, sets image.tag in values-prod.yaml
#   4. commits; then YOU push and open the PR. Merge = deploy to prod (Argo CD syncs it).
# Explained in docs/06-argocd.md, Step 6.8.
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."

YQ_IMAGE=mikefarah/yq:4.54.3 # same version as CI's deploy-dev job
IMAGE_REPO=valinfernanda/taskapi
VALUES=helm/taskapi/values-prod.yaml

if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "You have uncommitted changes. Commit or stash them first." >&2
  exit 1
fi

git fetch --quiet origin main
TAG="${1:-$(git show origin/main:helm/taskapi/values-dev.yaml | sed -n 's/^  tag: *//p' | head -1)}"
CURRENT="$(git show "origin/main:$VALUES" | sed -n 's/^  tag: *//p' | head -1)"
echo "dev runs:  $TAG"
echo "prod runs: $CURRENT"
if [ "$TAG" = "$CURRENT" ]; then echo "Nothing to promote."; exit 0; fi

# Anonymous pull token → ask the registry for the tag's manifest (HTTP 200 = it exists).
token=$(curl -fsS "https://ghcr.io/token?scope=repository:$IMAGE_REPO:pull" | sed -E 's/.*"token":"([^"]+)".*/\1/')
code=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $token" \
  -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json' \
  "https://ghcr.io/v2/$IMAGE_REPO/manifests/$TAG")
if [ "$code" != 200 ]; then echo "Image ghcr.io/$IMAGE_REPO:$TAG not found (HTTP $code)." >&2; exit 1; fi
echo "image ghcr.io/$IMAGE_REPO:$TAG exists ✓"

BRANCH="promote/prod-$TAG"
git switch --quiet -c "$BRANCH" origin/main
docker run --rm --user "$(id -u):$(id -g)" -e TAG="$TAG" -v "$PWD:/workdir" "$YQ_IMAGE" \
  -i '.image.tag = strenv(TAG)' "$VALUES"
git diff
git commit --quiet -am "deploy(prod): taskapi $TAG (promoted from dev, was $CURRENT)"

cat <<EOF

Branch $BRANCH is ready. Next:
  git push -u origin $BRANCH
  then open a PR on GitHub. Merging it deploys $TAG to prod.
  Rollback after merging = revert that PR (GitHub's "Revert" button) and merge the revert.
EOF
