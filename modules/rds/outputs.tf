output "endpoint" {
  value = var.use_aurora ? aws_rds_cluster.this[0].endpoint : aws_db_instance.this[0].address
}
output "port" { value = local.port }
output "security_group_id" { value = aws_security_group.this.id }
output "master_secret_arn" {
  value = var.use_aurora ? aws_rds_cluster.this[0].master_user_secret[0].secret_arn : aws_db_instance.this[0].master_user_secret[0].secret_arn
}
