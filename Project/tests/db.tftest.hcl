mock_provider "aws" {
  mock_data "aws_rds_engine_version" {
    defaults = {
      version                = "16.6"
      parameter_group_family = "postgres16"
    }
  }
}

variables {
  name       = "test-db"
  vpc_id     = "vpc-12345678"
  subnet_ids = ["subnet-12345678", "subnet-23456789"]
}

run "postgres" {
  command = plan
  module { source = "./modules/rds" }
  assert {
    condition     = length(aws_db_instance.this) == 1 && aws_db_instance.this[0].db_name == "django" && length(aws_rds_cluster.this) == 0 && length(aws_rds_cluster_instance.writer) == 0 && aws_db_instance.this[0].engine == "postgres" && output.port == 5432
    error_message = "Expected only a PostgreSQL instance."
  }
  assert {
    condition     = !aws_db_instance.this[0].publicly_accessible && aws_db_instance.this[0].storage_encrypted && aws_db_instance.this[0].manage_master_user_password && length(aws_vpc_security_group_ingress_rule.client) == 0
    error_message = "Database must be private, encrypted and use a managed password."
  }
  assert {
    condition     = toset([for p in aws_db_parameter_group.this.parameter : p.name]) == toset(["max_connections", "work_mem", "log_statement"])
    error_message = "Missing PostgreSQL parameters."
  }
}

run "mysql" {
  command = plan
  module { source = "./modules/rds" }
  variables {
    engine                   = "mysql"
    engine_version           = "8.4.4"
    instance_class           = "db.t4g.small"
    multi_az                 = true
    client_security_group_id = "sg-12345678"
  }
  override_data {
    target = data.aws_rds_engine_version.selected
    values = { parameter_group_family = "mysql8.4" }
  }
  assert {
    condition     = aws_db_instance.this[0].multi_az && aws_db_instance.this[0].instance_class == "db.t4g.small" && aws_db_instance.this[0].engine == "mysql" && aws_db_instance.this[0].engine_version == "8.4.4" && aws_vpc_security_group_ingress_rule.client[0].from_port == 3306
    error_message = "MySQL overrides or client port are incorrect."
  }
  assert {
    condition     = aws_db_parameter_group.this.family == "mysql8.4" && toset([for p in aws_db_parameter_group.this.parameter : p.name]) == toset(["max_connections", "slow_query_log", "long_query_time"])
    error_message = "Wrong MySQL parameter group."
  }
}

run "aurora_postgres" {
  command = plan
  module { source = "./modules/rds" }
  variables { use_aurora = true }
  override_data {
    target = data.aws_rds_engine_version.selected
    values = { parameter_group_family = "aurora-postgresql16" }
  }
  assert {
    condition     = length(aws_db_instance.this) == 0 && aws_rds_cluster.this[0].engine == "aurora-postgresql" && length(aws_rds_cluster_instance.writer) == 1 && length(aws_rds_cluster_instance.reader) == 0 && aws_db_parameter_group.this.family == "aurora-postgresql16"
    error_message = "Aurora needs one writer and no standalone instance."
  }
}

run "aurora_mysql" {
  command = plan
  module { source = "./modules/rds" }
  variables {
    use_aurora                = true
    engine                    = "mysql"
    multi_az                  = true
    deletion_protection       = true
    final_snapshot_identifier = "test-final"
  }
  override_data {
    target = data.aws_rds_engine_version.selected
    values = { parameter_group_family = "aurora-mysql8.0", version = "8.0.mysql_aurora.3.08.0" }
  }
  override_data {
    target = data.aws_subnet.cluster[0]
    values = { availability_zone = "us-west-2a" }
  }
  override_data {
    target = data.aws_subnet.cluster[1]
    values = { availability_zone = "us-west-2b" }
  }
  assert {
    condition     = aws_rds_cluster.this[0].engine == "aurora-mysql" && aws_rds_cluster_instance.reader[0].availability_zone != aws_rds_cluster_instance.writer[0].availability_zone && output.port == 3306 && aws_rds_cluster.this[0].deletion_protection && !aws_rds_cluster.this[0].skip_final_snapshot
    error_message = "Check Aurora MySQL zones, port and deletion settings."
  }
}

run "reject_unknown_engine" {
  command = plan
  module { source = "./modules/rds" }
  variables { engine = "oracle" }
  expect_failures = [var.engine]
}

run "reject_duplicate_subnets" {
  command = plan
  module { source = "./modules/rds" }
  variables { subnet_ids = ["subnet-12345678", "subnet-12345678"] }
  expect_failures = [var.subnet_ids]
}
