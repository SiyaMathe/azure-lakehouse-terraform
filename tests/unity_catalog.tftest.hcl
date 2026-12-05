mock_provider "databricks" {}

variables {
  name_prefix          = "lakehouse-dev-san"
  environment          = "dev"
  catalog_name         = "dev_lakehouse"
  access_connector_id  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.Databricks/accessConnectors/dbac-test"
  data_engineers_group = "data-engineers"
  analysts_group       = "data-analysts"
  container_urls = {
    bronze          = "abfss://bronze@sttest.dfs.core.windows.net/"
    silver          = "abfss://silver@sttest.dfs.core.windows.net/"
    gold            = "abfss://gold@sttest.dfs.core.windows.net/"
    "unity-catalog" = "abfss://unity-catalog@sttest.dfs.core.windows.net/"
  }
}

run "catalog_schemas_and_least_privilege_grants" {
  command = plan
  module {
    source = "./modules/unity_catalog"
  }

  assert {
    condition     = length(databricks_external_location.this) == 4
    error_message = "One external location per container."
  }
  assert {
    condition     = databricks_catalog.lakehouse.storage_root == "abfss://unity-catalog@sttest.dfs.core.windows.net/"
    error_message = "Managed tables must live in the unity-catalog container."
  }
  assert {
    condition     = toset(keys(databricks_schema.layers)) == toset(["bronze", "silver", "gold"])
    error_message = "Bronze, silver and gold schemas are required."
  }
  assert {
    condition     = length(databricks_grants.schemas["gold"].grant) == 2
    error_message = "Gold is shared with engineers and analysts."
  }
  assert {
    condition     = length(databricks_grants.schemas["bronze"].grant) == 1 && length(databricks_grants.schemas["silver"].grant) == 1
    error_message = "Analysts must not be granted bronze or silver."
  }
}

run "rejects_missing_layer_container" {
  command = plan
  module {
    source = "./modules/unity_catalog"
  }
  variables {
    container_urls = {
      bronze = "abfss://bronze@sttest.dfs.core.windows.net/"
    }
  }
  expect_failures = [var.container_urls]
}
