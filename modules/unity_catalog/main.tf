# Unity Catalog objects on top of the Azure resources: one storage credential (the access
# connector's managed identity), an external location per container, a catalog per environment
# with Bronze/Silver/Gold schemas, and least-privilege grants to account-level groups.
#
# Assumes the workspace is attached to the regional Unity Catalog metastore (the default for
# new Azure Databricks workspaces).

locals {
  layers = ["bronze", "silver", "gold"]
}

resource "databricks_storage_credential" "lakehouse" {
  name    = "sc-${var.name_prefix}"
  comment = "Managed identity of the Databricks access connector. Managed by Terraform."

  azure_managed_identity {
    access_connector_id = var.access_connector_id
  }
}

resource "databricks_external_location" "this" {
  for_each = var.container_urls

  name            = "el-${var.name_prefix}-${each.key}"
  url             = each.value
  credential_name = databricks_storage_credential.lakehouse.name
  comment         = "${each.key} container. Managed by Terraform."
}

resource "databricks_catalog" "lakehouse" {
  name         = var.catalog_name
  storage_root = databricks_external_location.this["unity-catalog"].url
  comment      = "Lakehouse catalog for ${var.environment}. Managed by Terraform."

  properties = {
    environment = var.environment
  }
}

resource "databricks_schema" "layers" {
  for_each = toset(local.layers)

  catalog_name = databricks_catalog.lakehouse.name
  name         = each.value
  storage_root = databricks_external_location.this[each.value].url
  comment      = "${title(each.value)} layer. Managed by Terraform."
}

# Engineers build every layer; analysts only use the catalog and read Gold.
resource "databricks_grants" "catalog" {
  catalog = databricks_catalog.lakehouse.name

  grant {
    principal  = var.data_engineers_group
    privileges = ["USE_CATALOG", "CREATE_SCHEMA"]
  }
  grant {
    principal  = var.analysts_group
    privileges = ["USE_CATALOG"]
  }
}

resource "databricks_grants" "schemas" {
  for_each = databricks_schema.layers

  schema = each.value.id

  grant {
    principal  = var.data_engineers_group
    privileges = ["USE_SCHEMA", "CREATE_TABLE", "MODIFY", "SELECT"]
  }

  dynamic "grant" {
    for_each = each.key == "gold" ? [1] : []
    content {
      principal  = var.analysts_group
      privileges = ["USE_SCHEMA", "SELECT"]
    }
  }
}

resource "databricks_grants" "external_locations" {
  for_each = databricks_external_location.this

  external_location = each.value.id

  grant {
    principal  = var.data_engineers_group
    privileges = ["READ_FILES", "WRITE_FILES"]
  }
}
