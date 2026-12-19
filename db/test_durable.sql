-- Only the disposable -Test volume receives synthetic records.
SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
DO $$
DECLARE
    buyer uuid;
    supplier uuid;
    person uuid;
    member uuid;
    cashier uuid;
    north uuid;
    south uuid;
    assignment uuid;
    deal uuid;
    dinner uuid;
BEGIN
    INSERT INTO organization(name) VALUES ('Restart probe') RETURNING id INTO buyer;
    INSERT INTO organization(name) VALUES ('Host') RETURNING id INTO supplier;
    INSERT INTO app_user(issuer,subject) VALUES ('synthetic','staff') RETURNING id INTO person;
    INSERT INTO membership(user_id,org_id,state) VALUES (person,supplier,'active') RETURNING id INTO member;
    BEGIN
        INSERT INTO membership(user_id,org_id,state) VALUES (person,supplier,'active');
        RAISE EXCEPTION 'Duplicate active membership accepted';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO role_grant(membership_id,org_id,role) VALUES (member,buyer,'cashier');
        RAISE EXCEPTION 'Cross-organization grant accepted';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    INSERT INTO role_grant(membership_id,org_id,role) VALUES (member,supplier,'cashier') RETURNING id INTO cashier;
    INSERT INTO venue(provider_org_id,name) VALUES (supplier,'North') RETURNING id INTO north;
    INSERT INTO venue(provider_org_id,name) VALUES (supplier,'South') RETURNING id INTO south;
    INSERT INTO venue_assignment(grant_id,provider_org_id,role,venue_id)
        VALUES (cashier,supplier,'cashier',south) RETURNING id INTO assignment;
    INSERT INTO agreement(buyer_org_id,provider_org_id,venue_id)
        VALUES (buyer,supplier,north) RETURNING id INTO deal;
    BEGIN
        UPDATE agreement SET venue_id = south WHERE id = deal;
        RAISE EXCEPTION 'Venue change accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO service_session(agreement_id,venue_id) VALUES (deal,north) RETURNING id INTO dinner;
    BEGIN
        INSERT INTO cashier_shift(session_id,venue_assignment_id,venue_id) VALUES (dinner,assignment,north);
        RAISE EXCEPTION 'Cross-location shift accepted';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    INSERT INTO venue_assignment(grant_id,provider_org_id,role,venue_id)
        VALUES (cashier,supplier,'cashier',north) RETURNING id INTO assignment;
    INSERT INTO cashier_shift(session_id,venue_assignment_id,venue_id) VALUES (dinner,assignment,north);
    IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='concord.agreement'::regclass)
       OR has_table_privilege('concord_runtime','membership','SELECT') THEN
        RAISE EXCEPTION 'Missing tenant boundary';
    END IF;
END $$;
