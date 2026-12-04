# =============================================================================
# 5. Argo CD (Phase 6): the GitOps controller. It is PLATFORM software, like the
#    Gateway: one per cluster, shared by every app team, owned by the platform team.
#    So Terraform installs it. What Argo CD then deploys (the apps) lives in Git
#    (gitops/), not here.
#
#   5a. namespace "argocd"   (labels: may attach routes to the Gateway)
#   5b. Argo CD itself       (argo-cd chart: controllers, repo server, UI/API, CRDs)
#   5c. the "root" app       (argocd-apps chart: ONE Application pointing at gitops/apps)
#
# After 5c, Terraform's job ends. Everything else is "app of apps": the root app
# reads gitops/apps/ from Git and creates the other Applications from there.
# Explained in docs/06-argocd.md, Steps 6.2 and 6.3.
# =============================================================================

resource "kubernetes_namespace_v1" "argocd" {
  count = var.install_argocd ? 1 : 0

  metadata {
    name = "argocd"
    labels = {
      # Argo CD's own pods meet the "restricted" Pod Security Standard (checked in Step 6.2),
      # so the platform namespace gets the same protection as the app namespaces.
      "pod-security.kubernetes.io/enforce" = var.pod_security_level
      "pod-security.kubernetes.io/warn"    = var.pod_security_level
      "gateway-access"                     = "true" # allowed to attach the UI's HTTPRoute
      "app.kubernetes.io/managed-by"       = "terraform"
    }
  }
}

resource "helm_release" "argocd" {
  count = var.install_argocd ? 1 : 0

  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd_chart_version
  namespace  = kubernetes_namespace_v1.argocd[0].metadata[0].name

  values = [yamlencode({
    global = {
      domain = coalesce(var.argocd_hostname, "argocd.local") # used in links the UI builds
    }

    configs = {
      params = {
        # The UI is served as plain HTTP behind our Gateway (which itself only has an HTTP
        # listener on 127.0.0.1). Without this, argocd-server answers every HTTP request
        # with a redirect to HTTPS → endless redirect loop. On a real cluster: TLS at the
        # Gateway (cert-manager) and this stays true, or TLS end-to-end.
        "server.insecure" = true
      }
      cm = {
        # How often Argo CD asks Git "anything new?" (default 120s + up to 60s jitter).
        # There is no webhook from GitHub to a laptop, so polling is all we have; 60s
        # makes the demos faster. With a webhook (real cluster) the default is fine.
        "timeout.reconciliation"        = "60s"
        "timeout.reconciliation.jitter" = "10s"
      }
    }

    # Not needed here, and each one is an extra pod on a laptop cluster:
    dex           = { enabled = false } # SSO login (GitHub/Entra ID…). We log in as "admin".
    notifications = { enabled = false } # Slack/email on sync events. Phase 7 is about alerts.

    server = {
      httproute = {
        enabled = var.argocd_hostname != null
        parentRefs = [{
          name      = var.gateway_name
          namespace = helm_release.envoy_gateway.namespace
        }]
        hostnames = var.argocd_hostname == null ? [] : [var.argocd_hostname]
      }
    }
  })]

  wait    = true
  timeout = 600 # first install pulls ~5 images
  atomic  = true

  # The UI's HTTPRoute is a Gateway API object: its CRD comes with Envoy Gateway (step 1).
  depends_on = [helm_release.gateway]
}

# The ONE Application Terraform creates. A local chart would work too; argocd-apps is the
# official tiny chart made for exactly this ("bootstrap the first Applications").
# Why not kubernetes_manifest? Same reason as the Gateway (main.tf, step 4): the
# Application type doesn't exist at plan time on a fresh cluster.
resource "helm_release" "argocd_root_app" {
  count = var.install_argocd ? 1 : 0

  name       = "argocd-root-app"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = var.argocd_apps_chart_version
  namespace  = helm_release.argocd[0].namespace

  values = [yamlencode({
    applications = {
      root = {
        namespace = helm_release.argocd[0].namespace
        project   = "default" # the root app manages AppProjects, so it can't live in one of them
        source = {
          repoURL        = var.gitops_repo_url
          targetRevision = var.gitops_revision
          path           = var.gitops_apps_path
        }
        destination = {
          server    = "https://kubernetes.default.svc" # "this same cluster"
          namespace = helm_release.argocd[0].namespace # Applications live in argocd's namespace
        }
        syncPolicy = {
          automated = {
            prune    = true # an Application file removed from Git → its Application is removed
            selfHeal = true # an Application edited by hand → put back as in Git
          }
        }
      }
    }
  })]

  wait   = true
  atomic = true
}
