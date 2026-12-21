mock_provider "aws" {
  mock_data "aws_rds_engine_version" {
    defaults = {
      version                = "16.6"
      parameter_group_family = "postgres16"
    }
  }
}

variables {
  cluster_admin_arn = "arn:aws:iam::123456789012:role/test-admin"
}

run "default_network" {
  command = plan
  assert {
    condition     = output.port == 5432 && length(module.vpc.private_subnet_ids) == 3 && output.cluster_name == "neoversity-final-project"
    error_message = "Expected PostgreSQL, three private subnets and the final EKS cluster."
  }
}

run "eks_database_access" {
  override_module {
    target          = module.eks
    override_during = plan
    outputs = {
      name                      = "neoversity-final-project"
      builder_role              = "arn:aws:iam::123456789012:role/test-builder"
      cluster_security_group_id = "sg-12345678"
    }
  }
  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.eks_database.referenced_security_group_id == "sg-12345678" &&
      aws_vpc_security_group_ingress_rule.eks_database.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.eks_database.from_port == 5432 &&
      aws_vpc_security_group_ingress_rule.eks_database.to_port == 5432 &&
      aws_vpc_security_group_ingress_rule.eks_database.cidr_ipv4 == null
    )
    error_message = "Allow only the EKS security group on the PostgreSQL port."
  }
  command = plan
}

run "aurora_network" {
  command = plan
  variables {
    use_aurora = true
    engine     = "mysql"
    multi_az   = true
  }
  assert {
    condition     = output.port == 3306
    error_message = "Aurora MySQL must use port 3306."
  }
}

run "reject_public_range" {
  command = plan
  variables {
    public_api_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.public_api_cidrs]
}

run "reject_root_admin" {
  command = plan
  variables {
    cluster_admin_arn = "arn:aws:iam::123456789012:root"
  }
  expect_failures = [var.cluster_admin_arn]
}
