# syntax=docker/dockerfile:1
# =============================================================================
# Ansible CHECKS image: ansible-lint + syntax check, in CI and scripts/ci-local.sh.
#
# Same idea as Ansible's official "execution environments": ansible-core, the
# collections and the Python libraries, pinned, in ONE image, so your laptop and the
# CI runner check the code with the exact same versions.
#
# Why not ALSO run the playbooks from this container? We tried (docs/05, Step 5.3):
# a Docker Desktop container can't reach the Multipass VMs (their network exists only
# inside WSL Ubuntu). Real runs use a virtualenv in WSL built from the SAME lock files
# (scripts/ansible-setup.sh).
#
#   docker build -t devops-ansible:local ansible/
#   docker run --rm -v "$PWD:/work" -w /work/ansible devops-ansible:local ansible-lint
# =============================================================================

# Same pinned base as app/Dockerfile (Dependabot keeps both digests fresh).
FROM python:3.13-slim@sha256:168d3a5d10f2152f8e8d77b6843ac82c22a846cfefeef7afdf9aa630404e82a7

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_ROOT_USER_ACTION=ignore \
    PYTHONDONTWRITEBYTECODE=1

# Python packages, exact versions from the lock file (ansible-core, ansible-lint, kubernetes).
COPY requirements.txt /tmp/requirements.txt
RUN pip install -r /tmp/requirements.txt && rm /tmp/requirements.txt

# Collections, exact versions, into the system-wide path every user can read.
COPY requirements.yml /tmp/requirements.yml
RUN ansible-galaxy collection install -r /tmp/requirements.yml \
      -p /usr/share/ansible/collections \
 && rm /tmp/requirements.yml

# Non-root. Run it with --user "$(id -u):$(id -g)" so files it writes into the mounted
# repo (ansible-lint's .ansible/ cache) belong to you, and HOME=/tmp for its caches.
RUN useradd --create-home --uid 1000 --shell /bin/bash ansible
# Numeric UID (hadolint DL3066): Kubernetes/hosts can verify "not root" without /etc/passwd.
USER 1000:1000
ENV ANSIBLE_CONFIG=/work/ansible/ansible.cfg
WORKDIR /work/ansible

CMD ["ansible-lint", "--version"]
