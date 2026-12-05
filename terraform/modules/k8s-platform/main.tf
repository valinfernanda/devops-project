# =============================================================================
# The PLATFORM layer of a Kubernetes cluster, as code. Everything that Phase 3's
# scripts/k8s-up.sh installed by hand on top of an empty cluster:
#
#   1. Envoy Gateway        (Gateway API controller + CRDs)   ← Step 3.7
#   2. metrics-server       (kubectl top, HPA)                ← Step 3.8 G
#   3. app namespaces       (restricted + gateway-access)     ← k8s/platform/namespaces.yaml
#   4. the front door       (EnvoyProxy, GatewayClass, Gateway) ← k8s/platform/gateway.yaml
#   5. Argo CD + root app   (optional, Phase 6)               ← argocd.tf
#   6. monitoring namespace + Grafana admin Secret (Phase 7)  ← monitoring.tf
#
# Order matters (4 needs the CRDs from 1). Terraform works the order out from the
# references between resources, plus one explicit depends_on.
# Explained in docs/04-terraform.md, Steps 4.6 to 4.8.
# =============================================================================

locals {
  # Labels every app namespace gets. Same labels as Phase 3, plus "managed-by" so
  # anyone running kubectl can see that Terraform owns this object (don't edit by hand).
  app_namespace_labels = {
    "pod-security.kubernetes.io/enforce" = var.pod_security_level
    "pod-security.kubernetes.io/warn"    = var.pod_security_level
    "gateway-access"                     = "true"
    "app.kubernetes.io/managed-by"       = "terraform"
  }
}

# -----------------------------------------------------------------------------
# 1. Envoy Gateway: the program that turns Gateway / HTTPRoute objects into a
#    running Envoy proxy. Its chart also installs the Gateway API CRDs.
# -----------------------------------------------------------------------------
resource "helm_release" "envoy_gateway" {
  name             = "eg"
  repository       = "oci://docker.io/envoyproxy" # chart stored in a container registry (OCI)
  chart            = "gateway-helm"
  version          = var.envoy_gateway_version
  namespace        = "envoy-gateway-system"
  create_namespace = true

  wait    = true # apply only finishes when the controller pods are Ready
  timeout = 600  # seconds; the first install pulls several images
  atomic  = true # if the install fails, roll it back instead of leaving a half-installed release
}

# -----------------------------------------------------------------------------
# 2. metrics-server: CPU/memory numbers for `kubectl top` and the HPA.
# -----------------------------------------------------------------------------
resource "helm_release" "metrics_server" {
  count = var.install_metrics_server ? 1 : 0 # count = 0 → resource not created at all

  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = var.metrics_server_chart_version
  namespace  = "kube-system"

  # Chart values as real YAML (yamlencode) instead of `--set "args={…}"` strings:
  # Terraform checks the types, and the plan shows exactly what changes.
  values = [yamlencode({
    args = var.metrics_server_insecure_tls ? ["--kubelet-insecure-tls"] : []
  })]

  wait    = true
  timeout = 300
  atomic  = true
}

# -----------------------------------------------------------------------------
# 3. Namespaces for the apps. for_each = one namespace per name in the set;
#    adding "taskapi-staging" to the list later creates exactly one more.
# -----------------------------------------------------------------------------
resource "kubernetes_namespace_v1" "app" {
  for_each = var.app_namespaces

  metadata {
    name   = each.value
    labels = local.app_namespace_labels
  }
}

# -----------------------------------------------------------------------------
# 4. The front door: EnvoyProxy + GatewayClass + Gateway.
#
# Why a small local Helm chart (charts/platform-gateway) and not kubernetes_manifest?
# kubernetes_manifest asks the cluster about the object's type DURING `plan`. On a
# fresh cluster the types EnvoyProxy/GatewayClass/Gateway don't exist yet (their
# CRDs come with step 1, at apply time), so the very first plan fails.
# helm_release only talks to the cluster at apply time, after step 1 is done.
# See "Real error" in Step 4.7 of docs/04-terraform.md.
# -----------------------------------------------------------------------------
resource "helm_release" "gateway" {
  name      = "platform-gateway"
  chart     = "${path.module}/charts/platform-gateway" # local folder, no repository
  namespace = helm_release.envoy_gateway.namespace     # this reference also orders it after step 1

  values = [yamlencode({
    gatewayName = var.gateway_name
    service = {
      type        = var.gateway_service_type
      nodePort    = var.gateway_node_port
      annotations = var.gateway_service_annotations
    }
  })]

  wait    = true
  timeout = 300
  atomic  = true

  # Spelled out for the reader (the namespace reference above already implies it):
  # the CRDs must exist before Helm can create objects of those kinds.
  depends_on = [helm_release.envoy_gateway]
}
