#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  trust) file=.local/iam/trust/lesson-7-kube-admin.json ;;
  storage|network|registry|cluster|roles) file=".local/iam/lesson-7-$1.json" ;;
  *) echo 'Choose trust, storage, network, registry, cluster or roles.' >&2; exit 2 ;;
esac
[[ $# == 1 && -f "$file" && ! -L "$file" && "$(stat -c %a "$file")" == 600 ]]
clip.exe < "$file"
