environment                      = "prod"
location                         = "southafricanorth"
subscription_id_for_naming       = "00000000-0000-0000-0000-000000000000" # your subscription ID
vnet_address_space               = "10.20.0.0/22"
storage_replication_type         = "GZRS"
log_retention_days               = 90
databricks_public_network_access = false
allowed_ip_ranges                = []
tags                             = { cost_center = "data-platform", criticality = "high" }
