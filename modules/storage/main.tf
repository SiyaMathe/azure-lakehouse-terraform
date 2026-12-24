# ADLS Gen2 lakehouse storage: hierarchical namespace, Entra ID-only access (no shared keys),
# CMK encryption, private endpoints, and one container per Medallion layer.

resource "azurerm_user_assigned_identity" "cmk" {
  name                = "id-${var.name}-cmk"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

# The storage identity may only wrap/unwrap with the key, nothing else.
resource "azurerm_role_assignment" "cmk_crypto_user" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.cmk.principal_id
}

resource "azurerm_storage_account" "this" {
  #checkov:skip=CKV_AZURE_33:No queues are used, and queue_properties needs shared keys, which are disabled.
  name                              = var.name
  resource_group_name               = var.resource_group_name
  location                          = var.location
  account_kind                      = "StorageV2"
  account_tier                      = "Standard"
  account_replication_type          = var.replication_type
  is_hns_enabled                    = true
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  shared_access_key_enabled         = false
  default_to_oauth_authentication   = true
  allow_nested_items_to_be_public   = false
  public_network_access_enabled     = length(var.allowed_ip_ranges) > 0
  infrastructure_encryption_enabled = true
  cross_tenant_replication_enabled  = false
  local_user_enabled                = false
  sftp_enabled                      = false
  tags                              = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.cmk.id]
  }

  customer_managed_key {
    key_vault_key_id          = var.cmk_key_id
    user_assigned_identity_id = azurerm_user_assigned_identity.cmk.id
  }

  blob_properties {
    delete_retention_policy {
      days = var.soft_delete_days
    }
    container_delete_retention_policy {
      days = var.soft_delete_days
    }
  }

  sas_policy {
    expiration_period = "01.00:00:00"
    expiration_action = "Log"
  }

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices", "Logging", "Metrics"]
    ip_rules       = var.allowed_ip_ranges

    # Resource-instance rules: let the Unity Catalog access connector through the firewall.
    dynamic "private_link_access" {
      for_each = var.trusted_resource_ids
      content {
        endpoint_resource_id = private_link_access.value
      }
    }
  }

  # The lake is the one resource here that can't be rebuilt from code. Terraform refuses any
  # plan that destroys or replaces it; remove this block deliberately to tear it down.
  lifecycle {
    prevent_destroy = true
  }

  depends_on = [azurerm_role_assignment.cmk_crypto_user]
}

# With HNS enabled, each container is an ADLS Gen2 filesystem. storage_account_id makes the
# provider use the management plane, so no data-plane network access is needed to create them.
resource "azurerm_storage_container" "layers" {
  #checkov:skip=CKV2_AZURE_21:Blob read/write/delete logs go to Log Analytics via azurerm_monitor_diagnostic_setting.blob.
  for_each = toset(var.containers)

  name                  = each.value
  storage_account_id    = azurerm_storage_account.this.id
  container_access_type = "private"
}

resource "azurerm_private_endpoint" "this" {
  for_each = var.private_dns_zone_ids

  name                = "pe-${var.name}-${each.key}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-${var.name}-${each.key}"
    private_connection_resource_id = azurerm_storage_account.this.id
    subresource_names              = [each.key]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = each.key
    private_dns_zone_ids = [each.value]
  }
}

resource "azurerm_monitor_diagnostic_setting" "blob" {
  name                       = "diag-blob-to-log-analytics"
  target_resource_id         = "${azurerm_storage_account.this.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "StorageRead"
  }
  enabled_log {
    category = "StorageWrite"
  }
  enabled_log {
    category = "StorageDelete"
  }

  enabled_metric {
    category = "Transaction"
  }
}
