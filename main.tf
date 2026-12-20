variable "ecr_principal_arn" {
  description = "ARN of the existing IAM user or role allowed to push and pull images."
  type        = string
  nullable    = false
}

module "s3_backend" {
  source = "./modules/s3-backend"

  bucket_name = var.state_bucket_name
  table_name  = "lesson-7-locks"
}

module "vpc" {
  source = "./modules/vpc"

  name       = "lesson-7-vpc"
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

  name          = "lesson-7-ecr"
  principal_arn = var.ecr_principal_arn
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

module "eks" {
  source             = "./modules/eks"
  name               = "lesson-7"
  private_subnets    = module.vpc.private_subnet_ids
  admin              = var.cluster_admin_arn
  public_cidrs       = var.public_api_cidrs
  nodes              = var.nodes
  kubernetes_version = var.kubernetes_version
  depends_on         = [module.vpc]
}

output "bucket_name" { value = module.s3_backend.bucket_name }
output "repository_url" { value = module.ecr.repository_url }
output "cluster_name" { value = module.eks.name }
output "vpc_id" { value = module.vpc.vpc_id }
output "controller_role" { value = module.eks.controller_role }

variable "state_bucket_name" {
  type     = string
  nullable = false
  validation {
    condition     = can(regex("^neoversity-lesson-7-[a-z0-9]{12,32}$", var.state_bucket_name))
    error_message = "Use neoversity-lesson-7- followed by 12 to 32 lowercase letters or digits."
  }
}
output "nat_gateway_id" { value = module.vpc.nat_gateway_id }
