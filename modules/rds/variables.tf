variable "use_aurora" {
  type     = bool
  default  = false
  nullable = false
}
variable "engine" {
  type     = string
  default  = "postgres"
  nullable = false
  validation {
    condition     = contains(["postgres", "mysql"], var.engine)
    error_message = "Choose postgres or mysql."
  }
}
variable "engine_version" {
  type    = string
  default = null
}
variable "instance_class" {
  type    = string
  default = null
}
variable "multi_az" {
  type     = bool
  default  = false
  nullable = false
}
variable "client_security_group_id" {
  type    = string
  default = null
}
variable "deletion_protection" {
  type     = bool
  default  = false
  nullable = false
}
variable "final_snapshot_identifier" {
  type    = string
  default = null
}
variable "name" {
  type     = string
  nullable = false
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,46}[a-z0-9]$", var.name)) && !strcontains(var.name, "--")
    error_message = "Use 2-48 lowercase letters, digits or single internal hyphens, beginning with a letter."
  }
}
variable "vpc_id" {
  type     = string
  nullable = false
}
variable "subnet_ids" {
  type     = list(string)
  nullable = false
  validation {
    condition     = length(distinct(var.subnet_ids)) >= 2
    error_message = "Supply at least two distinct private subnets in different availability zones."
  }
}


variable "backup_retention_period" {
  type     = number
  default  = 7
  nullable = false
  validation {
    condition     = var.backup_retention_period >= 1 && var.backup_retention_period <= 35 && floor(var.backup_retention_period) == var.backup_retention_period
    error_message = "Backup retention must be an integer from 1 to 35 days."
  }
}
