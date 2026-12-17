# Second AKS cluster: Azure CNI powered by Cilium, same VNet as cluster 0 (index 0), own subnets.
# Pods get VNet IPs (pod subnet mode, no overlay). Egress: same route table as cluster 0,
# so the default route programmed by the Aviatrix spoke (private_route_table_config) applies.

# Node subnet (second /25 of the infra range)
resource "azurerm_subnet" "cilium-aks-subnet" {
  count = var.enable_cilium_cluster ? 1 : 0

  address_prefixes     = [cidrsubnet(var.vnet_address_space[0].infra_cidr, 2, 1)]
  name                 = "cilium-aks-subnet"
  resource_group_name  = azurerm_resource_group.aks-lab-rg[0].name
  virtual_network_name = azurerm_virtual_network.vnet[0].name
}

# Pod subnet (extra VNet address space)
resource "azurerm_subnet" "cilium-pod-subnet" {
  count = var.enable_cilium_cluster ? 1 : 0

  address_prefixes     = [var.cilium_pod_cidr]
  name                 = "cilium-pod-subnet"
  resource_group_name  = azurerm_resource_group.aks-lab-rg[0].name
  virtual_network_name = azurerm_virtual_network.vnet[0].name

  lifecycle {
    ignore_changes = [delegation]
  }
}

# Same route table as cluster 0: default route to the Aviatrix spoke gateway
resource "azurerm_subnet_route_table_association" "cilium-aks-subnet-rt-assoc" {
  count = var.enable_cilium_cluster ? 1 : 0

  route_table_id = azurerm_route_table.aks-subnet-rt[0].id
  subnet_id      = azurerm_subnet.cilium-aks-subnet[0].id
}

resource "azurerm_subnet_route_table_association" "cilium-pod-subnet-rt-assoc" {
  count = var.enable_cilium_cluster ? 1 : 0

  route_table_id = azurerm_route_table.aks-subnet-rt[0].id
  subnet_id      = azurerm_subnet.cilium-pod-subnet[0].id
}

resource "azurerm_kubernetes_cluster" "cilium" {
  count = var.enable_cilium_cluster ? 1 : 0

  location            = var.azure_r1_location
  name                = "aks-clust-cilium-0"
  resource_group_name = azurerm_resource_group.aks-lab-rg[0].name
  dns_prefix          = "ananableu-cilium"
  kubernetes_version  = var.kubernetes_version
  oidc_issuer_enabled = true

  identity {
    type = "SystemAssigned"
  }
  default_node_pool {
    name                        = "agentpool"
    vm_size                     = "Standard_D2_v2"
    node_count                  = var.node_count
    temporary_name_for_rotation = "temp"
    upgrade_settings {
      max_surge = "10%"
    }
    pod_subnet_id  = azurerm_subnet.cilium-pod-subnet[0].id
    vnet_subnet_id = azurerm_subnet.cilium-aks-subnet[0].id
  }
  linux_profile {
    admin_username = "admin-lab"
    ssh_key {
      key_data = var.ssh_public_key
    }
  }
  network_profile {
    network_plugin     = "azure"
    network_data_plane = "cilium"
    network_policy     = "cilium"
    outbound_type      = "userDefinedRouting"
  }

  # Spoke (and its default route on the shared route table) must exist first
  depends_on = [
    module.azr_r1_spoke_aks,
    azurerm_subnet_route_table_association.cilium-aks-subnet-rt-assoc,
    azurerm_subnet_route_table_association.cilium-pod-subnet-rt-assoc,
  ]
}

resource "azurerm_role_assignment" "cilium-network-contributor" {
  count = var.enable_cilium_cluster ? 1 : 0

  scope                = azurerm_virtual_network.vnet[0].id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_kubernetes_cluster.cilium[0].identity[0].principal_id
}
