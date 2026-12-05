# Subscription: ARM_SUBSCRIPTION_ID in your shell. Identity: your "az login" (docs/08, Step 8.2).
provider "azurerm" {
  features {
    key_vault {
      # A lab is destroyed at the end of the trial. Key Vault normally keeps deleted vaults
      # and secrets for days ("soft delete"); purge them on destroy so the same names can
      # be used again right away.
      purge_soft_delete_on_destroy               = true
      purge_soft_deleted_secrets_on_destroy      = true
      recover_soft_deleted_key_vaults            = true
      recover_soft_deleted_secrets               = true
      purge_soft_deleted_keys_on_destroy         = true
      purge_soft_deleted_certificates_on_destroy = true
    }
    resource_group {
      # Refuse to delete a resource group that still contains things Terraform doesn't know
      # (e.g. disks Kubernetes created). You'd see an error instead of silently losing them.
      prevent_deletion_if_contains_resources = true
    }
  }
}
