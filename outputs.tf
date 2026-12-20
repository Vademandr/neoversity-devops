output "repository_url" { value = module.ecr.repository_url }
output "cluster_name" { value = module.eks.name }
output "vpc_id" { value = module.vpc.vpc_id }
output "nat_gateway_id" { value = module.vpc.nat_gateway_id }
output "builder_role" { value = module.eks.builder_role }
