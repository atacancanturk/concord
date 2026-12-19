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
    SELECT session_id INTO STRICT original_session FROM line_correction WHERE reason='Confirmed one drink';
    IF (SELECT count(*) FROM agreement) <> 151
       OR (SELECT count(*) FROM revision_acceptance) <> 303
       OR (SELECT count(*) FROM delivery_line) <> 154
       OR (SELECT count(*) FROM statement_draft) <> 154
       OR (SELECT count(*) FROM service_order WHERE prior_approval_exception) <> 2
       OR EXISTS (SELECT FROM delivery_line JOIN service_order USING(session_id,reference) WHERE held
            AND NOT EXISTS (SELECT FROM overrun_request q JOIN overrun_response a ON a.request_id=q.id
                WHERE q.session_id=delivery_line.session_id AND q.reference=delivery_line.reference
                AND a.outcome='APPROVED'))
       OR (SELECT array_agg(actual_minor ORDER BY version) FROM statement_draft
           WHERE session_id='00000000-0000-0000-0000-000000011144')
            IS DISTINCT FROM ARRAY[49000000,48000000,48500000]::bigint[]
       OR (SELECT array_agg(verdict ORDER BY version) FROM draft_review
           WHERE session_id='00000000-0000-0000-0000-000000011144')
            IS DISTINCT FROM ARRAY['DISPUTED','CORRECTION_REQUESTED','ACCEPTED']
       OR (SELECT count(*) FROM overrun_request) <> 9
       OR latest_total IS DISTINCT FROM 103049038
       OR (SELECT array_agg(actual_minor ORDER BY version) FROM statement_draft
           WHERE session_id=original_session) IS DISTINCT FROM ARRAY[100000,90000]::bigint[]
       OR (SELECT array_agg(verdict ORDER BY version) FROM draft_review
           WHERE session_id=original_session) IS DISTINCT FROM ARRAY['DISPUTED','ACCEPTED']
       OR (SELECT verdict FROM draft_review WHERE session_id='00000000-0000-0000-0000-000000011001')
          IS DISTINCT FROM 'DISPUTED'
       OR EXISTS (SELECT FROM statement_draft d WHERE d.actual_minor IS DISTINCT FROM
           (SELECT coalesce(sum(amount_minor),0) FROM draft_lines(d.session_id,d.version)))
       OR (SELECT count(*) FROM pg_class WHERE relnamespace='concord'::regnamespace
           AND relkind='r' AND relrowsecurity) <> 20 THEN
        RAISE EXCEPTION 'Recovery totals, decisions, deliveries or policies differ';
    END IF;
END $$;
SELECT '151 agreements, 303 signatures, 154 deliveries, 154 drafts, latest total 103049038 kurus' AS verified;
