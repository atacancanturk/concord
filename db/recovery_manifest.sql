-- The rehearsal source is quiescent. Compare all stored values, including
-- historical versions and identity assignments, without printing row data.
SET TIME ZONE 'UTC';
SET search_path = pg_catalog;
SELECT format(
    'SELECT %L, count(*), encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)::text COLLATE "C")::text, ''[]''), ''UTF8'')), ''hex'') FROM concord.%I t',
    relname, relname)
FROM pg_class WHERE relnamespace = 'concord'::regnamespace AND relkind = 'r'
ORDER BY relname
\gexec
SELECT format('SELECT %L, last_value, is_called FROM concord.%I',relname,relname)
FROM pg_class WHERE relnamespace = 'concord'::regnamespace AND relkind = 'S'
ORDER BY relname
\gexec

SELECT 'security', relname, pg_get_userbyid(relowner), relrowsecurity, relforcerowsecurity
FROM pg_class WHERE relnamespace = 'concord'::regnamespace AND relkind = 'r' ORDER BY relname;
SELECT 'policy', tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies WHERE schemaname = 'concord' ORDER BY tablename, policyname;
SELECT 'grant', table_name, column_name, privilege_type, grantee
FROM information_schema.column_privileges
WHERE table_schema = 'concord' AND grantee IN ('concord_runtime','PUBLIC')
ORDER BY table_name, column_name, privilege_type, grantee;
SELECT 'function', proname, pg_get_userbyid(proowner), prosecdef,
       has_function_privilege('concord_runtime',oid,'EXECUTE')
FROM pg_proc WHERE pronamespace = 'concord'::regnamespace ORDER BY proname;
