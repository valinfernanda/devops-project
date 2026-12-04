# =============================================================================
# LAYER 2: everything the platform installs on top of the empty kind cluster.
# The work is in the reusable module; this file only says "with kind settings".
#
#   terraform -chdir=terraform/local/platform init
#   terraform -chdir=terraform/local/platform plan -out=tfplan
#   terraform -chdir=terraform/local/platform apply tfplan
#
# Apps (the taskapi Helm releases) are NOT here on purpose: the platform team owns
# the cluster's shared parts; app releases change many times a day and are deployed
# by the app pipeline (Phase 3: helm by hand, Phase 6: ArgoCD). See Step 4.2.
#
# Phase 6 adds Argo CD itself (platform software) + ONE root Application. From then
# on the apps are deployed from Git (gitops/apps), never from this file.
# See docs/06-argocd.md, Step 6.2.
# =============================================================================

module "platform" {
  source = "../../modules/k8s-platform"

  # Same versions as Phase 3's scripts/k8s-up.sh.
  envoy_gateway_version        = "v1.10.0"
  metrics_server_chart_version = "3.14.0"

  # kind specifics (see the table at the top of the module's variables.tf).
  gateway_service_type        = "NodePort"
  gateway_node_port           = local.cluster.gateway_node_port # same number as the kind port mapping
  metrics_server_insecure_tls = true

  app_namespaces = var.app_namespaces

  # Phase 6: GitOps.
  install_argocd            = true
  argocd_chart_version      = "10.20.4" # Argo CD v3.6.4
  argocd_apps_chart_version = "2.0.10"
  argocd_hostname           = "argocd.localhost" # http://argocd.localhost:8090 (same front door as the app)
  gitops_repo_url           = var.gitops_repo_url
  gitops_revision           = var.gitops_revision

  # Phase 7: the namespace + Grafana password. The stack itself comes from Git (Argo CD).
  monitoring_namespace = "monitoring"
}
