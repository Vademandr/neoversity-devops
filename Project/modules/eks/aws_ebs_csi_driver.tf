resource "aws_iam_role_policy_attachment" "ebs" {
  role       = aws_iam_role.irsa["ebs-csi-controller-sa"].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

resource "aws_eks_addon" "ebs" {
  cluster_name             = aws_eks_node_group.workers.cluster_name
  addon_name               = "aws-ebs-csi-driver"
  service_account_role_arn = aws_iam_role.irsa["ebs-csi-controller-sa"].arn
  depends_on               = [aws_iam_role_policy_attachment.ebs]
}

resource "aws_iam_role_policy" "login" {
  role = aws_iam_role.irsa["builder"].id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "ecr:GetAuthorizationToken", Resource = "*" }]
  })
}
