variable "name_prefix" {
  description = "Naming prefix."
  type        = string
}

variable "environment" {
  description = "Environment name."
  type        = string
}

variable "catalog_name" {
  description = "Unity Catalog catalog name, e.g. dev_lakehouse."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{2,62}$", var.catalog_name))
    error_message = "Catalog names are lowercase letters, digits and underscores."
  }
}

variable "access_connector_id" {
  description = "Databricks access connector resource ID."
  type        = string
}

variable "container_urls" {
  description = "abfss:// URL per container; must include bronze, silver, gold and unity-catalog."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["bronze", "silver", "gold", "unity-catalog"] : contains(keys(var.container_urls), k)])
    error_message = "container_urls must contain bronze, silver, gold and unity-catalog."
  }
}

variable "data_engineers_group" {
  description = "Account-level group (synced from Entra ID) for data engineers."
  type        = string
}

variable "analysts_group" {
  description = "Account-level group (synced from Entra ID) for analysts."
  type        = string
}
