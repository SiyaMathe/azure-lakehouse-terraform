variable "name_prefix" {
  description = "Naming prefix, e.g. lakehouse-dev-san."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the network resources."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "address_space" {
  description = "VNet address space."
  type        = string

  validation {
    condition     = can(cidrhost(var.address_space, 0))
    error_message = "address_space must be a valid CIDR block."
  }
}

variable "databricks_host_subnet_cidr" {
  description = "CIDR for the Databricks host subnet (/26 or larger)."
  type        = string

  validation {
    condition     = can(cidrhost(var.databricks_host_subnet_cidr, 0)) && tonumber(split("/", var.databricks_host_subnet_cidr)[1]) <= 26
    error_message = "Databricks subnets must be valid CIDRs of /26 or larger."
  }
}

variable "databricks_container_subnet_cidr" {
  description = "CIDR for the Databricks container subnet (/26 or larger)."
  type        = string

  validation {
    condition     = can(cidrhost(var.databricks_container_subnet_cidr, 0)) && tonumber(split("/", var.databricks_container_subnet_cidr)[1]) <= 26
    error_message = "Databricks subnets must be valid CIDRs of /26 or larger."
  }
}

variable "private_endpoint_subnet_cidr" {
  description = "CIDR for the private endpoint subnet."
  type        = string
}

variable "zones" {
  description = "Availability zones for the NAT public IP."
  type        = list(string)
  default     = ["1"]
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default     = {}
}
