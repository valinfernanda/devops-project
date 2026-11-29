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
  description = "Commands to deploy the app on top (owned by the app pipeline, not Terraform)."
  value       = <<-EOT
    kubectl config use-context ${local.cluster.kubectl_context}
    helm upgrade --install taskapi helm/taskapi -n taskapi-dev -f helm/taskapi/values-dev.yaml --wait
    curl ${replace(local.cluster.gateway_url_hint, "<hostname>", "taskapi-dev")}/health
  EOT
}
