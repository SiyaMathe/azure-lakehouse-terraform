environment                      = "dev"
location                         = "southafricanorth"
subscription_id_for_naming       = "00000000-0000-0000-0000-000000000000" # your subscription ID
vnet_address_space               = "10.10.0.0/22"
storage_replication_type         = "ZRS"
log_retention_days               = 30
databricks_public_network_access = true
allowed_ip_ranges                = [] # add your CI runner / workstation IP to create keys and containers
tags                             = { cost_center = "data-platform" }
