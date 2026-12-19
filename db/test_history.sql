-- Extend the isolated 2.2 fixture. Never execute this on the development volume.
SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
DO $$
DECLARE
    deal agreement%ROWTYPE;
    dinner uuid;
    staff uuid;
    actor uuid;
    member uuid;
    capability uuid;
    location_id uuid;
    buyer uuid;
    supplier uuid;
BEGIN
    SELECT * INTO STRICT deal FROM agreement;
    SELECT id INTO STRICT dinner FROM service_session;
    SELECT id INTO STRICT staff FROM cashier_shift;
    INSERT INTO app_user(issuer,subject) VALUES ('synthetic','buyer') RETURNING id INTO actor;
    INSERT INTO membership(user_id,org_id,state) VALUES (actor,deal.buyer_org_id,'active') RETURNING id INTO member;
    INSERT INTO role_grant(membership_id,org_id,role) VALUES (member,deal.buyer_org_id,'representative')
        RETURNING id INTO capability;
    INSERT INTO participant(agreement_id,venue_id,grant_id,org_id,role,side)
        VALUES (deal.id,deal.venue_id,capability,deal.buyer_org_id,'representative','buyer') RETURNING id INTO buyer;
    INSERT INTO app_user(issuer,subject) VALUES ('synthetic','owner') RETURNING id INTO actor;
    INSERT INTO membership(user_id,org_id,state) VALUES (actor,deal.provider_org_id,'active') RETURNING id INTO member;
    INSERT INTO role_grant(membership_id,org_id,role) VALUES (member,deal.provider_org_id,'owner')
        RETURNING id INTO capability;
    INSERT INTO venue_assignment(grant_id,provider_org_id,role,venue_id)
        VALUES (capability,deal.provider_org_id,'owner',deal.venue_id) RETURNING id INTO location_id;
    INSERT INTO participant(agreement_id,venue_id,grant_id,org_id,role,side,venue_assignment_id)
        VALUES (deal.id,deal.venue_id,capability,deal.provider_org_id,'owner','provider',location_id) RETURNING id INTO supplier;
    BEGIN
        INSERT INTO agreement_revision(agreement_id,revision,proposer,side,ceiling_minor,mode)
            VALUES (deal.id,1,buyer,'buyer',100000,'REVIEW_TOTAL');
        RAISE EXCEPTION 'Incomplete terms accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO agreement_revision(agreement_id,revision,proposer,side,ceiling_minor,mode,
            valid_from,valid_until,service_start,service_end,payment_due,planned_count,
            categories,verification,decision_contact,expiry_action)
        VALUES (deal.id,1,buyer,'buyer',100000,'REVIEW_TOTAL',
            now(),now()+interval '1 day',now(),now()+interval '1 hour',now(),200,
            ARRAY['MEAL'],'REPRESENTATIVE',buyer,'STOP_NEW_SERVICE');
        RAISE EXCEPTION 'Payment due before service end';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO agreement_revision(agreement_id,revision,proposer,side,ceiling_minor,mode,
            valid_from,valid_until,service_start,service_end,payment_due,planned_count,
            categories,verification,decision_contact,expiry_action)
        VALUES (deal.id,1,buyer,'buyer',100000,'REVIEW_TOTAL',
            now()-interval '1 day',now()+interval '1 day',now()-interval '1 hour',
            now()+interval '1 hour',now()+interval '30 days',200,
            ARRAY['MEAL','DRINK'],'REPRESENTATIVE',buyer,'STOP_NEW_SERVICE');
    INSERT INTO revision_acceptance(agreement_id,revision,side,signer) VALUES (deal.id,1,'buyer',buyer);
    INSERT INTO agreement_revision(agreement_id,revision,proposer,side,ceiling_minor,mode,
            valid_from,valid_until,service_start,service_end,payment_due,planned_count,
            categories,verification,decision_contact,expiry_action)
        VALUES (deal.id,2,supplier,'provider',100000,'REQUIRE_PRIOR_APPROVAL',
            now()-interval '1 day',now()+interval '1 day',now()-interval '1 hour',
            now()+interval '1 hour',now()+interval '30 days',200,
            ARRAY['MEAL','DRINK'],'REPRESENTATIVE',buyer,'STOP_NEW_SERVICE');
    BEGIN
        INSERT INTO revision_acceptance(agreement_id,revision,side,signer) VALUES (deal.id,1,'provider',supplier);
        RAISE EXCEPTION 'Accepted superseded terms';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO revision_acceptance(agreement_id,revision,side,signer) VALUES (deal.id,2,'provider',supplier);
    BEGIN
        UPDATE service_session SET accepted_revision=2, attendance=2, state='open' WHERE id=dinner;
        RAISE EXCEPTION 'Mixed approvals opened service';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO revision_acceptance(agreement_id,revision,side,signer) VALUES (deal.id,2,'buyer',buyer);
    UPDATE service_session SET accepted_revision=2, attendance=2, state='open' WHERE id=dinner;
    BEGIN
        INSERT INTO service_order(session_id,reference,shift_id,quantity,unit_minor,category)
            VALUES (dinner,'extra',staff,1,10,'OTHER');
        RAISE EXCEPTION 'Unapproved category accepted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO service_order(session_id,reference,shift_id,quantity,unit_minor,held,category)
        VALUES (dinner,'main',staff,2,40000,false,'MEAL'),(dinner,'drinks',staff,2,10000,false,'DRINK'),
               (dinner,'held',staff,1,5000,true,'MEAL');
    INSERT INTO delivery_line(session_id,reference,shift_id) VALUES (dinner,'main',staff),(dinner,'drinks',staff);
    BEGIN
        INSERT INTO delivery_line(session_id,reference,shift_id) VALUES (dinner,'held',staff);
        RAISE EXCEPTION 'Held order charged';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO delivery_line(session_id,reference,shift_id) VALUES (dinner,'main',staff);
        RAISE EXCEPTION 'Delivery duplicated';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    INSERT INTO statement_draft(session_id,version,shift_id) VALUES (dinner,1,staff);
    BEGIN
        UPDATE statement_draft SET actual_minor=1 WHERE session_id=dinner;
        RAISE EXCEPTION 'Draft overwritten';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    INSERT INTO draft_review(session_id,version,agreement_id,reviewer,verdict,reason)
        VALUES (dinner,1,deal.id,buyer,'DISPUTED','One drink delivered');
    INSERT INTO line_correction(session_id,source_version,reference,shift_id,replacement_minor,reason)
        VALUES (dinner,1,'drinks',staff,10000,'Confirmed one drink');
    INSERT INTO statement_draft(session_id,version,shift_id) VALUES (dinner,2,staff);
    INSERT INTO draft_review(session_id,version,agreement_id,reviewer,verdict)
        VALUES (dinner,2,deal.id,buyer,'ACCEPTED');
    BEGIN
        INSERT INTO line_correction(session_id,source_version,reference,shift_id,replacement_minor,reason)
            VALUES (dinner,2,'main',staff,1,'Invalid edit');
        RAISE EXCEPTION 'Corrected an accepted statement';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        DELETE FROM revision_acceptance WHERE agreement_id=deal.id;
        RAISE EXCEPTION 'Evidence deleted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
END $$;
