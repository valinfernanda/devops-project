# =============================================================================
# Layer 0 of the Azure setup: a place in Azure for Terraform's STATE.
#
# The other two layers (infra, platform) keep their state in a Storage Account
# ("azurerm" backend): shared, locked while someone runs Terraform, versioned. But that
# Storage Account must exist BEFORE them: chicken and egg. So this tiny layer creates it
# and itself keeps a LOCAL state file (it holds no secrets; losing it only means
# importing 3 resources again). Explained in docs/08-azure.md, Step 8.3.
# =============================================================================
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # 5.15.0, not 5.16.0: 5.16.0 was published the day before we wrote this (same
    # "let a release age a bit" rule as for every other pin in this repo).
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.15.0"
    }
  }

  backend "local" {
    path = "terraform.tfstate"
  }
}
