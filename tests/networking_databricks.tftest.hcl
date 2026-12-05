# Mocked azurerm: realistic IDs so the provider's plan-time ID parsing passes.
mock_provider "azurerm" {
  mock_resource "azurerm_resource_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test"
    }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test"
    }
  }
  mock_resource "azurerm_subnet" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/snet-test"
    }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/networkSecurityGroups/nsg-test"
    }
  }
  mock_resource "azurerm_subnet_network_security_group_association" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet-test/subnets/snet-test"
    }
  }
  mock_resource "azurerm_public_ip" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/publicIPAddresses/pip-test"
    }
  }
  mock_resource "azurerm_nat_gateway" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/natGateways/ng-test"
    }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.dfs.core.windows.net"
    }
  }
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log-test"
    }
  }
  mock_resource "azurerm_key_vault" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.KeyVault/vaults/kv-test"
    }
  }
  mock_resource "azurerm_key_vault_key" {
    defaults = {
      id             = "https://kv-test.vault.azure.net/keys/cmk/0123456789abcdef0123456789abcdef"
      versionless_id = "https://kv-test.vault.azure.net/keys/cmk"
    }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-test"
      principal_id = "44444444-4444-4444-4444-444444444444"
    }
  }
  mock_resource "azurerm_storage_account" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Storage/storageAccounts/sttest"
    }
  }
  mock_resource "azurerm_databricks_workspace" {
    defaults = {
      id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Databricks/workspaces/dbw-test"
      workspace_url = "adb-1234567890123456.7.azuredatabricks.net"
    }
  }
  mock_resource "azurerm_databricks_access_connector" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Databricks/accessConnectors/dbac-test"
    }
  }
}

run "network_supports_secure_cluster_connectivity" {
  command = plan
  module {
    source = "./modules/networking"
  }
  variables {
    name_prefix                      = "lakehouse-dev-san"
    resource_group_name              = "rg-test"
    location                         = "southafricanorth"
    address_space                    = "10.10.0.0/22"
    databricks_host_subnet_cidr      = "10.10.0.0/24"
    databricks_container_subnet_cidr = "10.10.1.0/24"
    private_endpoint_subnet_cidr     = "10.10.2.0/26"
  }

  assert {
    condition     = alltrue([for s in azurerm_subnet.databricks : s.delegation[0].service_delegation[0].name == "Microsoft.Databricks/workspaces"])
    error_message = "Both Databricks subnets must be delegated to Microsoft.Databricks/workspaces."
  }
  assert {
    condition     = alltrue([for s in azurerm_subnet.databricks : s.default_outbound_access_enabled == false])
    error_message = "Default outbound access must be off; egress goes through the NAT gateway."
  }
  assert {
    condition     = length(azurerm_subnet_nat_gateway_association.databricks) == 2
    error_message = "Both Databricks subnets need the NAT gateway."
  }
  assert {
    condition     = toset([for z in azurerm_private_dns_zone.this : z.name]) == toset(["privatelink.dfs.core.windows.net", "privatelink.blob.core.windows.net", "privatelink.vaultcore.azure.net", "privatelink.azuredatabricks.net"])
    error_message = "Private DNS zones for dfs, blob, vault and databricks are required."
  }
}

run "rejects_databricks_subnet_smaller_than_26" {
  command = plan
  module {
    source = "./modules/networking"
  }
  variables {
    name_prefix                      = "lakehouse-dev-san"
    resource_group_name              = "rg-test"
    location                         = "southafricanorth"
    address_space                    = "10.10.0.0/22"
    databricks_host_subnet_cidr      = "10.10.0.0/27"
    databricks_container_subnet_cidr = "10.10.1.0/24"
    private_endpoint_subnet_cidr     = "10.10.2.0/26"
  }
  expect_failures = [var.databricks_host_subnet_cidr]
}

run "workspace_is_premium_with_no_public_ip" {
  command = plan
  module {
    source = "./modules/databricks_workspace"
  }
  variables {
    name_prefix                   = "lakehouse-prod-san"
    resource_group_name           = "rg-test"
    location                      = "southafricanorth"
    public_network_access_enabled = false
    virtual_network_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet"
    host_subnet_name              = "snet-dbx-host"
    container_subnet_name         = "snet-dbx-container"
    host_nsg_association_id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-dbx-host"
    container_nsg_association_id  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-dbx-container"
    log_analytics_workspace_id    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log-test"
    private_endpoint_subnet_id    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
    private_dns_zone_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.azuredatabricks.net"
  }

  assert {
    condition     = length(azurerm_private_endpoint.ui_api) == 1 && azurerm_private_endpoint.ui_api[0].private_service_connection[0].subresource_names[0] == "databricks_ui_api"
    error_message = "A private workspace needs a front-end Private Link endpoint."
  }
  assert {
    condition     = azurerm_databricks_workspace.this.sku == "premium"
    error_message = "Unity Catalog requires the premium SKU."
  }
  assert {
    condition     = azurerm_databricks_workspace.this.custom_parameters[0].no_public_ip
    error_message = "Secure cluster connectivity (no public IP) is required."
  }
  assert {
    condition     = azurerm_databricks_workspace.this.network_security_group_rules_required == "NoAzureDatabricksRules"
    error_message = "A private workspace must not require the public NSG rules."
  }
  assert {
    condition     = azurerm_databricks_access_connector.unity_catalog.identity[0].type == "SystemAssigned"
    error_message = "The access connector must use a managed identity."
  }
}
