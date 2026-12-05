output "app_url" {
  description = "Public address of taskapi prod (after Argo CD synced it, Step 8.6)."
  value       = "http://${data.azurerm_public_ip.gateway.fqdn}"
}

output "argocd" {
  description = "How to reach the Argo CD UI (not public)."
  value       = "kubectl -n ${module.platform.argocd_namespace} port-forward svc/argocd-server 8080:80   → http://localhost:8080"
}

output "releases" {
  description = "Helm releases installed by the module: name → chart version."
  value       = module.platform.releases
}
