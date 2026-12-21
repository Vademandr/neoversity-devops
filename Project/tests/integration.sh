#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../Django"
export COMPOSE_PROJECT_NAME="final-test-$(openssl rand -hex 6)"
export DJANGO_PORT=0
POSTGRES_PASSWORD=$(openssl rand -hex 24)
DB_PASSWORD=$(openssl rand -hex 24)
export POSTGRES_PASSWORD DB_PASSWORD
trap 'docker compose down --volumes' EXIT
docker compose up -d --build
url="http://$(docker compose port django 8000)/counter/"
get_count() {
  curl -fsS --retry 15 --retry-all-errors --retry-delay 1 "$url"
}
test "$(get_count)" = '{"count": 0}'
docker compose exec -T django python manage.py check
docker compose exec -T django python manage.py makemigrations --check --dry-run
docker compose exec -T django python manage.py shell -c '
from django.db import connection
with connection.cursor() as cursor:
    cursor.execute("SELECT current_user, current_database(), rolsuper, rolcreatedb, rolcreaterole FROM pg_roles WHERE rolname = current_user")
    assert cursor.fetchone() == ("django_app", "django", False, False, False)
'
test "$(curl -fsS -X POST "$url")" = '{"count": 1}'
docker compose restart django
url="http://$(docker compose port django 8000)/counter/"
test "$(get_count)" = '{"count": 1}'
docker compose stop db
test "$(curl -s -o /dev/null -w '%{http_code}' "$url")" = 503
docker compose start db
test "$(get_count)" = '{"count": 1}'
echo "PostgreSQL integration checks passed"
