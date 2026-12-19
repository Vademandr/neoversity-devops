variable "bucket_prefix" {
  type        = string
  description = "Prefix for the globally unique state bucket name."
}

variable "table_name" {
  type        = string
  description = "Name of the DynamoDB state lock table."
}
