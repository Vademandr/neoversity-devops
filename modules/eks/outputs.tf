output "name" { value = aws_eks_cluster.lab.name }
output "builder_role" { value = aws_iam_role.irsa["builder"].arn }
