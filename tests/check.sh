#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=/dev/null
export TEST_CLIENT=$(python3 -c 'import ipaddress; print(ipaddress.IPv4Address(3221225985))')
args=(--set-string "sourceRanges[0]=$TEST_CLIENT/32" charts/django-app --kube-version 1.36.0 --set-string image.repository=example.invalid/test-ecr,image.tag=test-7)
helm lint "${args[@]}"
helm template lab "${args[@]}" | python3 tests/check.py
if helm template lab charts/django-app --set-string "sourceRanges[0]=$TEST_CLIENT/0" >/dev/null 2>&1; then
  exit 1
fi
