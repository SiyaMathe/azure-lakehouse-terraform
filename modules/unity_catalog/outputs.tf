output "catalog_name" {
  description = "Catalog name."
  value       = databricks_catalog.lakehouse.name
}

output "schema_names" {
  description = "Fully qualified schema names."
  value       = [for s in databricks_schema.layers : s.id]
}

output "external_location_urls" {
  description = "External location URLs keyed by container."
  value       = { for k, el in databricks_external_location.this : k => el.url }
}
