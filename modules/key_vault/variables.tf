variable "name" {
  description = "Key Vault name (3-24 characters, globally unique)."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{1,22}[a-zA-Z0-9]$", var.name))
    error_message = "Key Vault names are 3-24 alphanumerics or hyphens, starting with a letter."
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

variable "tenant_id" {
  description = "Entra ID tenant ID."
  type        = string
}

variable "admin_object_ids" {
  description = "Object IDs granted Key Vault Administrator (include the Terraform identity)."
  type        = list(string)
}

variable "allowed_ip_ranges" {
  description = "Public IPs/CIDRs allowed through the firewall (e.g. the CI runner). Empty disables public access."
  type        = list(string)
  default     = []
}

variable "private_endpoint_subnet_id" {
  description = "Subnet for the private endpoint."
  type        = string
}

variable "private_dns_zone_id" {
  description = "privatelink.vaultcore.azure.net zone ID."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace for audit logs."
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
