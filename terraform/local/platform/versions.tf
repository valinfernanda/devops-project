# =============================================================================
# LAYER 2 (platform): pinned Terraform + providers. A ROOT module pins exact
# versions; the module it calls (../../modules/k8s-platform) only sets ranges.
# =============================================================================
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # Installs Helm charts (Envoy Gateway, metrics-server, our gateway chart).
    helm = {
      source  = "hashicorp/helm"
      version = "= 3.3.0"
    }
    # Creates plain Kubernetes objects (the app namespaces).
    # 3.5.0, not 3.6.0: 3.6.0 was published the day before we wrote this. Like with
    # GitHub Actions, we let a brand-new release settle; Dependabot proposes the bump.
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "= 3.5.0"
    }
    # Makes the Grafana admin password (Phase 7). Generated once, kept in the state.
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.1"
    }
  }

  # This layer has its OWN state file, separate from the cluster layer's.
  backend "local" {
    path = "terraform.tfstate"
  }
}
