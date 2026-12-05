# =============================================================================
# 1. resource group  rg-<name>-tfstate     (separate from the app's: `terraform destroy`
#                                            of the infra layer can never delete its own state)
# 2. storage account st<name>tf<suffix>    (no shared keys, TLS 1.2, versioning = undo for state)
# 3. container       tfstate               (one blob per layer: infra.tfstate, platform.tfstate)
# 4. role            "Storage Blob Data Contributor" for YOU on that account
# =============================================================================

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-${var.name}-tfstate"
  location = var.location
  tags     = local.tags
}

# Trivy AZU-0012 ("no network rules, default action allows"): accepted for the lab. Every
# request still needs an Entra ID login + a role (shared keys are OFF, below), and an IP
# allowlist would lock you out whenever your home IP changes. Production: network rules or a
# private endpoint. docs/08-azure.md, Step 8.3.
#trivy:ignore:AZU-0012
resource "azurerm_storage_account" "tfstate" {
  name                     = "st${var.name}tf${var.suffix}" # 3-24 lowercase letters/digits, unique in ALL of Azure
  resource_group_name      = azurerm_resource_group.tfstate.name
  location                 = azurerm_resource_group.tfstate.location
  account_tier             = "Standard"
  account_replication_type = "LRS" # 3 copies in one data center: enough for a lab

  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  shared_access_key_enabled       = false # no account keys at all: only Entra ID logins (your az login, CI's identity)
  allow_nested_items_to_be_public = false # no anonymous access to any blob, ever

  blob_properties {
    versioning_enabled = true # every write of a state file keeps the previous version: an undo button
    delete_retention_policy {
      days = 7 # a deleted state blob can be restored for 7 days
    }
    container_delete_retention_policy {
      days = 7
    }
  }

  tags = local.tags
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

# Without keys, even the subscription Owner needs a DATA role to read/write blobs.
resource "azurerm_role_assignment" "me_state" {
  scope                = azurerm_storage_account.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

locals {
  tags = {
    project    = var.name
    managed-by = "terraform"
    layer      = "bootstrap"
  }
}
