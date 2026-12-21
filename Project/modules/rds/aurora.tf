data "aws_subnet" "cluster" {
  count = var.use_aurora && var.multi_az ? length(var.subnet_ids) : 0
  id    = var.subnet_ids[count.index]
}

locals {
  zones = distinct(data.aws_subnet.cluster[*].availability_zone)
}

resource "aws_rds_cluster" "this" {
  count = var.use_aurora ? 1 : 0

  cluster_identifier          = var.name
  database_name               = local.postgres ? "django" : null
  engine                      = local.engine
  engine_version              = data.aws_rds_engine_version.selected.version
  storage_encrypted           = true
  master_username             = "dbadmin"
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.this.id]
  port                   = local.port

  backup_retention_period   = var.backup_retention_period
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.final_snapshot_identifier == null
  final_snapshot_identifier = var.final_snapshot_identifier
}

resource "aws_rds_cluster_instance" "writer" {
  count = var.use_aurora ? 1 : 0

  availability_zone       = var.multi_az ? local.zones[0] : null
  identifier              = "${var.name}-writer"
  cluster_identifier      = aws_rds_cluster.this[0].id
  engine                  = local.engine
  instance_class          = local.instance_class
  db_subnet_group_name    = aws_db_subnet_group.this.name
  db_parameter_group_name = aws_db_parameter_group.this.name
  publicly_accessible     = false
}

resource "aws_rds_cluster_instance" "reader" {
  count = var.use_aurora && var.multi_az ? 1 : 0

  availability_zone = try(local.zones[1], null)
  lifecycle {
    precondition {
      condition     = length(local.zones) >= 2
      error_message = "Aurora Multi-AZ requires subnets in two different zones."
    }
  }
  identifier              = "${var.name}-reader"
  cluster_identifier      = aws_rds_cluster.this[0].id
  engine                  = local.engine
  instance_class          = local.instance_class
  db_subnet_group_name    = aws_db_subnet_group.this.name
  db_parameter_group_name = aws_db_parameter_group.this.name
  publicly_accessible     = false

  depends_on = [aws_rds_cluster_instance.writer]
}
