# =============================================================================
# What this layer hands to the next one (../platform reads these from the state
# file with a terraform_remote_state data source).
#
# The certificates and the key are the cluster's ADMIN credentials: marked
# "sensitive" so Terraform never prints them in plan/apply output. They are still
# stored in plain text inside terraform.tfstate: that's why the state file is never
# committed, and why a real team keeps state in an encrypted, access-controlled
# backend (Phase 8: an Azure Storage Account).
# =============================================================================

output "cluster_name" {
  description = "Name of the kind cluster."
  value       = kind_cluster.this.name
}

output "kubectl_context" {
  description = "kubectl context written to ~/.kube/config (kubectl config use-context <this>)."
  value       = kind_cluster.this.context_name
}

output "endpoint" {
  description = "URL of the Kubernetes API server, as seen from this laptop."
  value       = kind_cluster.this.endpoint
}

output "cluster_ca_certificate" {
  description = "CA certificate used to verify the API server (PEM)."
  value       = kind_cluster.this.cluster_ca_certificate
  sensitive   = true
}

output "client_certificate" {
  description = "Admin client certificate (PEM)."
  value       = kind_cluster.this.client_certificate
  sensitive   = true
}

output "client_key" {
  description = "Admin client private key (PEM)."
  value       = kind_cluster.this.client_key
  sensitive   = true
}

output "gateway_node_port" {
  description = "NodePort the platform layer must give the Envoy service (matches the port mapping)."
  value       = var.gateway_node_port
}

output "gateway_url_hint" {
  description = "Where the front door answers once the platform layer is applied."
  value       = "http://<hostname>.localhost:${var.gateway_host_port}"
}
