# shellcheck shell=bash
# =============================================================================
# SOURCE this file (don't run it) to work with Ansible in the current terminal:
#
#   source scripts/ansible-env.sh
#   ansible all -m ansible.builtin.ping
#   ansible-playbook site.yml
#   deactivate                         # leave the virtualenv when you're done
#
# It activates the virtualenv made by scripts/ansible-setup.sh, points Ansible at
# our config + collections, and moves you into ansible/.
# =============================================================================
_repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
_venv="${ANSIBLE_VENV:-$HOME/.venvs/devops-ansible}"

if [ ! -f "$_venv/bin/activate" ]; then
  echo "No virtualenv at $_venv. Run first: bash scripts/ansible-setup.sh"
else
  # shellcheck disable=SC1091
  source "$_venv/bin/activate"
  # On /mnt/c every folder looks "world-writable" to Linux, and Ansible then IGNORES
  # an ansible.cfg it finds in the current folder (a security rule). Naming the file
  # explicitly in ANSIBLE_CONFIG is allowed.
  export ANSIBLE_CONFIG="$_repo/ansible/ansible.cfg"
  # Use OUR pinned collections first (not the old ones of the apt "ansible" package).
  export ANSIBLE_COLLECTIONS_PATH="$_venv/collections"
  cd "$_repo/ansible" || return
  echo "Ansible ready: $(ansible --version | head -1) | config: $ANSIBLE_CONFIG"
fi
unset _repo _venv
