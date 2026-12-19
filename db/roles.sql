-- Run by the local bootstrap administrator in a single psql transaction.
SET LOCAL client_min_messages = warning;
SELECT pg_advisory_xact_lock(221703);
DO $$
BEGIN
    IF current_database() <> 'concord_dev' OR to_regclass('public.booking') IS NOT NULL THEN
        RAISE EXCEPTION 'Refusing migration outside the durable development database';
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'concord_owner') THEN
        CREATE ROLE concord_owner NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'concord_runtime') THEN
        CREATE ROLE concord_runtime LOGIN;
    END IF;
END $$;
\getenv runtime_password CONCORD_DB_PASSWORD
ALTER ROLE concord_runtime PASSWORD :'runtime_password';
REVOKE ALL ON DATABASE concord_dev FROM PUBLIC;
GRANT CONNECT ON DATABASE concord_dev TO concord_runtime;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
ALTER ROLE concord_runtime IN DATABASE concord_dev SET search_path = concord;
