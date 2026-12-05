variable "name" {
  description = "Storage account name (3-24 lowercase letters and digits, globally unique)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.name))
    error_message = "Storage account names are 3-24 lowercase letters and digits."
  }
}

variable "resource_group_name" {
  description = "Resource group name."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "replication_type" {
  description = "LRS, ZRS, GRS, RAGRS, GZRS or RAGZRS."
  type        = string
  default     = "GZRS"

  validation {
    condition     = contains(["LRS", "ZRS", "GRS", "RAGRS", "GZRS", "RAGZRS"], var.replication_type)
    error_message = "replication_type must be one of LRS, ZRS, GRS, RAGRS, GZRS, RAGZRS."
  }
}

variable "containers" {
  description = "Containers (filesystems) to create, one per lakehouse layer."
  type        = list(string)
  default     = ["bronze", "silver", "gold", "unity-catalog"]
}

variable "soft_delete_days" {
  description = "Soft-delete retention for blobs and containers."
  type        = number
  default     = 14

  validation {
    condition     = var.soft_delete_days >= 7 && var.soft_delete_days <= 365
    error_message = "soft_delete_days must be between 7 and 365."
  }
}

variable "key_vault_id" {
  description = "Key Vault holding the CMK."
  type        = string
}

variable "cmk_key_id" {
  description = "Versionless Key Vault key ID used for encryption."
  type        = string
}

variable "allowed_ip_ranges" {
  description = "Public IPs/CIDRs allowed through the firewall. Empty disables public access."
  type        = list(string)
  default     = []
}

variable "trusted_resource_ids" {
  description = "Resource IDs (e.g. Databricks access connectors) allowed via resource-instance rules."
  type        = list(string)
  default     = []
}

variable "private_endpoint_subnet_id" {
  description = "Subnet for private endpoints."
  type        = string
}

variable "private_dns_zone_ids" {
  description = "Private DNS zone IDs keyed by sub-resource (dfs, blob)."
  type        = map(string)
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace for storage logs."
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
