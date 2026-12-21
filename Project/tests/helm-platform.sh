#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cache=${1:-"$HOME/.cache/helm/repository"}
for name in jenkins argo_cd; do
  chart=jenkins
  release=jenkins
  if [[ $name == argo_cd ]]; then
    chart=argo-cd
    release=argocd
  fi
  version=$(awk -F'"' '/variable "chart_version"/ {print $4}' "modules/$name/variables.tf")
  helm template "$release" "$cache/$chart-$version.tgz" -n "$release" \
    -f "modules/$name/values.yaml" | python3 -c '
import sys, yaml
release = sys.argv[1]
objects = {(item["kind"], item["metadata"]["name"]): item
           for item in yaml.safe_load_all(sys.stdin) if item}
if release == "jenkins":
    assert ("ServiceAccount", "builder") in objects
    assert ("StatefulSet", "jenkins") in objects
    service = objects["Service", "jenkins"]
    port = 8080
else:
    assert ("Deployment", "argocd-server") in objects
    service = objects["Service", "argocd-server"]
    port = 443
assert service["spec"].get("type", "ClusterIP") == "ClusterIP"
assert port in [p["port"] for p in service["spec"]["ports"]]
print(release, "OK")
' "$release"
done
