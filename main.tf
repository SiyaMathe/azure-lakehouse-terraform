data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name_prefix}"
  location = var.location
  tags     = local.tags
}

module "monitoring" {
  source = "./modules/monitoring"

  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  retention_in_days   = var.log_retention_days
  tags                = local.tags
}

module "networking" {
  source = "./modules/networking"

  name_prefix                      = local.name_prefix
  resource_group_name              = azurerm_resource_group.this.name
  location                         = var.location
  address_space                    = var.vnet_address_space
  databricks_host_subnet_cidr      = cidrsubnet(var.vnet_address_space, 2, 0)
  databricks_container_subnet_cidr = cidrsubnet(var.vnet_address_space, 2, 1)
  private_endpoint_subnet_cidr     = cidrsubnet(var.vnet_address_space, 4, 8)
  tags                             = local.tags
}

module "key_vault" {
  source = "./modules/key_vault"

  name                       = local.key_vault_name
  resource_group_name        = azurerm_resource_group.this.name
  location                   = var.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  admin_object_ids           = distinct(concat([data.azurerm_client_config.current.object_id], var.platform_admin_object_ids))
  allowed_ip_ranges          = var.allowed_ip_ranges
  private_endpoint_subnet_id = module.networking.private_endpoint_subnet_id
  private_dns_zone_id        = module.networking.private_dns_zone_ids["vault"]
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id
  tags                       = local.tags
}

module "databricks" {
  source = "./modules/databricks_workspace"

  name_prefix                   = local.name_prefix
  resource_group_name           = azurerm_resource_group.this.name
  location                      = var.location
  public_network_access_enabled = var.databricks_public_network_access
  virtual_network_id            = module.networking.vnet_id
  host_subnet_name              = module.networking.databricks_host_subnet_name
  container_subnet_name         = module.networking.databricks_container_subnet_name
  host_nsg_association_id       = module.networking.databricks_host_nsg_association_id
  container_nsg_association_id  = module.networking.databricks_container_nsg_association_id
  private_endpoint_subnet_id    = module.networking.private_endpoint_subnet_id
  private_dns_zone_id           = module.networking.private_dns_zone_ids["databricks"]
  log_analytics_workspace_id    = module.monitoring.log_analytics_workspace_id
  tags                          = local.tags
}

module "storage" {
  source = "./modules/storage"

  name                       = local.storage_account_name
  resource_group_name        = azurerm_resource_group.this.name
  location                   = var.location
  replication_type           = var.storage_replication_type
  key_vault_id               = module.key_vault.id
  cmk_key_id                 = module.key_vault.storage_cmk_versionless_id
  allowed_ip_ranges          = var.allowed_ip_ranges
  trusted_resource_ids       = [module.databricks.access_connector_id]
  private_endpoint_subnet_id = module.networking.private_endpoint_subnet_id
  private_dns_zone_ids = {
    dfs  = module.networking.private_dns_zone_ids["dfs"]
    blob = module.networking.private_dns_zone_ids["blob"]
  }
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id
  tags                       = local.tags
}

# --- RBAC: identities, not keys -------------------------------------------------------------

# Unity Catalog reads and writes the lake through the access connector's managed identity.
resource "azurerm_role_assignment" "access_connector_storage" {
  scope                = module.storage.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.databricks.access_connector_principal_id
}

# Optional direct, read-only lake access for the engineers' Entra group (e.g. Storage Explorer).
resource "azurerm_role_assignment" "engineers_storage_reader" {
  count = var.data_engineers_entra_group_object_id == null ? 0 : 1

  scope                = module.storage.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = var.data_engineers_entra_group_object_id
}

module "unity_catalog" {
  source = "./modules/unity_catalog"

  name_prefix          = local.name_prefix
  environment          = var.environment
  catalog_name         = "${var.environment}_lakehouse"
  access_connector_id  = module.databricks.access_connector_id
  container_urls       = module.storage.container_urls
  data_engineers_group = var.data_engineers_group
  analysts_group       = var.analysts_group

  # The managed identity must hold its storage role before UC validates the credential.
  depends_on = [azurerm_role_assignment.access_connector_storage]
}
