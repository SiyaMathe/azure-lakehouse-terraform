# Create once (outside this stack): a storage account + "tfstate" container for state.
resource_group_name  = "rg-tfstate"
storage_account_name = "sttfstatexxxx"
container_name       = "tfstate"
key                  = "lakehouse/prod.tfstate"
use_azuread_auth     = true
