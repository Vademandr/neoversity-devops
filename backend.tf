terraform {
  backend "s3" {
    # Supply the generated bucket name via -backend-config during migration.
    region         = "us-west-2"
    key            = "lesson-5/terraform.tfstate"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}
