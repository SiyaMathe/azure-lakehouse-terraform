provider "azurerm" {
  subscription_id     = var.subscription_id # null -> ARM_SUBSCRIPTION_ID
  storage_use_azuread = true                # storage has shared keys disabled

  features {
    key_vault {
      purge_soft_delete_on_destroy = false # purge protection is on; never purge from code
    }
    resource_group {
      prevent_deletion_if_contains_resources = true
    }
  }
}

# Workspace-level provider, authenticated with the same Azure identity as azurerm.
provider "databricks" {
  host                        = module.databricks.workspace_url
  azure_workspace_resource_id = module.databricks.workspace_resource_id
}
