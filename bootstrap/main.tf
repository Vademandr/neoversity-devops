module "s3_backend" {
  source = "../modules/s3-backend"

  bucket_name = var.state_bucket_name
  table_name  = "lesson-db-module-locks"
}
output "bucket_name" { value = module.s3_backend.bucket_name }
variable "state_bucket_name" {
  type     = string
  nullable = false
  validation {
    condition     = can(regex("^neoversity-lesson-db-module-[a-z0-9]{12,32}$", var.state_bucket_name))
    error_message = "Use neoversity-lesson-db-module- followed by 12 to 32 lowercase letters or digits."
  }
}
