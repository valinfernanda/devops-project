# =============================================================================
# Inputs of the cluster layer. Defaults reproduce the Phase 3 cluster exactly
# (k8s/kind-cluster.yaml). Override them in a *.tfvars file (see example.tfvars).
# =============================================================================

variable "cluster_name" {
  description = "Name of the kind cluster (the kubectl context becomes kind-<name>)."
  type        = string
  default     = "devops-lab"

  validation {
    # kind turns the name into Docker container names and a DNS-style label.
    condition     = can(regex("^[a-z0-9]([-a-z0-9]*[a-z0-9])?$", var.cluster_name))
    error_message = "cluster_name must be lowercase letters, digits and dashes (DNS label)."
  }
}

variable "node_image" {
  description = "kindest/node image for EVERY node, pinned by digest (same as k8s/kind-cluster.yaml)."
  type        = string
  default     = "kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5"

  validation {
    condition     = can(regex("@sha256:[a-f0-9]{64}$", var.node_image))
    error_message = "node_image must be pinned by digest (…@sha256:<64 hex>), never by tag alone."
  }
}

variable "worker_count" {
  description = "Number of worker nodes (pods run there). 2 = see pods spread over nodes."
  type        = number
  default     = 2

  validation {
    condition     = var.worker_count >= 1 && var.worker_count <= 5
    error_message = "worker_count must be between 1 and 5 (each node is a container using ~500 MB RAM)."
  }
}

variable "gateway_host_port" {
  description = "Laptop port that reaches the Envoy Gateway NodePort (8090: 8080 is taken on this laptop, Step 3.2)."
  type        = number
  default     = 8090
}

variable "gateway_node_port" {
  description = "NodePort Envoy listens on inside the cluster. MUST match the platform layer's gateway_node_port."
  type        = number
  default     = 30080

  validation {
    condition     = var.gateway_node_port >= 30000 && var.gateway_node_port <= 32767
    error_message = "gateway_node_port must be in the Kubernetes NodePort range 30000-32767."
  }
}
