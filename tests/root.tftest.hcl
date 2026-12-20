mock_provider "aws" {
  mock_data "aws_rds_engine_version" {
    defaults = {
      version                = "16.6"
      parameter_group_family = "postgres16"
    }
  }
}

run "default_network" {
  command = plan
  assert {
    condition     = output.port == 5432 && output.nat_gateway_id == null && length(module.vpc.private_subnet_ids) == 3
    error_message = "Expected PostgreSQL in a VPC with three private subnets and no NAT gateway."
  }
}

run "aurora_network" {
  command = plan
  variables {
    use_aurora = true
    engine     = "mysql"
    multi_az   = true
  }
  assert {
    condition     = output.port == 3306 && output.nat_gateway_id == null
    error_message = "Aurora MySQL must use port 3306 without a NAT gateway."
  }
}
