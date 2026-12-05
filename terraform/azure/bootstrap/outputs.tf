output "backend_config" {
  description = "Contents for terraform/azure/backend.hcl, used by the infra and platform layers (terraform init -backend-config=../backend.hcl)."
  value       = <<-EOT
    resource_group_name  = "${azurerm_resource_group.tfstate.name}"
    storage_account_name = "${azurerm_storage_account.tfstate.name}"
    container_name       = "${azurerm_storage_container.tfstate.name}"
    use_azuread_auth     = true
  EOT
}
