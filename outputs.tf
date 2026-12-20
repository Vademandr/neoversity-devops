output "vpc_id" { value = module.vpc.vpc_id }
output "endpoint" { value = module.rds.endpoint }
output "port" { value = module.rds.port }
output "security_group_id" { value = module.rds.security_group_id }
output "master_secret_arn" { value = module.rds.master_secret_arn }
output "nat_gateway_id" { value = module.vpc.nat_gateway_id }
