output "id" {
  description = "Storage account resource ID."
  value       = azurerm_storage_account.this.id
}

output "name" {
  description = "Storage account name."
  value       = azurerm_storage_account.this.name
}

output "container_urls" {
  description = "abfss:// URL per container, for Unity Catalog external locations."
  value = {
    for c in var.containers :
    c => "abfss://${c}@${azurerm_storage_account.this.name}.dfs.core.windows.net/"
  }
}
