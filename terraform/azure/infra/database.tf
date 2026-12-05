# =============================================================================
# Azure Database for PostgreSQL – Flexible Server: a MANAGED database. Azure does the
# backups (7 days, point-in-time restore), patching and the machine; we get a host name.
# Replaces the in-cluster postgres StatefulSet of kind (helm/taskapi: postgres.enabled: false).
# Private access only: an IP in snet-db, no public endpoint.
# =============================================================================

resource "random_password" "db_admin" {
  length      = 32
  special     = false # avoids escaping trouble in the connection URL
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
}

resource "azurerm_postgresql_flexible_server" "main" {
  name                = "psql-${var.name}-${var.suffix}" # becomes <name>.postgres.database.azure.com
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  version             = "17" # same major version as postgres:17-alpine on kind
  sku_name            = var.db_sku
  storage_mb          = 32768 # 32 GiB, the smallest size
  storage_tier        = "P4"

  delegated_subnet_id           = azurerm_subnet.db.id
  private_dns_zone_id           = azurerm_private_dns_zone.db.id
  public_network_access_enabled = false

  # Lab simplification: the app logs in as the server's administrator, in its own database
  # per environment. Production: one non-admin role per environment (CREATE ROLE … in a
  # migration or with the postgresql Terraform provider), admin only for humans.
  administrator_login    = local.db_admin_login
  administrator_password = random_password.db_admin.result

  backup_retention_days        = 7
  geo_redundant_backup_enabled = false

  tags = local.tags

  depends_on = [azurerm_private_dns_zone_virtual_network_link.db]

  lifecycle {
    # Azure picks an availability zone when none is given; don't try to move it afterwards.
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_database" "app" {
  for_each  = var.db_databases
  name      = each.value
  server_id = azurerm_postgresql_flexible_server.main.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

locals {
  db_admin_login = "taskapi" # = database.user in helm/taskapi/values.yaml
}
