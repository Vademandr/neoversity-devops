#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
terraform fmt -check -recursive
for dir in bootstrap .; do
  terraform -chdir="$dir" validate
done
terraform test

terraform -chdir=platform validate
terraform -chdir=platform test
for chart in modules/jenkins/storage modules/argo_cd/charts charts/django-app; do
  helm lint "$chart" --strict
done
for script in ci/*.sh; do sh -n "$script"; done
python3 tests/check.py
POSTGRES_PASSWORD=$(openssl rand -hex 24) DB_PASSWORD=$(openssl rand -hex 24) docker compose -f Django/docker-compose.yaml config -q
