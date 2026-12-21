terraform {
  backend "s3" {
    region         = "us-west-2"
    key            = "final-project/infrastructure/terraform.tfstate"
    dynamodb_table = "final-project-locks"
    encrypt        = true
  }
}
