-- Run after the concurrent commands, before tenant isolation and recovery.
SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
DO $$
DECLARE
    meal uuid := '00000000-0000-0000-0000-000000011150';
    staff uuid;
BEGIN
    SELECT id INTO STRICT staff FROM cashier_shift WHERE session_id = meal;
    IF (SELECT count(*) FROM service_order WHERE session_id = meal) <> 3
       OR (SELECT count(*) FROM service_order WHERE session_id = meal AND held) <> 1
       OR (SELECT count(*) FROM delivery_line WHERE session_id = meal) <> 2
       OR NOT EXISTS (SELECT FROM service_order WHERE session_id = meal AND reference = 'served'
                      AND prior_approval_exception AND amount_minor = 150 AND NOT held) THEN
        RAISE EXCEPTION 'Unexpected order or fulfillment history';
    END IF;
    INSERT INTO statement_draft(session_id,version,shift_id) VALUES (meal,1,staff);
    IF (SELECT actual_minor FROM statement_draft WHERE session_id = meal AND version = 1)
        IS DISTINCT FROM 1150 THEN RAISE EXCEPTION 'Incorrect actual consumption'; END IF;
END $$;
SELECT 'Concurrent orders verified: 3 orders, 1 held, 2 delivered, 1150 kurus' AS verified;
