-- Only for the isolated test dataset after the revocation drill.
SET LOCAL search_path = concord;
DO $$
DECLARE
    latest_total bigint;
    original_session uuid;
BEGIN
    SELECT sum(actual_minor) INTO latest_total
    FROM (SELECT DISTINCT ON (session_id) actual_minor
          FROM statement_draft ORDER BY session_id, version DESC) latest;
    SELECT session_id INTO STRICT original_session FROM line_correction;
    IF (SELECT count(*) FROM agreement) <> 151
       OR (SELECT count(*) FROM revision_acceptance) <> 303
       OR (SELECT count(*) FROM delivery_line) <> 152
       OR (SELECT count(*) FROM statement_draft) <> 152
       OR latest_total IS DISTINCT FROM 251325
       OR (SELECT array_agg(actual_minor ORDER BY version) FROM statement_draft
           WHERE session_id=original_session) IS DISTINCT FROM ARRAY[100000,90000]::bigint[]
       OR (SELECT array_agg(verdict ORDER BY version) FROM draft_review
           WHERE session_id=original_session) IS DISTINCT FROM ARRAY['DISPUTED','ACCEPTED']
       OR (SELECT verdict FROM draft_review WHERE session_id='00000000-0000-0000-0000-000000011001')
          IS DISTINCT FROM 'DISPUTED'
       OR EXISTS (SELECT FROM statement_draft d WHERE d.actual_minor IS DISTINCT FROM
           (SELECT coalesce(sum(amount_minor),0) FROM draft_lines(d.session_id,d.version)))
       OR (SELECT count(*) FROM pg_class WHERE relnamespace='concord'::regnamespace
           AND relkind='r' AND relrowsecurity) <> 17 THEN
        RAISE EXCEPTION 'Recovery totals, decisions, deliveries or policies differ';
    END IF;
END $$;
SELECT '151 agreements, 303 signatures, 152 deliveries, 152 drafts, latest total 251325 kurus' AS verified;
