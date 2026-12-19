variable "ecr_principal_arn" {
  description = "ARN of the existing IAM user or role allowed to push and pull images."
  type        = string
  nullable    = false
}

module "s3_backend" {
  source = "./modules/s3-backend"

  bucket_prefix = "vademandr-neoversity-lesson5-"
  table_name    = "terraform-locks"
}

module "vpc" {
  source = "./modules/vpc"

  name       = "lesson-5-vpc"
  cidr_block = "10.0.0.0/16"
  subnets = {
    us-west-2a = { public = "10.0.1.0/24", private = "10.0.4.0/24" }
    us-west-2b = { public = "10.0.2.0/24", private = "10.0.5.0/24" }
    us-west-2c = { public = "10.0.3.0/24", private = "10.0.6.0/24" }
  }
  nat_gateway_az = "us-west-2a"
}

module "ecr" {
  source = "./modules/ecr"

  name          = "lesson-5-ecr"
  principal_arn = var.ecr_principal_arn
}
