#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
terraform fmt -check -recursive
for dir in bootstrap .; do
  terraform -chdir="$dir" validate
done
terraform test

# Optional checks for the previous GitOps lesson.
if [[ "${CHECK_GITOPS:-0}" != 1 ]]; then exit 0; fi
terraform -chdir=platform validate
for chart in modules/jenkins/storage modules/argo_cd/charts charts/django-app; do
  helm lint "$chart" --strict
done
python3 tests/check.py
