# =============================================================================
# Resource group + network.
#
#   VNet 10.10.0.0/16
#   ├── snet-aks  10.10.0.0/22   the AKS NODES (pods get IPs from a separate overlay range,
#   │                            10.244.0.0/16, so this subnet only needs one IP per node)
#   └── snet-db   10.10.8.0/24   delegated to PostgreSQL Flexible Server: the database gets
#                                a PRIVATE IP here and no public endpoint at all
#   private DNS zone <name>.private.postgres.database.azure.com, linked to the VNet, so
#   names of the database resolve to that private IP inside the VNet only.
# =============================================================================

data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

resource "azurerm_resource_group" "main" {
  name     = "rg-${var.name}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_virtual_network" "main" {
  name                = "vnet-${var.name}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  address_space       = ["10.10.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "aks" {
  name                 = "snet-aks"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.10.0.0/22"]
}

resource "azurerm_subnet" "db" {
  name                 = "snet-db"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.10.8.0/24"]

  # "Delegation": this subnet belongs to the PostgreSQL service; nothing else can be put in it.
  delegation {
    name = "postgres"
    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_private_dns_zone" "db" {
  name                = "${var.name}.private.postgres.database.azure.com"
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "db" {
  name                = "vnet-${var.name}"
  private_dns_zone_id = azurerm_private_dns_zone.db.id
  virtual_network_id  = azurerm_virtual_network.main.id
  tags                = local.tags
}

locals {
  tags = {
    project    = var.name
    managed-by = "terraform"
    layer      = "infra"
  }
}
