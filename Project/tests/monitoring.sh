#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME="monitor-test-$(openssl rand -hex 6)"
export COMPOSE_FILE=Django/docker-compose.yaml:modules/monitoring/local/compose.yaml
export DJANGO_PORT=0 GRAFANA_PORT=0
POSTGRES_PASSWORD=$(openssl rand -hex 24)
DB_PASSWORD=$(openssl rand -hex 24)
GRAFANA_PASSWORD=$(openssl rand -hex 24)
export POSTGRES_PASSWORD DB_PASSWORD GRAFANA_PASSWORD
trap 'docker compose down --volumes' EXIT
docker compose up -d --build
python3 tests/query_dashboard.py "$(docker compose port django 8000)" "$(docker compose port grafana 3000)"
