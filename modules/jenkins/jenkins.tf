resource "helm_release" "storage" {
  name  = "jenkins-storage"
  chart = "${path.module}/storage"
}
resource "helm_release" "jenkins" {
  name             = "jenkins"
  namespace        = "jenkins"
  create_namespace = true
  repository       = "https://charts.jenkins.io"
  chart            = "jenkins"
  version          = var.chart_version
  timeout          = 1200
  values = [
    file("${path.module}/values.yaml"),
    yamlencode({
      serviceAccountAgent = { annotations = { "eks.amazonaws.com/role-arn" = var.role } }
      controller = { JCasC = { configScripts = { pipeline = yamlencode({
        jenkins = { globalNodeProperties = [{ envVars = { env = [
          { key = "ECR_REPO", value = var.repository },
          { key = "GITOPS_URL", value = var.gitops }
        ] } }] }
      }) } } }
    })
  ]
  depends_on = [helm_release.storage]
}
