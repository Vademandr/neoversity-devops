locals {
  name = "neoversity-final-project"
}

module "vpc" {
  source = "./modules/vpc"

  name       = "${local.name}-vpc"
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

  name          = "${local.name}-ecr"
  principal_arn = module.eks.builder_role
}

module "eks" {
  source             = "./modules/eks"
  name               = local.name
  private_subnets    = module.vpc.private_subnet_ids
  admin              = var.cluster_admin_arn
  public_cidrs       = var.public_api_cidrs
  nodes              = var.nodes
  kubernetes_version = var.kubernetes_version
  depends_on         = [module.vpc]
}

module "rds" {
  source = "./modules/rds"

  name                      = local.name
  vpc_id                    = module.vpc.vpc_id
  subnet_ids                = module.vpc.private_subnet_ids
  use_aurora                = var.use_aurora
  engine                    = var.engine
  engine_version            = var.engine_version
  instance_class            = var.instance_class
  multi_az                  = var.multi_az
  backup_retention_period   = var.backup_retention_period
  deletion_protection       = var.deletion_protection
  final_snapshot_identifier = var.final_snapshot_identifier
}

# Managed nodes share the EKS cluster security group. Its ID is unknown at plan time.
resource "aws_vpc_security_group_ingress_rule" "eks_database" {
  security_group_id            = module.rds.security_group_id
  referenced_security_group_id = module.eks.cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = module.rds.port
  to_port                      = module.rds.port
  description                  = "Database access from the EKS managed nodes"
}
