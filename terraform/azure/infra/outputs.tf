# Read by you (terraform output) and by scripts/azure-*.sh; none of them is a secret.

output "resource_group" {
  description = "Resource group with everything except the state."
  value       = azurerm_resource_group.main.name
}

output "aks_name" {
  description = "AKS cluster name (az aks get-credentials -g <resource_group> -n <aks_name>)."
  value       = azurerm_kubernetes_cluster.main.name
}

output "acr_login_server" {
  description = "Registry address; images are <this>/taskapi:<tag>."
  value       = azurerm_container_registry.main.login_server
}

output "key_vault_uri" {
  description = "Key Vault URL (used by the ClusterSecretStore in gitops/aks/)."
  value       = azurerm_key_vault.main.vault_uri
}

output "db_host" {
  description = "PostgreSQL host name (database.externalHost in helm/taskapi/values-aks-*.yaml)."
  value       = azurerm_postgresql_flexible_server.main.fqdn
}

output "app_url" {
  description = "Public address of the app (prod) once the platform layer and Argo CD are done."
  value       = "http://${azurerm_public_ip.gateway.fqdn}"
}

output "gateway_public_ip" {
  description = "The Gateway's public IP and the resource group it lives in (used by the platform layer)."
  value = {
    name           = azurerm_public_ip.gateway.name
    address        = azurerm_public_ip.gateway.ip_address
    resource_group = azurerm_resource_group.main.name
  }
}

output "external_secrets_identity" {
  description = "Client and tenant id of the External Secrets identity (put on its Kubernetes service account by the platform layer)."
  value = {
    client_id = azurerm_user_assigned_identity.external_secrets.client_id
    tenant_id = azurerm_user_assigned_identity.external_secrets.tenant_id
  }
}

output "github_ci" {
  description = "Values for the GitHub repository variables AZURE_CLIENT_ID / AZURE_TENANT_ID / AZURE_SUBSCRIPTION_ID / ACR_NAME (docs/08, Step 8.7)."
  value = {
    AZURE_CLIENT_ID       = azurerm_user_assigned_identity.github_ci.client_id
    AZURE_TENANT_ID       = azurerm_user_assigned_identity.github_ci.tenant_id
    AZURE_SUBSCRIPTION_ID = data.azurerm_subscription.current.subscription_id
    ACR_NAME              = azurerm_container_registry.main.name
  }
}
