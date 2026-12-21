output "grafana" {
  value = "svc/${yamldecode(helm_release.stack.values[0]).grafana.fullnameOverride}"
}
