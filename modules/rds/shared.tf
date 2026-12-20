terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}

locals {
  postgres       = var.engine == "postgres"
  engine         = var.use_aurora ? (local.postgres ? "aurora-postgresql" : "aurora-mysql") : var.engine
  port           = local.postgres ? 5432 : 3306
  instance_class = coalesce(var.instance_class, var.use_aurora ? "db.r6g.large" : "db.t4g.micro")
  parameters = merge({ max_connections = "100" }, local.postgres ? {
    log_statement = "ddl"
    work_mem      = "4096"
    } : {
    slow_query_log  = "1"
    long_query_time = "2"
  })
}

data "aws_rds_engine_version" "selected" {
  engine       = local.engine
  version      = var.engine_version
  default_only = var.engine_version == null
}

resource "aws_db_subnet_group" "this" {
  name       = var.name
  subnet_ids = var.subnet_ids
}

resource "aws_security_group" "this" {
  name_prefix = "${var.name}-db-"
  description = "Private database access"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "client" {
  count                        = var.client_security_group_id == null ? 0 : 1
  security_group_id            = aws_security_group.this.id
  referenced_security_group_id = var.client_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
}

resource "aws_db_parameter_group" "this" {
  name_prefix = "${var.name}-"
  family      = data.aws_rds_engine_version.selected.parameter_group_family

  dynamic "parameter" {
    for_each = local.parameters
    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = parameter.key == "max_connections" ? "pending-reboot" : "immediate"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}
