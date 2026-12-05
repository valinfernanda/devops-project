# =============================================================================
# The AKS cluster: Azure runs the control plane (API server, etcd, scheduler) for free
# ("Free" tier = no uptime SLA), we pay only for the 2 node VMs.
# =============================================================================

# Trivy AZU-0041 ("API server reachable from any IP"): accepted for the lab. Every call still
# needs a valid certificate or Entra ID token; nothing outside the cluster needs the API (Argo
# CD runs inside, CI never talks to it), only you, from a home IP that changes. Production:
# api_server_access_profile { authorized_ip_ranges = [...] } or a private cluster. docs/08, Step 8.4.
#trivy:ignore:AZU-0041
resource "azurerm_kubernetes_cluster" "main" {
  name                = "aks-${var.name}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  dns_prefix          = var.name
  kubernetes_version  = var.kubernetes_version
  sku_tier            = "Free"

  # Patch versions (1.36.x) and node OS images are updated by Azure in a maintenance
  # window; minor versions (1.36 → 1.37) stay a deliberate change of kubernetes_version.
  automatic_upgrade_channel = "patch"
  node_os_upgrade_channel   = "NodeImage"

  # Workload identity: pods can log in to Azure (Key Vault, …) as a managed identity,
  # with a short-lived token instead of a stored secret. Needs the OIDC issuer.
  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  role_based_access_control_enabled = true
  # Local admin account kept ON for the lab: Terraform's platform layer and your kubectl
  # use it (az aks get-credentials --admin). Production: Entra ID logins only
  # (local_account_disabled = true + azure_active_directory_role_based_access_control).
  local_account_disabled = false

  default_node_pool {
    name                        = "system"
    vm_size                     = var.node_vm_size
    node_count                  = var.node_count
    vnet_subnet_id              = azurerm_subnet.aks.id
    os_disk_size_gb             = 32        # default 128 GB: 4× the price for space we don't use
    os_disk_type                = "Managed" # small B-series VMs can't use ephemeral OS disks
    temporary_name_for_rotation = "systemtmp"
    tags                        = local.tags

    upgrade_settings {
      max_surge = "1" # during upgrades: 1 extra node at a time (needs 1 node of spare vCPU quota)
    }
  }

  # The cluster's own identity: creates load balancers, attaches disks, reads the subnet.
  identity {
    type = "SystemAssigned"
  }

  # Nodes come from the default_node_pool above, sized by us ("Manual"). "Auto" would be Node
  # Auto Provisioning (Karpenter picks VM sizes on demand): nice later, harder to predict the bill.
  node_provisioning_profile {
    mode = "Manual"
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"  # pods get IPs from pod_cidr, not from the VNet
    network_data_plane  = "cilium"   # eBPF data plane…
    network_policy      = "cilium"   # …which also enforces NetworkPolicies (as kindnet did, Step 7.7)
    load_balancer_sku   = "standard" # the only kind with availability zones and outbound rules
    pod_cidr            = "10.244.0.0/16"
    service_cidr        = "10.0.0.0/16" # must not overlap the VNet (10.10.0.0/16)
    dns_service_ip      = "10.0.0.10"
  }

  tags = local.tags

  lifecycle {
    # automatic_upgrade_channel moves the patch version; don't fight it on the next plan.
    ignore_changes = [kubernetes_version]
  }
}

# The cluster identity must be allowed to use OUR subnet (custom VNet) …
resource "azurerm_role_assignment" "aks_network" {
  scope                = azurerm_virtual_network.main.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_kubernetes_cluster.main.identity[0].principal_id
}

# … and OUR public IP, which lives in rg-<name>, not in the node resource group AKS creates.
resource "azurerm_role_assignment" "aks_gateway_ip" {
  scope                = azurerm_resource_group.main.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_kubernetes_cluster.main.identity[0].principal_id
}

# A fixed public IP for the Gateway (Envoy's LoadBalancer Service), created HERE so the app's
# address is known before the cluster even exists:
#   <app_hostname_label>.<location>.cloudapp.azure.com  (Azure's free DNS name for a public IP)
resource "azurerm_public_ip" "gateway" {
  name                = "pip-${var.name}-gateway"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = var.app_hostname_label
  tags                = local.tags
}
