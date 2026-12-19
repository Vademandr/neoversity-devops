output "name" { value = aws_eks_cluster.lab.name }
output "controller_role" { value = aws_iam_role.irsa["aws-load-balancer-controller"].arn }
