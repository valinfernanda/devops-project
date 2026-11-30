#!/usr/bin/env bash
# =============================================================================
# Create (or update) the Ansible CONTROL NODE in WSL: a Python 3.13 virtualenv
# with the exact versions of ansible/requirements.txt + the collections of
# ansible/requirements.yml. Same lock files as the CI checks image (ansible/Dockerfile).
#
#   bash scripts/ansible-setup.sh          # once, and again after a version bump
#   source scripts/ansible-env.sh          # every new terminal: activate it
#
# Needs python3.13 + python3.13-venv (deadsnakes PPA, docs/05-ansible.md Step 5.3).
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."

VENV="${ANSIBLE_VENV:-$HOME/.venvs/devops-ansible}"

command -v python3.13 >/dev/null || {
  echo "python3.13 not found. Install it (docs/05-ansible.md, Step 5.3):"
  echo "  sudo add-apt-repository -y ppa:deadsnakes/ppa && sudo apt-get update"
  echo "  sudo apt-get install -y python3.13 python3.13-venv"
  exit 1
}

if [ ! -x "$VENV/bin/python" ]; then
  echo "==> creating virtualenv $VENV"
  python3.13 -m venv "$VENV"
fi

echo "==> installing Python packages (ansible/requirements.txt)"
"$VENV/bin/pip" install --quiet --disable-pip-version-check -r ansible/requirements.txt

echo "==> installing collections (ansible/requirements.yml) into $VENV/collections"
# Same variable scripts/ansible-env.sh sets: tells Ansible to look for collections there.
export ANSIBLE_COLLECTIONS_PATH="$VENV/collections"
"$VENV/bin/ansible-galaxy" collection install -r ansible/requirements.yml -p "$VENV/collections" --upgrade >/dev/null

"$VENV/bin/ansible" --version | head -1
"$VENV/bin/ansible-galaxy" collection list -p "$VENV/collections" 2>/dev/null | grep -E '^(ansible|community|kubernetes)\.'
echo "==> done. Now: source scripts/ansible-env.sh"
