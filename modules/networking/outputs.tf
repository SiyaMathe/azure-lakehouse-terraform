output "vnet_id" {
  description = "VNet resource ID."
  value       = azurerm_virtual_network.this.id
}

output "databricks_host_subnet_name" {
  description = "Host subnet name for Databricks custom_parameters."
  value       = azurerm_subnet.databricks["host"].name
}

output "databricks_container_subnet_name" {
  description = "Container subnet name for Databricks custom_parameters."
  value       = azurerm_subnet.databricks["container"].name
}

output "databricks_host_nsg_association_id" {
  description = "NSG association ID of the host subnet."
  value       = azurerm_subnet_network_security_group_association.databricks["host"].id
}

output "databricks_container_nsg_association_id" {
  description = "NSG association ID of the container subnet."
  value       = azurerm_subnet_network_security_group_association.databricks["container"].id
}

output "private_endpoint_subnet_id" {
  description = "Subnet ID for private endpoints."
  value       = azurerm_subnet.private_endpoints.id
}

output "private_dns_zone_ids" {
  description = "Private DNS zone IDs keyed by dfs, blob, vault and databricks."
  value       = { for k, z in azurerm_private_dns_zone.this : k => z.id }
}
