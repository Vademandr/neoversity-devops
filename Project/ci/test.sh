#!/bin/sh
set -eu
cd "$(dirname "$0")/../Django/app"
# SimpleTestCase must run without a database or credentials.
export DB_HOST=localhost DB_PASSWORD='' PYTHONDONTWRITEBYTECODE=1
python manage.py check
python manage.py test docker_project --noinput
