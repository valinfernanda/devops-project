# =============================================================================
# Key Vault: the ONE place for secrets. Terraform puts the database password in; inside
# the cluster, External Secrets Operator copies it into a Kubernetes Secret (taskapi-db),
# logging in with workload identity (identities.tf). The password is never in Git.
# =============================================================================

# Trivy AZU-0013 ("network ACL doesn't deny by default"): accepted for the lab, see
# public_network_access_enabled below. Login + "Key Vault Secrets User" role are still required.
#trivy:ignore:AZU-0013
resource "azurerm_key_vault" "main" {
  name                = "kv-${var.name}-${var.suffix}" # 3-24 chars, unique in all of Azure
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"

  # Access by Azure RBAC roles (same system as everything else), not by the older
  # per-vault "access policies".
  rbac_authorization_enabled = true

  soft_delete_retention_days = 7     # minimum; deleted secrets can be recovered for 7 days
  purge_protection_enabled   = false # lab: allow a full cleanup at the end of the trial. Production: true

  # Reachable over the internet, but only with a valid Entra ID login AND a role on this vault.
  # Production would add network rules or a private endpoint (like the database has).
  public_network_access_enabled = true

  tags = local.tags
}

# You (whoever runs Terraform) may write secrets: needed to create the one below.
resource "azurerm_role_assignment" "me_kv_secrets" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_key_vault_secret" "db_password" {
  name         = "taskapi-db-password"
  value        = random_password.db_admin.result
  key_vault_id = azurerm_key_vault.main.id
  content_type = "password for the PostgreSQL user ${local.db_admin_login}"

  depends_on = [azurerm_role_assignment.me_kv_secrets] # the role must exist before the write
}
