resource "helm_release" "argo" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version
  timeout          = 900
  values           = [file("${path.module}/values.yaml")]
}
resource "helm_release" "apps" {
  name      = "gitops"
  namespace = helm_release.argo.namespace
  chart     = "${path.module}/charts"
  values    = [yamlencode({ repositories = { django = var.gitops } })]
}
