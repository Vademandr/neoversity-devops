resource "aws_db_instance" "this" {
  count = var.use_aurora ? 0 : 1

  identifier                  = var.name
  db_name                     = local.postgres ? "django" : null
  engine                      = local.engine
  engine_version              = data.aws_rds_engine_version.selected.version
  instance_class              = local.instance_class
  multi_az                    = var.multi_az
  allocated_storage           = 20
  storage_type                = "gp3"
  storage_encrypted           = true
  username                    = "dbadmin"
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.this.id]
  parameter_group_name   = aws_db_parameter_group.this.name
  publicly_accessible    = false
  port                   = local.port

  backup_retention_period   = var.backup_retention_period
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.final_snapshot_identifier == null
  final_snapshot_identifier = var.final_snapshot_identifier
}
