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

variable "cluster_admin_arn" {
  type     = string
  nullable = false
  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:(user|role)/[A-Za-z0-9+=,.@_/-]+$", var.cluster_admin_arn))
    error_message = "Use an explicit IAM user or role, never root or a session."
  }
}
variable "public_api_cidrs" {
  type    = list(string)
  default = []
  validation {
    condition     = alltrue([for c in var.public_api_cidrs : can(cidrnetmask(c)) && endswith(c, "/32")])
    error_message = "Only individual IPv4 addresses with /32 are allowed."
  }
}
variable "nodes" {
  type    = object({ instance_type = string, min = number, desired = number, max = number })
  default = { instance_type = "m7i-flex.large", min = 2, desired = 2, max = 2 }
  validation {
    condition     = var.nodes.min >= 1 && var.nodes.min <= var.nodes.desired && var.nodes.desired <= var.nodes.max
    error_message = "Require 1 <= min <= desired <= max."
  }
}
variable "kubernetes_version" {
  type    = string
  default = "1.36"
}
