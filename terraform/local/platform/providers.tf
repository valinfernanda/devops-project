# =============================================================================
# How this layer finds and logs in to the cluster.
#
# It READS the cluster layer's state file (terraform_remote_state) and uses its
# outputs: API endpoint + admin certificates. No kubeconfig file, no "current
# context" that could silently point at the wrong cluster.
#
# Why two layers instead of one big apply? A provider must be configured BEFORE
# Terraform can plan resources with it. If the cluster and the things inside it were
# in ONE state, the helm/kubernetes providers would depend on a cluster that doesn't
# exist yet during the first plan (HashiCorp's provider docs warn against exactly
# that). Two layers = the cluster exists, with known credentials, before layer 2 plans.
# On Azure (Phase 8) only this file changes: the same outputs come from AKS.
# =============================================================================

data "terraform_remote_state" "cluster" {
  backend = "local"
  config = {
    path = var.cluster_state_path
  }
}

locals {
  cluster = data.terraform_remote_state.cluster.outputs
}

provider "kubernetes" {
  host                   = local.cluster.endpoint
  cluster_ca_certificate = local.cluster.cluster_ca_certificate
  client_certificate     = local.cluster.client_certificate
  client_key             = local.cluster.client_key
}

provider "helm" {
  # helm provider v3 syntax: "kubernetes = { … }" is an attribute (with "="), not a block.
  kubernetes = {
    host                   = local.cluster.endpoint
    cluster_ca_certificate = local.cluster.cluster_ca_certificate
    client_certificate     = local.cluster.client_certificate
    client_key             = local.cluster.client_key
  }
}
