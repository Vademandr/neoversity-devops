#!/usr/bin/env bash
# Preview the complete proposed Git tree without changing the worktree index.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ $(git branch --show-current) == final-project ]]
tmp=$(mktemp -d)
trap 'python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$tmp"' EXIT
export GIT_INDEX_FILE="$tmp/index"
export GIT_ALTERNATE_OBJECT_DIRECTORIES="$(git rev-parse --path-format=absolute --git-common-dir)/objects"
export GIT_OBJECT_DIRECTORY="$tmp/objects"
mkdir -p "$tmp/objects" "$tmp/export"
git read-tree HEAD
git add -A -- .
git diff --cached --stat | tail -1
git diff --cached --check
git ls-files --stage | awk '$1 == "120000" || $1 == "160000" {print "Unexpected link:", $4; bad=1} END {exit bad}'
git ls-files | python3 -c '
from pathlib import Path
import sys
files = [line.strip() for line in sys.stdin]
for entry in files:
    path = Path(entry)
    assert entry in {".gitignore", "README.md"} or entry.startswith("Project/"), entry
    assert not {".terraform", ".local", ".aws", "__pycache__"}.intersection(path.parts), entry
    assert not any(token in path.name.lower() for token in (
        ".env", ".tfstate", ".tfvars", ".tfbackend", ".tfplan", "kubeconfig", ".pem",
        ".key", ".zip", ".log", "access.json", "credentials", "secret.yaml")), entry
for directory in ("", "bootstrap/", "platform/"):
    assert "Project/" + directory + ".terraform.lock.hcl" in files
for module in ("s3-backend","vpc","eks","ecr","rds","jenkins","argo_cd","monitoring","metrics-server"):
    assert any(p.startswith("Project/modules/" + module + "/") for p in files), module
for name in ("main.tf","outputs.tf","backend.tf","Django/Jenkinsfile","Django/Dockerfile",
             "Django/docker-compose.yaml","Django/app/manage.py","charts/django-app/templates/hpa.yaml"):
    assert "Project/" + name in files, name
print("Candidate files:", len(files))
'
git checkout-index --all --prefix="$tmp/export/"
test -x "$tmp/export/Project/ci/askpass.sh"
git write-tree
docker run --rm --network none --pull never -v "$tmp/export:/src:ro" \
  ghcr.io/gitleaks/gitleaks:v8.24.3 dir /src --redact --no-banner
