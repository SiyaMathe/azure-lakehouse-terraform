variable "subscription_id" {
  description = "Target subscription. Leave null to use ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "subscription_id_for_naming" {
  description = "Any stable string (usually the subscription ID) used to make global names unique."
  type        = string
}

variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "lakehouse"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,11}$", var.project))
    error_message = "project must be 3-12 lowercase letters/digits, starting with a letter."
  }
}

variable "environment" {
  description = "Deployment environment."
  type        = string

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be dev, test or prod."
  }
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "southafricanorth"
}

variable "location_short_names" {
  description = "Short codes used in resource names."
  type        = map(string)
  default = {
    southafricanorth = "san"
    southafricawest  = "saw"
    westeurope       = "weu"
    northeurope      = "neu"
    uksouth          = "uks"
  }
}

variable "vnet_address_space" {
  description = "VNet CIDR (/22 or larger). Split into two Databricks subnets and a private endpoint subnet."
  type        = string
  default     = "10.10.0.0/22"

  validation {
    condition     = can(cidrhost(var.vnet_address_space, 0)) && tonumber(split("/", var.vnet_address_space)[1]) <= 22
    error_message = "vnet_address_space must be a valid CIDR of /22 or larger."
  }
}

variable "storage_replication_type" {
  description = "Lake storage replication. Geo-zone-redundant by default; dev overrides to ZRS."
  type        = string
  default     = "GZRS"
}

variable "log_retention_days" {
  description = "Log Analytics retention."
  type        = number
  default     = 30
}

variable "databricks_public_network_access" {
  description = "Expose the workspace UI/API publicly. Private (front-end Private Link) by default; clusters are always private."
  type        = bool
  default     = false
}

variable "allowed_ip_ranges" {
  description = "Public IPs/CIDRs (e.g. CI runner egress) allowed through storage and Key Vault firewalls."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for ip in var.allowed_ip_ranges : can(cidrhost(strcontains(ip, "/") ? ip : "${ip}/32", 0))])
    error_message = "allowed_ip_ranges must contain IPv4 addresses or CIDRs."
  }
}

variable "platform_admin_object_ids" {
  description = "Extra Entra object IDs granted Key Vault Administrator."
  type        = list(string)
  default     = []
}

variable "data_engineers_entra_group_object_id" {
  description = "Entra group object ID given read-only lake access. Null to skip."
  type        = string
  default     = null
}

variable "data_engineers_group" {
  description = "Databricks account group name for data engineers."
  type        = string
  default     = "data-engineers"
}

variable "analysts_group" {
  description = "Databricks account group name for analysts."
  type        = string
  default     = "data-analysts"
}

variable "tags" {
  description = "Extra tags merged onto every resource."
  type        = map(string)
  default     = {}
}
