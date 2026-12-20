#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
terraform fmt -check -recursive
for dir in bootstrap . platform; do
  terraform -chdir="$dir" validate
done
for chart in modules/jenkins/storage modules/argo_cd/charts charts/django-app; do
  helm lint "$chart" --strict
done
python3 tests/check.py
