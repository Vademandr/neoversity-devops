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


variable "backup_retention_period" {
  type     = number
  default  = 7
  nullable = false
  validation {
    condition     = var.backup_retention_period >= 1 && var.backup_retention_period <= 35 && floor(var.backup_retention_period) == var.backup_retention_period
    error_message = "Backup retention must be an integer from 1 to 35 days."
  }
}
