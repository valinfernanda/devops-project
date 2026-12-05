# =============================================================================
# AZURE LAYER 2 (platform): pinned Terraform + providers, state in the Storage Account
# from layer 0 (key "platform.tfstate", next to the infra layer's "infra.tfstate").
#
#   terraform -chdir=terraform/azure/platform init -backend-config=../backend.hcl
#
# Explained in docs/08-azure.md, Step 8.5.
# =============================================================================
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.15.0" # same pin as layers 0 and 1
    }
    # Same three as terraform/local/platform: the k8s-platform module needs them.
    helm = {
      source  = "hashicorp/helm"
      version = "= 3.3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "= 3.5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.1"
    }
  }

  backend "azurerm" {
    key = "platform.tfstate"
  }
}
