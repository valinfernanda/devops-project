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

variable "gitops_repo_url" {
  description = "Git repository Argo CD watches (Phase 6)."
  type        = string
  default     = "https://github.com/valinfernanda/devops-project.git"
}

variable "gitops_revision" {
  description = "Branch the root Application follows. Override only to test a branch BEFORE merging (Step 6.4)."
  type        = string
  default     = "main"
}
