output "gateway_name" {
  description = "Gateway that app HTTPRoutes reference in parentRefs."
  value       = var.gateway_name
}

output "gateway_namespace" {
  description = "Namespace of the Gateway (parentRefs.namespace in an HTTPRoute)."
  value       = helm_release.envoy_gateway.namespace
}

output "app_namespaces" {
  description = "App namespaces created, ready for `helm upgrade --install … -n <namespace>`."
  value       = sort([for ns in kubernetes_namespace_v1.app : ns.metadata[0].name])
}

output "releases" {
  description = "Helm releases installed by this module: name → chart version."
  value = merge(
    { (helm_release.envoy_gateway.name) = helm_release.envoy_gateway.version },
    { for r in helm_release.metrics_server : r.name => r.version },
    { (helm_release.gateway.name) = helm_release.gateway.version },
    { for r in helm_release.argocd : r.name => r.version },
    { for r in helm_release.argocd_root_app : r.name => r.version },
  )
}

output "argocd_namespace" {
  description = "Namespace of Argo CD (null when install_argocd is false)."
  value       = one(kubernetes_namespace_v1.argocd[*].metadata[0].name)
}

output "monitoring_namespace" {
  description = "Namespace of the monitoring stack (null when monitoring_namespace is null)."
  value       = one(kubernetes_namespace_v1.monitoring[*].metadata[0].name)
}
