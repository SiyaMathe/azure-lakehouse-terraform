output "id" {
  description = "Key Vault resource ID."
  value       = azurerm_key_vault.this.id
}

output "storage_cmk_versionless_id" {
  description = "Versionless key ID, so storage picks up rotated versions automatically."
  value       = azurerm_key_vault_key.storage_cmk.versionless_id
}
