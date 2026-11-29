# =============================================================================
# Which Terraform and which providers this layer needs, pinned.
#
#   required_version → refuse to run with a Terraform that is too old (or a future major)
#   required_providers → where each plugin comes from + which versions are allowed
#
# The EXACT versions actually used are recorded in .terraform.lock.hcl (committed),
# so every machine and CI download the same provider build, checked by hash.
# =============================================================================
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # Creates kind clusters (Kubernetes nodes as Docker containers). v0.13.0 embeds
    # kind v0.33.0: the same kind version we installed in Phase 0, so the pinned node
    # image below is one this kind version was built and tested with.
    kind = {
      source  = "tehcyx/kind"
      version = "= 0.13.0"
    }
  }

  # STATE: where Terraform remembers what it created. "local" = a file next to this
  # code (terraform.tfstate, never committed: see .gitignore). On Azure (Phase 8) this
  # becomes an "azurerm" backend: the state lives in a Storage Account, shared and locked.
  backend "local" {
    path = "terraform.tfstate"
  }
}
