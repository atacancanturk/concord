-- Disposable -Test volume only. Synthetic IDs are shared with DurableIsolationIT.
SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
CREATE FUNCTION fixture_id(n integer) RETURNS uuid LANGUAGE sql IMMUTABLE
AS $$ SELECT lpad(n::text,32,'0')::uuid $$;
DO $$
DECLARE

    site integer;
    buyer integer;
    deal uuid;
    meal uuid;
    owner_link uuid;
    buyer_link uuid;

    staff uuid;
    shift uuid;
BEGIN
    -- One user holds independent memberships at two corporate buyers.
    INSERT INTO app_user(id,issuer,subject) VALUES (fixture_id(1),'scope','dual');
    FOR i IN 1..2 LOOP
        INSERT INTO organization(id,name) VALUES (fixture_id(10+i),'Buyer '||i);
        INSERT INTO membership(id,user_id,org_id,state)
            VALUES (fixture_id(20+i),fixture_id(1),fixture_id(10+i),'active');
        INSERT INTO role_grant(id,membership_id,org_id,role)
            VALUES (fixture_id(30+i),fixture_id(20+i),fixture_id(10+i),'representative');
    END LOOP;
    FOR i IN 1..100 LOOP
        INSERT INTO organization(id,name) VALUES (fixture_id(1000+i),'Host '||i);
        INSERT INTO app_user(id,issuer,subject) VALUES (fixture_id(2000+i),'scope','owner'||i);
        INSERT INTO membership(id,user_id,org_id,state)
            VALUES (fixture_id(3000+i),fixture_id(2000+i),fixture_id(1000+i),'active');
        INSERT INTO role_grant(id,membership_id,org_id,role)
            VALUES (fixture_id(4000+i),fixture_id(3000+i),fixture_id(1000+i),'owner');
        INSERT INTO venue(id,provider_org_id,name)
            VALUES (fixture_id(5000+i),fixture_id(1000+i),'Site '||i);
        INSERT INTO venue_assignment(id,grant_id,provider_org_id,role,venue_id)
            VALUES (fixture_id(6000+i),fixture_id(4000+i),fixture_id(1000+i),
                    'owner',fixture_id(5000+i));
        INSERT INTO app_user(id,issuer,subject) VALUES (fixture_id(7000+i),'scope','cashier'||i);
        INSERT INTO membership(id,user_id,org_id,state)
            VALUES (fixture_id(8000+i),fixture_id(7000+i),fixture_id(1000+i),'active');
        INSERT INTO role_grant(membership_id,org_id,role)
            VALUES (fixture_id(8000+i),fixture_id(1000+i),'cashier') RETURNING id INTO staff;
        INSERT INTO venue_assignment(id,grant_id,provider_org_id,role,venue_id)
            VALUES (fixture_id(9000+i),staff,fixture_id(1000+i),'cashier',fixture_id(5000+i));
    END LOOP;
    FOR k IN 1..150 LOOP
        site := (k-1)%100 + 1;
        buyer := CASE WHEN k <= 100 THEN 1 ELSE 2 END;
        deal := fixture_id(10000+k);
        meal := fixture_id(11000+k);
        buyer_link := fixture_id(12000+k);
        INSERT INTO agreement(id,buyer_org_id,provider_org_id,venue_id)
            VALUES (deal,fixture_id(10+buyer),fixture_id(1000+site),fixture_id(5000+site));
        INSERT INTO participant(id,agreement_id,venue_id,grant_id,org_id,role,side)
            VALUES (buyer_link,deal,fixture_id(5000+site),fixture_id(30+buyer),
                    fixture_id(10+buyer),'representative','buyer');
        INSERT INTO participant(agreement_id,venue_id,grant_id,org_id,role,side,venue_assignment_id)
            VALUES (deal,fixture_id(5000+site),fixture_id(4000+site),
                    fixture_id(1000+site),'owner','provider',fixture_id(6000+site))
            RETURNING id INTO owner_link;
        -- DurableTermsIT negotiates the final deal through the runtime role.
        IF k = 150 THEN CONTINUE; END IF;
        INSERT INTO agreement_revision(agreement_id,revision,proposer,side,ceiling_minor,mode,
            valid_from,valid_until,service_start,service_end,payment_due,planned_count,
            categories,verification,decision_contact,expiry_action)
            VALUES (deal,1,buyer_link,'buyer',
            CASE WHEN k IN (143,144) THEN 50000000 WHEN k IN (145,147,148) THEN 1000 WHEN k IN (146,149) THEN 1200 ELSE 100000 END,
            CASE WHEN k IN (143,144,145,146,149) THEN 'REQUIRE_PRIOR_APPROVAL'
                 WHEN k=147 THEN 'REVIEW_EXCESS' ELSE 'REVIEW_TOTAL' END,
            now()-interval '1 day',now()+interval '1 day',now()-interval '1 hour',
            now()+interval '1 hour',now()+interval '30 days',200,
            ARRAY['MEAL','DRINK'],'REPRESENTATIVE',buyer_link,'STOP_NEW_SERVICE');
        INSERT INTO revision_acceptance(agreement_id,revision,side,signer) VALUES (deal,1,'buyer',buyer_link);
        INSERT INTO revision_acceptance(agreement_id,revision,side,signer) VALUES (deal,1,'provider',owner_link);
        INSERT INTO service_session(id,agreement_id,venue_id,state,attendance,accepted_revision)
            VALUES (meal,deal,fixture_id(5000+site),'open',CASE WHEN k IN (143,144) THEN 200 ELSE 1 END,1);
        INSERT INTO cashier_shift(session_id,venue_id,venue_assignment_id)
            VALUES (meal,fixture_id(5000+site),fixture_id(9000+site)) RETURNING id INTO shift;
        IF k BETWEEN 142 AND 149 THEN CONTINUE; END IF;
        INSERT INTO service_order(session_id,reference,shift_id,quantity,unit_minor,category) VALUES (meal,'meal',shift,1,1000+k,'MEAL');
        INSERT INTO delivery_line(session_id,reference,shift_id) VALUES (meal,'meal',shift);
        INSERT INTO statement_draft(session_id,version,shift_id) VALUES (meal,1,shift);
    END LOOP;
END $$;
DROP FUNCTION fixture_id(integer);
