variable "name" {
  type = string
}

variable "principal_arn" {
  description = "Single IAM user or role ARN. Account roots and wildcard principals are forbidden."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:(user|role)/([A-Za-z0-9+=,.@_-]+/)*[A-Za-z0-9+=,.@_-]+$", var.principal_arn))
    error_message = "Provide an explicit IAM user or role ARN, including the account ID."
  }
}
