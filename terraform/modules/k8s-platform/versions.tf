# =============================================================================
# A MODULE says which providers it needs, but never configures them (no
# `provider "helm" { ... }` here). The caller (a root module like
# terraform/local/platform) decides WHICH cluster the providers talk to.
# That's what makes this module reusable: kind today, AKS in Phase 8.
# =============================================================================
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = ">= 3.3.0, < 4.0.0" # a module allows a RANGE; the root module pins exactly
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 3.5.0, < 4.0.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.7.0, < 4.0.0"
    }
  }
}
