# Which subscription: set ARM_SUBSCRIPTION_ID in your shell (docs/08, Step 8.2):
#   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
# Who you are: your "az login" session (no keys or passwords in files).
provider "azurerm" {
  features {}
  # The Storage Account has shared keys switched OFF, so Terraform must use your Entra ID
  # login (not an account key) to create the container inside it.
  storage_use_azuread = true
}
