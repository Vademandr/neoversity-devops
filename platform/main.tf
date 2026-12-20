variable "builder_role" { type = string }
variable "repository_url" { type = string }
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
    config_context = "lesson-8-9"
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
