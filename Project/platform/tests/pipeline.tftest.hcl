mock_provider "helm" {}

variables {
  builder_role   = "arn:aws:iam::123456789012:role/neoversity-final-project-builder"
  repository_url = "123456789012.dkr.ecr.us-west-2.amazonaws.com/neoversity-final-project-ecr"
}

run "pipeline_services" {
  command = plan
  assert {
    condition     = output.jenkins == "svc/jenkins" && output.argocd == "svc/argocd-server"
    error_message = "Unexpected service names for the Jenkins and Argo CD port forwards."
  }
}

run "reject_previous_repository" {
  command = plan
  variables {
    repository_url = "123456789012.dkr.ecr.us-west-2.amazonaws.com/lesson-8-9-ecr"
  }
  expect_failures = [var.repository_url]
}

run "reject_credentials_in_url" {
  command = plan
  variables {
    gitops_url = "https://user@example.com/example/gitops.git"
  }
  expect_failures = [var.gitops_url]
}

run "monitoring_service" {
  command = plan
  assert {
    condition     = output.grafana == "svc/grafana"
    error_message = "The monitoring namespace must expose svc/grafana."
  }
}

run "metrics_server" {
  command = plan
  assert {
    condition     = output.metrics_server == "metrics-server"
    error_message = "The platform must provide Metrics Server for CPU autoscaling."
  }
}
