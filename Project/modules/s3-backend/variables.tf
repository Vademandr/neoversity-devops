variable "bucket_name" {
  type        = string
  description = "Exact globally unique state bucket name."
}

variable "table_name" {
  type        = string
  description = "Name of the DynamoDB state lock table."
}
