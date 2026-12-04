# =============================================================================
# 6. Monitoring (Phase 7): only what the PLATFORM must own BEFORE Argo CD installs
#    the monitoring stack from Git (gitops/apps/monitoring-*.yaml):
#
#   6a. namespace "monitoring"          (its Pod Security level is a platform decision)
#   6b. Secret "grafana-admin"          (random password; never in Git)
#
# Why not let the Grafana chart make its own password? The same trap as the DB password
# in Phase 6 (docs/06, Real problem #1): Argo CD renders charts with "helm template", so a
# chart-generated random value changes on every render. A password made ONCE, here, and
# only REFERENCED by the chart (admin.existingSecret) never changes.
# Explained in docs/07-monitoring.md, Step 7.3.
# =============================================================================

resource "kubernetes_namespace_v1" "monitoring" {
  count = var.monitoring_namespace == null ? 0 : 1

  metadata {
    name = var.monitoring_namespace
    labels = {
      # "privileged", on purpose and only here: node-exporter reads the node's own
      # /proc and /sys and uses the node's network (hostPID, hostNetwork, hostPath),
      # which "baseline" and "restricted" forbid. That's its whole job (node CPU,
      # memory, disk). Nothing else may run in this namespace.
      "pod-security.kubernetes.io/enforce" = "privileged"
      "pod-security.kubernetes.io/warn"    = "baseline" # still WARN about anything beyond baseline
      "gateway-access"                     = "true"     # Grafana / Prometheus / Alertmanager UIs
      "app.kubernetes.io/managed-by"       = "terraform"
    }
  }
}

resource "random_password" "grafana_admin" {
  count = var.monitoring_namespace == null ? 0 : 1

  length  = 32
  special = false # avoids quoting trouble when you paste it into a login form
}

resource "kubernetes_secret_v1" "grafana_admin" {
  count = var.monitoring_namespace == null ? 0 : 1

  metadata {
    name      = "grafana-admin"
    namespace = kubernetes_namespace_v1.monitoring[0].metadata[0].name
  }

  # Key names the Grafana chart expects with admin.existingSecret (its defaults).
  data = {
    admin-user     = "admin"
    admin-password = random_password.grafana_admin[0].result
  }
}
