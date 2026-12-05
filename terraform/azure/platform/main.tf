# =============================================================================
# AZURE LAYER 2: the SAME k8s-platform module as on kind, with AKS settings.
# Compare with terraform/local/platform/main.tf: only these lines differ.
#
#   setting                  kind                     AKS (here)
#   gateway Service          NodePort 30080           LoadBalancer on OUR static public IP
#   metrics-server           installed by us          already part of AKS
#   Argo CD UI               argocd.localhost:8090    kubectl port-forward (not public)
#   GitOps folder            gitops/apps              gitops/aks/apps
#
# Plus one thing kind didn't need: the service account External Secrets Operator logs in
# to Azure with (workload identity). Explained in docs/08-azure.md, Step 8.5.
# =============================================================================

data "azurerm_public_ip" "gateway" {
  name                = "pip-${var.name}-gateway"
  resource_group_name = "rg-${var.name}"
}

data "azurerm_user_assigned_identity" "external_secrets" {
  name                = "id-${var.name}-external-secrets"
  resource_group_name = "rg-${var.name}"
}

module "platform" {
  source = "../../modules/k8s-platform"

  envoy_gateway_version = "v1.10.0"

  gateway_service_type = "LoadBalancer"
  gateway_service_annotations = {
    # Use the static IP made by the infra layer (it keeps its address and DNS name when the
    # Service is re-created) instead of a new random IP in AKS's node resource group.
    "service.beta.kubernetes.io/azure-pip-name"                     = data.azurerm_public_ip.gateway.name
    "service.beta.kubernetes.io/azure-load-balancer-resource-group" = data.azurerm_public_ip.gateway.resource_group_name
    # Azure's load balancer checks each node before sending traffic. Envoy answers "/" with
    # 404 (no route for it), so an HTTP check would mark every node unhealthy: check TCP.
    "service.beta.kubernetes.io/port_80_health-probe_protocol" = "Tcp"
  }

  install_metrics_server = false # AKS runs its own metrics-server (kubectl top works out of the box)

  app_namespaces = var.app_namespaces

  install_argocd            = true
  argocd_chart_version      = "10.20.4"
  argocd_apps_chart_version = "2.0.10"
  argocd_hostname           = null # NOT on the public Gateway: kubectl port-forward (Step 8.6)
  gitops_repo_url           = var.gitops_repo_url
  gitops_revision           = var.gitops_revision
  gitops_apps_path          = "gitops/aks/apps"

  monitoring_namespace = "monitoring"
}

# -----------------------------------------------------------------------------
# External Secrets Operator (installed by Argo CD from gitops/aks/apps) runs as THIS service
# account. The two annotations say which Azure identity it is; the federated credential in
# terraform/azure/infra/identities.tf trusts exactly "system:serviceaccount:external-secrets:external-secrets".
# Terraform makes it (not the ESO chart) because the client id is only known after `apply`.
# -----------------------------------------------------------------------------
resource "kubernetes_namespace_v1" "external_secrets" {
  metadata {
    name = "external-secrets"
    labels = {
      "pod-security.kubernetes.io/enforce" = "restricted" # the ESO chart's pods meet it
      "pod-security.kubernetes.io/warn"    = "restricted"
      "app.kubernetes.io/managed-by"       = "terraform"
    }
  }
}

resource "kubernetes_service_account_v1" "external_secrets" {
  metadata {
    name      = "external-secrets"
    namespace = kubernetes_namespace_v1.external_secrets.metadata[0].name
    annotations = {
      "azure.workload.identity/client-id" = data.azurerm_user_assigned_identity.external_secrets.client_id
      "azure.workload.identity/tenant-id" = data.azurerm_user_assigned_identity.external_secrets.tenant_id
    }
  }
}
