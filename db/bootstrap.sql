CREATE SCHEMA IF NOT EXISTS concord AUTHORIZATION concord_owner;

SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
GRANT USAGE ON SCHEMA concord TO concord_runtime;
CREATE TABLE IF NOT EXISTS schema_history (
    version integer PRIMARY KEY,
    filename text NOT NULL UNIQUE,
    checksum text NOT NULL,
    applied_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON schema_history TO concord_runtime;
