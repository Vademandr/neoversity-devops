variable "builder_role" { type = string }
variable "repository_url" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}[.]dkr[.]ecr[.]us-west-2[.]amazonaws[.]com/neoversity-final-project-ecr$", var.repository_url))
    error_message = "Use the final project's ECR repository URL in us-west-2."
  }
}
variable "gitops_url" {
  default = "https://github.com/Vademandr/neoversity-gitops.git"
  validation {
    condition     = can(regex("^https://github.com/[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+[.]git$", var.gitops_url))
    error_message = "Use an HTTPS GitHub clone URL without credentials."
  }
}
provider "helm" {
  kubernetes {
    config_path    = abspath("${path.root}/../.local/kubeconfig")
    config_context = "neoversity-final-project"
  }
}
module "jenkins" {
  source     = "../modules/jenkins"
  role       = var.builder_role
  repository = var.repository_url
  gitops     = var.gitops_url
}
module "argo_cd" {
  source = "../modules/argo_cd"
  gitops = var.gitops_url
}
output "jenkins" { value = module.jenkins.service }
output "argocd" { value = module.argo_cd.service }

module "monitoring" {
  source = "../modules/monitoring"
}
output "grafana" { value = module.monitoring.grafana }

module "metrics_server" {
  source = "../modules/metrics-server"
}
output "metrics_server" { value = module.metrics_server.release_name }
