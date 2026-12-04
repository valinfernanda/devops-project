output "kubectl_context" {
  description = "kubectl context of the cluster this layer installed into."
  value       = local.cluster.kubectl_context
}

output "releases" {
  description = "Platform Helm releases: name → chart version."
  value       = module.platform.releases
}

output "app_namespaces" {
  description = "Namespaces ready for the app's Helm releases."
  value       = module.platform.app_namespaces
}

output "next_steps" {
  description = "What to do next. Since Phase 6 the apps are deployed by Argo CD from Git, not by hand."
  value       = <<-EOT
    kubectl config use-context ${local.cluster.kubectl_context}
    kubectl -n argocd get applications          # root, taskapi-dev, taskapi-prod (wait ~1-2 min)
    Argo CD UI: ${replace(local.cluster.gateway_url_hint, "<hostname>.localhost", "argocd.localhost")}  (user: admin)
    password:   kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
    curl ${replace(local.cluster.gateway_url_hint, "<hostname>", "taskapi-dev")}/health
    Grafana:    ${replace(local.cluster.gateway_url_hint, "<hostname>.localhost", "grafana.localhost")}  (user: admin)
    password:   kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
  EOT
}
