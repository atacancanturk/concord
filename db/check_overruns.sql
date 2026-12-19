SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
DROP TRIGGER elapsed_fixture ON overrun_request;
DROP FUNCTION fixture_elapsed();
DO $$
DECLARE
    meal uuid;
    staff uuid;
BEGIN
    FOR k IN 145..149 LOOP
        meal := lpad((11000+k)::text,32,'0')::uuid;
        SELECT id INTO STRICT staff FROM cashier_shift WHERE session_id=meal;
        INSERT INTO statement_draft(session_id,version,shift_id) VALUES(meal,1,staff);
        IF (SELECT actual_minor FROM statement_draft WHERE session_id=meal AND version=1)
            IS DISTINCT FROM 1000+k THEN RAISE EXCEPTION 'Unexpected consumption for %', k; END IF;
    END LOOP;
    IF (SELECT count(*) FROM overrun_request) <> 7
       OR (SELECT count(*) FROM overrun_response WHERE outcome='APPROVED') <> 1
       OR (SELECT count(*) FROM overrun_response WHERE outcome='DENIED') <> 2
       OR (SELECT count(*) FROM overrun_response WHERE outcome='LATE_REVIEW') <> 3
       OR (SELECT count(*) FROM notice_attempt WHERE delivered) <> 1
       OR (SELECT count(*) FROM notice_attempt WHERE NOT delivered) <> 4
       OR (SELECT count(*) FROM service_session WHERE approved_ceiling IS NOT NULL) <> 1 THEN
        RAISE EXCEPTION 'Decision or delivery history mismatch';
    END IF;
END $$;
SELECT 'Overruns verified: 7 requests, 1 approval, 2 denials, 3 late, 1 unresolved' AS verified;
