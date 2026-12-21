-- Run with psql -X -f against the private django database as dbadmin.
-- Use the client-side password prompt even when the server logs DDL.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL password_encryption = 'scram-sha-256';
CREATE ROLE django_app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;
\password django_app
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT CONNECT ON DATABASE django TO django_app;
GRANT USAGE, CREATE ON SCHEMA public TO django_app;
COMMIT;
