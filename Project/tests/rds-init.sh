#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
name="neo-audit-db-$(openssl rand -hex 6)"
POSTGRES_PASSWORD=$(openssl rand -hex 32)
export POSTGRES_PASSWORD
password=$(openssl rand -hex 32)
docker run --rm -d --name "$name" --network none -e POSTGRES_PASSWORD -e POSTGRES_DB=django \
  -v "$PWD/Django/init-rds.sql:/init-rds.sql:ro" postgres:16-alpine -c log_statement=ddl >/dev/null
trap 'docker stop "$name" >/dev/null' EXIT
for attempt in {1..60}; do
  if docker exec "$name" pg_isready -h 127.0.0.1 -U postgres -d django >/dev/null; then break; fi
  sleep 1
done
printf '%s\n%s\n' "$password" "$password" |
  docker exec -i "$name" psql -X -U postgres -d django -f /init-rds.sql
result=$(PGPASSWORD="$password" docker exec -e PGPASSWORD "$name" psql -X -v ON_ERROR_STOP=1 \
  -h 127.0.0.1 -U django_app -d django -qAtc \
  'BEGIN; CREATE TABLE test_write (n int); INSERT INTO test_write VALUES (1); SELECT n FROM test_write; ROLLBACK;')
test "$result" = 1
log=$(docker logs "$name" 2>&1)
[[ $log == *"CREATE ROLE django_app"* && $log != *"$password"* ]]
echo "PostgreSQL role, password authentication, table creation and DDL log check passed"
