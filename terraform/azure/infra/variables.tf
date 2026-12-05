# =============================================================================
# Inputs of the infra layer. name / suffix / location: the SAME as in ../bootstrap and
# ../platform. Everything else has a lab-sized default; override in a *.tfvars file
# (see example.tfvars; *.tfvars are git-ignored except the example).
# =============================================================================

variable "name" {
  description = "Short project name used in every resource name (same in all Azure layers)."
  type        = string
  default     = "devopslab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.name))
    error_message = "name: 3-12 lowercase letters/digits, starting with a letter."
  }
}

variable "suffix" {
  description = "Fixed suffix for globally unique names (same in all Azure layers). Change it if a name is taken."
  type        = string
  default     = "vf8a2"

  validation {
    condition     = can(regex("^[a-z0-9]{4,6}$", var.suffix))
    error_message = "suffix: 4-6 lowercase letters/digits."
  }
}

variable "location" {
  description = "Azure region (same in all Azure layers)."
  type        = string
  default     = "westeurope"
}

variable "kubernetes_version" {
  description = "AKS Kubernetes minor version. Check what the region offers: az aks get-versions -l westeurope -o table."
  type        = string
  default     = "1.36"
}

variable "node_vm_size" {
  description = "VM size of the AKS nodes. Standard_B2s = 2 vCPU / 4 GiB, ~0.048 USD/h each in West Europe (Dec 2026)."
  type        = string
  default     = "Standard_B2s"
}

variable "node_count" {
  description = "Number of AKS nodes. 2 = the app keeps running while one node is upgraded or replaced."
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 3
    error_message = "node_count: 1-3 (a free-trial vCPU quota won't allow much more)."
  }
}

variable "db_sku" {
  description = "PostgreSQL Flexible Server size. B_Standard_B1ms = 1 vCore (burstable) / 2 GiB, ~0.02 USD/h."
  type        = string
  default     = "B_Standard_B1ms"
}

variable "db_databases" {
  description = "Databases created on the server, one per environment (the app's dev and prod share the server, not the data)."
  type        = set(string)
  default     = ["taskapi_dev", "taskapi_prod"]
}

variable "app_hostname_label" {
  description = "DNS label of the Gateway's public IP. The app's public address becomes <label>.<location>.cloudapp.azure.com."
  type        = string
  default     = "taskapi-vf8a2"
}

variable "github_repository" {
  description = "owner/repo whose GitHub Actions (main branch) may import images into the registry, without any stored password (OIDC)."
  type        = string
  default     = "valinfernanda/devops-project"
}

variable "budget_amount" {
  description = "Monthly budget in the subscription's currency. Alerts at 50 %, 80 % (actual) and 100 % (forecast)."
  type        = number
  default     = 150
}

variable "budget_emails" {
  description = "Who gets the budget alert e-mails. No default on purpose: put your address in a git-ignored my.tfvars, never in Git."
  type        = list(string)
}
