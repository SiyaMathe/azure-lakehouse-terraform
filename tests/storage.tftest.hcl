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

variables {
  name                       = "stlakehousedevsan1a2b"
  resource_group_name        = "rg-test"
  location                   = "southafricanorth"
  key_vault_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.KeyVault/vaults/kv-test"
  cmk_key_id                 = "https://kv-test.vault.azure.net/keys/cmk-lakehouse-storage"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
  private_dns_zone_ids = {
    dfs  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.dfs.core.windows.net"
    blob = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
  }
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log-test"
}

run "storage_is_adls_gen2_and_locked_down" {
  command = plan
  module {
    source = "./modules/storage"
  }

  assert {
    condition     = azurerm_storage_account.this.is_hns_enabled
    error_message = "Hierarchical namespace must be enabled (ADLS Gen2)."
  }
  assert {
    condition     = azurerm_storage_account.this.shared_access_key_enabled == false
    error_message = "Shared keys must be disabled: Entra ID only."
  }
  assert {
    condition     = azurerm_storage_account.this.public_network_access_enabled == false
    error_message = "Public network access must be off when no IPs are allowed."
  }
  assert {
    condition     = azurerm_storage_account.this.min_tls_version == "TLS1_2"
    error_message = "Minimum TLS must be 1.2."
  }
  assert {
    condition     = azurerm_storage_account.this.network_rules[0].default_action == "Deny"
    error_message = "Firewall must default to Deny."
  }
  assert {
    condition     = azurerm_storage_account.this.infrastructure_encryption_enabled
    error_message = "Double encryption must be enabled."
  }
  assert {
    condition     = azurerm_storage_account.this.customer_managed_key[0].key_vault_key_id == var.cmk_key_id
    error_message = "Storage must be encrypted with the customer-managed key."
  }
  assert {
    condition     = toset(keys(azurerm_storage_container.layers)) == toset(["bronze", "silver", "gold", "unity-catalog"])
    error_message = "One private container per lakehouse layer is required."
  }
  assert {
    condition     = alltrue([for c in azurerm_storage_container.layers : c.container_access_type == "private"])
    error_message = "Containers must be private."
  }
  assert {
    condition     = length(azurerm_private_endpoint.this) == 2
    error_message = "dfs and blob private endpoints are required."
  }
  assert {
    condition     = output.container_urls["gold"] == "abfss://gold@stlakehousedevsan1a2b.dfs.core.windows.net/"
    error_message = "Container URLs must be abfss:// URLs for Unity Catalog."
  }
}

run "allowing_an_ip_opens_only_the_firewall_rule" {
  command = plan
  module {
    source = "./modules/storage"
  }
  variables {
    allowed_ip_ranges = ["203.0.113.10"]
  }

  assert {
    condition     = azurerm_storage_account.this.public_network_access_enabled
    error_message = "An allowed IP needs public network access with a Deny-by-default firewall."
  }
  assert {
    condition     = azurerm_storage_account.this.network_rules[0].default_action == "Deny"
    error_message = "Firewall must still default to Deny."
  }
}

run "rejects_invalid_storage_name" {
  command = plan
  module {
    source = "./modules/storage"
  }
  variables {
    name = "Invalid_Name"
  }
  expect_failures = [var.name]
}

run "rejects_unknown_replication_type" {
  command = plan
  module {
    source = "./modules/storage"
  }
  variables {
    replication_type = "XRS"
  }
  expect_failures = [var.replication_type]
}
