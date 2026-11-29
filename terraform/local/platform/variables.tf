variable "cluster_state_path" {
  description = "Path to the cluster layer's state file (relative to this folder)."
  type        = string
  default     = "../cluster/terraform.tfstate"
}

variable "app_namespaces" {
  description = "Namespaces to create for the app's Helm releases (Phase 3, Step 3.9)."
  type        = set(string)
  default     = ["taskapi-dev", "taskapi-prod"]
}
