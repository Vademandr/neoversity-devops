module "vpc" {
  source = "./modules/vpc"

  name       = "lesson-db-module-vpc"
  cidr_block = "10.0.0.0/16"
  subnets = {
    us-west-2a = { public = "10.0.1.0/24", private = "10.0.4.0/24" }
    us-west-2b = { public = "10.0.2.0/24", private = "10.0.5.0/24" }
    us-west-2c = { public = "10.0.3.0/24", private = "10.0.6.0/24" }
  }
  nat_gateway_az = null
}

module "rds" {
  source = "./modules/rds"

  name                      = "lesson-db-module"
  vpc_id                    = module.vpc.vpc_id
  subnet_ids                = module.vpc.private_subnet_ids
  use_aurora                = var.use_aurora
  engine                    = var.engine
  engine_version            = var.engine_version
  instance_class            = var.instance_class
  multi_az                  = var.multi_az
  client_security_group_id  = var.client_security_group_id
  backup_retention_period   = var.backup_retention_period
  deletion_protection       = var.deletion_protection
  final_snapshot_identifier = var.final_snapshot_identifier
}
