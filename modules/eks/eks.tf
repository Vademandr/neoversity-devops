locals {
  services = { cluster = "eks.amazonaws.com", worker = "ec2.amazonaws.com" }
  policies = {
    cluster = ["cluster", "AmazonEKSClusterPolicy"]
    node    = ["worker", "AmazonEKSWorkerNodePolicy"]
    pull    = ["worker", "AmazonEC2ContainerRegistryPullOnly"]
  }
}
resource "aws_iam_role" "service" {
  for_each = local.services
  name     = "${var.name}-${each.key}"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = each.value }, Action = "sts:AssumeRole" }]
  })
}
resource "aws_iam_role_policy_attachment" "service" {
  for_each   = local.policies
  role       = aws_iam_role.service[each.value[0]].name
  policy_arn = "arn:aws:iam::aws:policy/${each.value[1]}"
}
resource "aws_eks_cluster" "lab" {
  name                          = var.name
  version                       = var.kubernetes_version
  role_arn                      = aws_iam_role.service["cluster"].arn
  bootstrap_self_managed_addons = false
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }
  upgrade_policy { support_type = "STANDARD" }
  vpc_config {
    subnet_ids              = var.private_subnets
    endpoint_private_access = true
    endpoint_public_access  = length(var.public_cidrs) > 0
    public_access_cidrs     = length(var.public_cidrs) > 0 ? var.public_cidrs : null
  }
  depends_on = [aws_iam_role_policy_attachment.service]
}
resource "aws_eks_access_entry" "admin" {
  type          = "STANDARD"
  cluster_name  = aws_eks_cluster.lab.name
  principal_arn = var.admin
}
resource "aws_eks_access_policy_association" "admin" {
  cluster_name  = aws_eks_access_entry.admin.cluster_name
  principal_arn = aws_eks_access_entry.admin.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  access_scope { type = "cluster" }
}

locals {
  issuer = aws_eks_cluster.lab.identity[0].oidc[0].issuer
  host   = trimprefix(local.issuer, "https://")
}
resource "aws_iam_openid_connect_provider" "eks" {
  url            = local.issuer
  client_id_list = ["sts.amazonaws.com"]
}
resource "aws_iam_role" "irsa" {
  for_each = toset(["aws-node", "ebs-csi-controller-sa", "builder"])
  name     = "${var.name}-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.eks.arn }
      Condition = { StringEquals = {
        "${local.host}:aud" = "sts.amazonaws.com"
        "${local.host}:sub" = "system:serviceaccount:${each.key == "builder" ? "jenkins" : "kube-system"}:${each.key}"
      } }
    }]
  })
}
resource "aws_iam_role_policy_attachment" "cni" {
  role       = aws_iam_role.irsa["aws-node"].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}
resource "aws_eks_addon" "cni" {
  cluster_name             = aws_eks_cluster.lab.name
  addon_name               = "vpc-cni"
  service_account_role_arn = aws_iam_role.irsa["aws-node"].arn
  depends_on               = [aws_iam_role_policy_attachment.cni]
}
resource "aws_eks_node_group" "workers" {
  cluster_name    = aws_eks_cluster.lab.name
  node_group_name = "${var.name}-workers"
  node_role_arn   = aws_iam_role.service["worker"].arn
  subnet_ids      = var.private_subnets
  instance_types  = [var.nodes.instance_type]
  ami_type        = "AL2023_x86_64_STANDARD"
  capacity_type   = "ON_DEMAND"
  scaling_config {
    min_size     = var.nodes.min
    desired_size = var.nodes.desired
    max_size     = var.nodes.max
  }
  depends_on = [aws_eks_addon.cni, aws_iam_role_policy_attachment.service]
}
resource "aws_eks_addon" "system" {
  for_each     = toset(["kube-proxy", "coredns"])
  cluster_name = aws_eks_node_group.workers.cluster_name
  addon_name   = each.key
}
