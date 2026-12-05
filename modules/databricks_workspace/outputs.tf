output "workspace_resource_id" {
  description = "Azure resource ID of the workspace."
  value       = azurerm_databricks_workspace.this.id
}

output "workspace_url" {
  description = "Workspace URL (https://...)."
  value       = "https://${azurerm_databricks_workspace.this.workspace_url}"
}

output "access_connector_id" {
  description = "Access connector resource ID for the Unity Catalog storage credential."
  value       = azurerm_databricks_access_connector.unity_catalog.id
}

output "access_connector_principal_id" {
  description = "Managed identity principal ID of the access connector."
  value       = azurerm_databricks_access_connector.unity_catalog.identity[0].principal_id
}
