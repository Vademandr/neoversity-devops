mock_provider "aws" {}

run "state_protection" {
  command = plan
  module { source = "./modules/s3-backend" }
  variables {
    bucket_name = "neoversity-final-project-test12345678"
    table_name  = "final-project-locks"
  }
  assert {
    condition = (
      !aws_s3_bucket.state.force_destroy &&
      aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled" &&
      one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256" &&
      aws_s3_bucket_public_access_block.state.block_public_acls &&
      aws_s3_bucket_public_access_block.state.block_public_policy &&
      aws_s3_bucket_public_access_block.state.ignore_public_acls &&
      aws_s3_bucket_public_access_block.state.restrict_public_buckets &&
      aws_dynamodb_table.locks.hash_key == "LockID"
    )
    error_message = "State storage protection or lock key changed."
  }
}

run "builder_permissions" {
  command = plan
  module { source = "./modules/ecr" }
  variables {
    name          = "neoversity-final-project-ecr"
    principal_arn = "arn:aws:iam::123456789012:role/neoversity-final-project-builder"
  }
  assert {
    condition = (
      !aws_ecr_repository.this.force_delete &&
      aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE" &&
      aws_ecr_repository.this.image_scanning_configuration[0].scan_on_push &&
      length(jsondecode(aws_ecr_repository_policy.access.policy).Statement) == 1 &&
      jsondecode(aws_ecr_repository_policy.access.policy).Statement[0].Principal.AWS == var.principal_arn &&
      toset(jsondecode(aws_ecr_repository_policy.access.policy).Statement[0].Action) == toset([
        "ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer",
        "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage"
      ])
    )
    error_message = "ECR must be immutable and grant only upload/download permissions to the builder."
  }
}

run "eks_identity" {
  command = plan
  module { source = "./modules/eks" }
  variables {
    name               = "neoversity-final-project"
    private_subnets    = ["subnet-12345678", "subnet-23456789"]
    admin              = "arn:aws:iam::123456789012:role/test-admin"
    public_cidrs       = []
    kubernetes_version = "1.36"
    nodes              = { instance_type = "m7i-flex.large", min = 2, desired = 2, max = 2 }
  }
  override_resource {
    target          = aws_eks_cluster.lab
    override_during = plan
    values          = { identity = [{ oidc = [{ issuer = "https://issuer.example.test" }] }] }
  }
  override_resource {
    target          = aws_iam_openid_connect_provider.eks
    override_during = plan
    values          = { arn = "arn:aws:iam::123456789012:oidc-provider/issuer.example.test" }
  }
  assert {
    condition = (
      !aws_eks_cluster.lab.vpc_config[0].endpoint_public_access &&
      aws_eks_cluster.lab.vpc_config[0].endpoint_private_access &&
      !aws_eks_cluster.lab.access_config[0].bootstrap_cluster_creator_admin_permissions &&
      aws_eks_access_entry.admin.principal_arn == var.admin &&
      toset(aws_eks_node_group.workers.subnet_ids) == toset(var.private_subnets) &&
      jsondecode(aws_iam_role_policy.login.policy).Statement[0].Action == "ecr:GetAuthorizationToken"
    )
    error_message = "Unexpected EKS access, network or ECR login configuration."
  }
  assert {
    condition = alltrue([for name, role in aws_iam_role.irsa :
      jsondecode(role.assume_role_policy).Statement[0].Condition.StringEquals["issuer.example.test:aud"] == "sts.amazonaws.com" &&
      jsondecode(role.assume_role_policy).Statement[0].Condition.StringEquals["issuer.example.test:sub"] == "system:serviceaccount:${name == "builder" ? "jenkins" : "kube-system"}:${name}"
    ])
    error_message = "IRSA must bind each role to its service account and STS audience."
  }
}
