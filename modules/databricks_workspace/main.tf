# Premium Databricks workspace (required for Unity Catalog) injected into our VNet with secure
# cluster connectivity, plus the access connector whose managed identity Unity Catalog uses to
# reach ADLS. No storage keys or service principal secrets anywhere.

resource "azurerm_databricks_workspace" "this" {
  #checkov:skip=CKV2_AZURE_48:Root DBFS holds no data - all data lives in Unity Catalog external locations on the CMK-encrypted lake.
  name                                  = "dbw-${var.name_prefix}"
  resource_group_name                   = var.resource_group_name
  location                              = var.location
  sku                                   = "premium"
  managed_resource_group_name           = "rg-${var.name_prefix}-dbw-managed"
  public_network_access_enabled         = var.public_network_access_enabled
  network_security_group_rules_required = var.public_network_access_enabled ? "AllRules" : "NoAzureDatabricksRules"
  infrastructure_encryption_enabled     = true
  tags                                  = var.tags

  custom_parameters {
    no_public_ip                                         = true
    virtual_network_id                                   = var.virtual_network_id
    public_subnet_name                                   = var.host_subnet_name
    private_subnet_name                                  = var.container_subnet_name
    public_subnet_network_security_group_association_id  = var.host_nsg_association_id
    private_subnet_network_security_group_association_id = var.container_nsg_association_id
  }
}

# With public access off, users and the Databricks provider reach the workspace through this
# front-end Private Link endpoint (resolved via privatelink.azuredatabricks.net).
resource "azurerm_private_endpoint" "ui_api" {
  count = var.public_network_access_enabled ? 0 : 1

  name                = "pe-dbw-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-dbw-${var.name_prefix}"
    private_connection_resource_id = azurerm_databricks_workspace.this.id
    subresource_names              = ["databricks_ui_api"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "databricks"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }
}

resource "azurerm_databricks_access_connector" "unity_catalog" {
  name                = "dbac-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_monitor_diagnostic_setting" "workspace" {
  name                       = "diag-to-log-analytics"
  target_resource_id         = azurerm_databricks_workspace.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = var.diagnostic_log_categories
    content {
      category = enabled_log.value
    }
  }
}
