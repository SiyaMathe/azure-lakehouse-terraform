locals {
  location_short = lookup(var.location_short_names, var.location, substr(replace(var.location, " ", ""), 0, 4))
  name_prefix    = "${var.project}-${var.environment}-${local.location_short}"

  # Globally unique names without hyphens (storage) or with a 24-char limit (Key Vault).
  name_compact = lower(replace("${var.project}${var.environment}${local.location_short}", "-", ""))
  unique       = substr(sha1("${var.subscription_id_for_naming}${local.name_prefix}"), 0, 4)

  storage_account_name = substr("st${local.name_compact}${local.unique}", 0, 24)
  key_vault_name       = substr("kv-${local.name_prefix}-${local.unique}", 0, 24)

  tags = merge(var.tags, {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
    repository  = "github.com/SiyaMathe/azure-lakehouse-terraform"
  })
}
