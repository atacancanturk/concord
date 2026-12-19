SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
DO $$
DECLARE
    dinner uuid;
BEGIN
    SELECT id INTO STRICT dinner FROM service_session WHERE state='closed' AND attendance=2 AND accepted_revision=2;
    IF (SELECT count(*) FROM agreement_revision) <> 2
       OR (SELECT count(*) FROM revision_acceptance) <> 3
       OR (SELECT count(DISTINCT user_id) FROM revision_acceptance WHERE revision=2) <> 2
       OR (SELECT count(*) FROM service_order) <> 3
       OR (SELECT count(*) FROM delivery_line) <> 2
       OR (SELECT array_agg(actual_minor ORDER BY version) FROM statement_draft)
            IS DISTINCT FROM ARRAY[100000,90000]::bigint[]
       OR (SELECT array_agg(verdict ORDER BY version) FROM draft_review)
            IS DISTINCT FROM ARRAY['DISPUTED','ACCEPTED']
       OR (SELECT amount_minor FROM draft_lines(dinner,1) WHERE reference='drinks') IS DISTINCT FROM 20000
       OR (SELECT amount_minor FROM draft_lines(dinner,2) WHERE reference='drinks') IS DISTINCT FROM 10000
       OR (SELECT count(*) FROM line_correction WHERE source_version=1 AND reason='Confirmed one drink') <> 1
       OR has_column_privilege('concord_runtime','statement_draft','shift_id','SELECT') THEN
        RAISE EXCEPTION 'Commercial history or permissions mismatch';
    END IF;
END $$;
SELECT 'History verified: 2 revisions, 3 signatures, 2 deliveries, 100000 -> 90000 kurus' AS result;
