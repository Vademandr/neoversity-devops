terraform {
  backend "s3" {
    region         = "us-west-2"
    key            = "final-project/platform/terraform.tfstate"
    dynamodb_table = "final-project-locks"
    encrypt        = true
  }
}
