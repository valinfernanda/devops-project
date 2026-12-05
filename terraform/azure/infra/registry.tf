# =============================================================================
# Azure Container Registry: the cluster pulls the app image from HERE (inside Azure,
# fast, no dependency on GHCR being up). CI copies each new image from GHCR into it
# with "az acr import" (no rebuild, no Docker push), see .github/workflows/ci.yml.
# =============================================================================

resource "azurerm_container_registry" "main" {
  name                = "acr${var.name}${var.suffix}" # letters and digits only, unique in all of Azure
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  sku                 = "Basic" # ~0.17 USD/day, 10 GB included
  admin_enabled       = false   # no shared admin user/password: only identities with roles
  tags                = local.tags
}

# The nodes' identity ("kubelet identity", made by AKS) may PULL images. That's what
# "attaching" a registry to AKS means; no imagePullSecrets in any namespace.
resource "azurerm_role_assignment" "aks_acr_pull" {
  scope                            = azurerm_container_registry.main.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}
