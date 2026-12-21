resource "helm_release" "stack" {
  name             = "monitoring"
  namespace        = "monitoring"
  create_namespace = true
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = var.chart_version
  timeout          = 900
  values = [
    file("${path.module}/values.yaml"),
    yamlencode({
      extraManifests = [{
        apiVersion = "v1"
        kind       = "ConfigMap"
        metadata = {
          name   = "django-dashboard"
          labels = { grafana_dashboard = "1" }
        }
        data = { "django.json" = file("${path.module}/django.json") }
      }]
    })
  ]
}
