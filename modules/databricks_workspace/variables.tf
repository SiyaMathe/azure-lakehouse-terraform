variable "name_prefix" {
  description = "Naming prefix."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group name."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "public_network_access_enabled" {
  description = "Allow the workspace UI/API over the internet. When false, a front-end Private Link endpoint is created."
  type        = bool
  default     = false
}

variable "private_endpoint_subnet_id" {
  description = "Subnet for the front-end private endpoint (used when public access is off)."
  type        = string
}

variable "private_dns_zone_id" {
  description = "privatelink.azuredatabricks.net zone ID."
  type        = string
}

variable "virtual_network_id" {
  description = "VNet for injection."
  type        = string
}

variable "host_subnet_name" {
  description = "Databricks host subnet name."
  type        = string
}

variable "container_subnet_name" {
  description = "Databricks container subnet name."
  type        = string
}

variable "host_nsg_association_id" {
  description = "NSG association ID for the host subnet."
  type        = string
}

variable "container_nsg_association_id" {
  description = "NSG association ID for the container subnet."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace for audit logs."
  type        = string
}

variable "diagnostic_log_categories" {
  description = "Databricks diagnostic log categories to send to Log Analytics."
  type        = list(string)
  default     = ["accounts", "clusters", "jobs", "notebook", "secrets", "unityCatalog", "workspace"]
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
