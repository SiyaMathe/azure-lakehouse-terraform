output "resource_group_name" {
  description = "Resource group."
  value       = azurerm_resource_group.this.name
}

output "storage_account_name" {
  description = "ADLS Gen2 account."
  value       = module.storage.name
}

output "databricks_workspace_url" {
  description = "Workspace URL."
  value       = module.databricks.workspace_url
}

output "unity_catalog" {
  description = "Catalog, schemas and external locations."
  value = {
    catalog            = module.unity_catalog.catalog_name
    schemas            = module.unity_catalog.schema_names
    external_locations = module.unity_catalog.external_location_urls
  }
}
