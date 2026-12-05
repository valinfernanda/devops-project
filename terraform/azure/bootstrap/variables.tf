# =============================================================================
# Inputs. name / suffix / location must be THE SAME in all three Azure layers
# (bootstrap, infra, platform): the names of everything are built from them.
# =============================================================================

variable "name" {
  description = "Short project name used in every resource name."
  type        = string
  default     = "devopslab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.name))
    error_message = "name: 3-12 lowercase letters/digits, starting with a letter (it ends up in Storage Account and registry names, which allow nothing else)."
  }
}

variable "suffix" {
  description = "Fixed random-looking suffix that makes the globally unique names (storage, registry, key vault, database) unique. Change it if Azure says a name is taken."
  type        = string
  default     = "vf8a2"

  validation {
    condition     = can(regex("^[a-z0-9]{4,6}$", var.suffix))
    error_message = "suffix: 4-6 lowercase letters/digits."
  }
}

variable "location" {
  description = "Azure region. West Europe: close to Vienna, and the region where a free-trial subscription gets a larger vCPU quota."
  type        = string
  default     = "westeurope"
}
