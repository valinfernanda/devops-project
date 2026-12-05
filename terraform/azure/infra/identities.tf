# =============================================================================
# Two managed identities that log in WITHOUT any stored secret (OIDC "federation"):
#
#   id-<name>-external-secrets   used by the External Secrets Operator pod in AKS.
#                                 Trusts tokens from AKS's OIDC issuer for exactly one
#                                 service account: external-secrets/external-secrets.
#                                 May READ secrets in our Key Vault.
#   id-<name>-github-ci          used by GitHub Actions. Trusts tokens from GitHub for exactly
#                                 one repo + branch (main). May push/import into our registry.
#
# "Federated credential" = "I accept tokens from issuer X with subject Y as proof of this
# identity". Nothing to rotate, nothing to leak. Explained in docs/08-azure.md, Step 8.4.
# =============================================================================

resource "azurerm_user_assigned_identity" "external_secrets" {
  name                = "id-${var.name}-external-secrets"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "external_secrets" {
  name                      = "aks-external-secrets"
  user_assigned_identity_id = azurerm_user_assigned_identity.external_secrets.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.main.oidc_issuer_url
  subject                   = "system:serviceaccount:external-secrets:external-secrets"
}

resource "azurerm_role_assignment" "external_secrets_kv" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User" # read secret values, nothing else
  principal_id         = azurerm_user_assigned_identity.external_secrets.principal_id
}

resource "azurerm_user_assigned_identity" "github_ci" {
  name                = "id-${var.name}-github-ci"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "github_ci_main" {
  name                      = "github-main"
  user_assigned_identity_id = azurerm_user_assigned_identity.github_ci.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = "repo:${var.github_repository}:ref:refs/heads/main" # only pushes to main, never PRs or forks
}

resource "azurerm_role_assignment" "github_ci_acr" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPush" # push + pull images; can't change or delete the registry
  principal_id         = azurerm_user_assigned_identity.github_ci.principal_id
}
