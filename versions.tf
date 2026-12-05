terraform {
  required_version = ">= 1.8.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.70"
    }
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.100"
    }
  }

  # Remote state in Azure Storage with Entra ID auth. Values come from
  # environments/<env>.backend.hcl:  terraform init -backend-config=environments/dev.backend.hcl
  backend "azurerm" {}
}
