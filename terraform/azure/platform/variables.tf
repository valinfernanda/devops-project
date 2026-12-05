# Same "name" as the other two Azure layers: this layer finds their resources BY NAME.

variable "name" {
  description = "Short project name used in every resource name (must match terraform/azure/infra)."
  type        = string
  default     = "devopslab"
}

variable "app_namespaces" {
  description = "Namespaces for the app (same as on kind)."
  type        = set(string)
  default     = ["taskapi-dev", "taskapi-prod"]
}

variable "gitops_repo_url" {
  description = "Git repository Argo CD watches."
  type        = string
  default     = "https://github.com/valinfernanda/devops-project.git"
}

variable "gitops_revision" {
  description = "Branch the root Application follows. Override only to test a branch BEFORE merging (like Step 6.4)."
  type        = string
  default     = "main"
}
