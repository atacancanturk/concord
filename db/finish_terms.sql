-- Complete the runtime-negotiated dinner for the existing isolation and recovery checks.
SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
DO $$
DECLARE
    deal uuid := '00000000-0000-0000-0000-000000010150';
    meal uuid := '00000000-0000-0000-0000-000000011150';
BEGIN
    INSERT INTO service_session(id,agreement_id,venue_id,state,attendance,accepted_revision)
        VALUES (meal,deal,'00000000-0000-0000-0000-000000005050','open',1,2);
    INSERT INTO cashier_shift(session_id,venue_id,venue_assignment_id)
        VALUES (meal,'00000000-0000-0000-0000-000000005050','00000000-0000-0000-0000-000000009050');
END $$;
