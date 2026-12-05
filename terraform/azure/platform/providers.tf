# =============================================================================
# How this layer finds and logs in to AKS: it LOOKS UP the cluster by name (data source)
# and uses the admin credentials Azure hands out for it. Same idea as terraform/local/platform
# (which reads kind's certificates from the cluster layer's state); only the source differs.
#
# kube_config = a client certificate for "clusterAdmin". Possible because the infra layer keeps
# local accounts on (lab). Production: local_account_disabled = true + Entra ID login (kubelogin).
# =============================================================================

provider "azurerm" {
  features {}
}

data "azurerm_kubernetes_cluster" "main" {
  name                = "aks-${var.name}"
  resource_group_name = "rg-${var.name}"
}

locals {
  kube = data.azurerm_kubernetes_cluster.main.kube_config[0]
}

provider "kubernetes" {
  host                   = local.kube.host
  cluster_ca_certificate = base64decode(local.kube.cluster_ca_certificate)
  client_certificate     = base64decode(local.kube.client_certificate)
  client_key             = base64decode(local.kube.client_key)
}

provider "helm" {
  kubernetes = {
    host                   = local.kube.host
    cluster_ca_certificate = base64decode(local.kube.cluster_ca_certificate)
    client_certificate     = base64decode(local.kube.client_certificate)
    client_key             = base64decode(local.kube.client_key)
  }
}
