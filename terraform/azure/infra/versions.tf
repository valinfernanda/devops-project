# =============================================================================
# Layer 1 of the Azure setup: everything Azure itself provides.
#   network (VNet, 2 subnets, private DNS) · AKS · Container Registry · Key Vault ·
#   PostgreSQL Flexible Server · managed identities + their roles · a public IP for the
#   Gateway · a budget alert
# Layer 2 (../platform) then installs software INTO the AKS cluster, like
# terraform/local/platform does for kind. Explained in docs/08-azure.md, Step 8.4.
# =============================================================================
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.15.0" # see ../bootstrap/versions.tf for why not 5.16.0
    }
    # The database administrator password (generated once, kept in the state and in Key Vault).
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.1"
    }
  }

  # STATE in the Storage Account made by ../bootstrap. The account details are not
  # written here but passed at init time (they contain the suffix):
  #   terraform init -backend-config=../backend.hcl
  backend "azurerm" {
    key = "infra.tfstate"
  }
}
