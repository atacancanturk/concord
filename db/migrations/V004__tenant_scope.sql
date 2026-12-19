-- Runtime identity comes from the trusted application, never from request role claims.
-- The non-login owner resolves relationships without recursive runtime policies.
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA concord FROM PUBLIC;
ALTER DEFAULT PRIVILEGES IN SCHEMA concord REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

CREATE FUNCTION actor_scope()
RETURNS TABLE(deal uuid, dinner uuid, capability business_role, delegate_id uuid)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
    WITH active_grants AS (
        SELECT g.id, g.role
        FROM membership m
        JOIN app_user u ON u.id = m.user_id AND u.active
        JOIN organization o ON o.id = m.org_id AND o.active
        JOIN role_grant g ON g.membership_id = m.id
        WHERE m.id = nullif(current_setting('concord.membership',true),'')::uuid
          AND m.user_id = nullif(current_setting('concord.actor',true),'')::uuid
          AND m.state = 'active' AND g.valid_during @> statement_timestamp()
    )
    SELECT p.agreement_id, s.id, g.role, p.id
    FROM active_grants g
    JOIN participant p ON p.grant_id = g.id
    JOIN venue v ON v.id = p.venue_id AND v.active
    LEFT JOIN service_session s ON s.agreement_id = p.agreement_id
    LEFT JOIN venue_assignment a ON a.id = p.venue_assignment_id
    WHERE p.valid_during @> statement_timestamp()
      AND (p.side = 'buyer' OR a.valid_during @> statement_timestamp())
    UNION ALL
    SELECT s.agreement_id, s.id, g.role, NULL::uuid
    FROM active_grants g
    JOIN venue_assignment a ON a.grant_id = g.id
    JOIN venue v ON v.id = a.venue_id AND v.active
    JOIN cashier_shift c ON c.venue_assignment_id = a.id
    JOIN service_session s ON s.id = c.session_id
    WHERE g.role = 'cashier' AND a.valid_during @> statement_timestamp()
      AND c.valid_during @> statement_timestamp()
$$;
REVOKE ALL ON FUNCTION actor_scope() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION actor_scope() TO concord_runtime;

-- Tables without a matching policy are private even if someone later adds a grant.
DO $$
DECLARE
    rel text;
BEGIN
    FOREACH rel IN ARRAY ARRAY['organization','app_user','membership','role_grant','venue',
        'venue_assignment','agreement','participant','service_session','cashier_shift',
        'agreement_revision','revision_acceptance','service_order','delivery_line',
        'statement_draft','draft_review','line_correction'] LOOP
        EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', rel);
    END LOOP;
END $$;

CREATE POLICY assigned_deal ON agreement FOR SELECT TO concord_runtime
    USING (id IN (SELECT deal FROM actor_scope() WHERE capability <> 'cashier'));
CREATE POLICY negotiated_terms ON agreement_revision FOR SELECT TO concord_runtime
    USING (agreement_id IN (SELECT deal FROM actor_scope() WHERE capability IN ('representative','owner')));
CREATE POLICY signature_status ON revision_acceptance FOR SELECT TO concord_runtime
    USING (agreement_id IN (SELECT deal FROM actor_scope() WHERE capability IN ('representative','owner')));
CREATE POLICY assigned_session ON service_session FOR SELECT TO concord_runtime
    USING (id IN (SELECT dinner FROM actor_scope()));
CREATE POLICY assigned_orders ON service_order FOR SELECT TO concord_runtime
    USING (session_id IN (SELECT dinner FROM actor_scope() WHERE capability <> 'organizer'));
CREATE POLICY assigned_deliveries ON delivery_line FOR SELECT TO concord_runtime
    USING (session_id IN (SELECT dinner FROM actor_scope() WHERE capability <> 'organizer'));
CREATE POLICY assigned_drafts ON statement_draft FOR SELECT TO concord_runtime
    USING (session_id IN (SELECT dinner FROM actor_scope() WHERE capability <> 'organizer'));
CREATE POLICY party_reviews ON draft_review FOR SELECT TO concord_runtime
    USING (session_id IN (SELECT dinner FROM actor_scope() WHERE capability IN ('representative','owner')));
CREATE POLICY assigned_changes ON line_correction FOR SELECT TO concord_runtime
    USING (session_id IN (SELECT dinner FROM actor_scope() WHERE capability <> 'organizer'));
CREATE POLICY buyer_review ON draft_review FOR INSERT TO concord_runtime
    WITH CHECK (side = 'buyer' AND (agreement_id,session_id,reviewer) IN
        (SELECT deal,dinner,delegate_id FROM actor_scope() WHERE capability = 'representative'));

GRANT SELECT ON agreement TO concord_runtime;
GRANT SELECT (agreement_id,revision,side,currency,ceiling_minor,mode,proposed_at)
    ON agreement_revision TO concord_runtime;
GRANT SELECT (agreement_id,revision,side,accepted_at) ON revision_acceptance TO concord_runtime;
GRANT SELECT (id,agreement_id,venue_id,state,attendance) ON service_session TO concord_runtime;
GRANT SELECT (session_id,reference,quantity,unit_minor,amount_minor,held,ordered_at)
    ON service_order TO concord_runtime;
GRANT SELECT (session_id,reference,delivered_at) ON delivery_line TO concord_runtime;
GRANT SELECT (session_id,version,actual_minor,submitted_at) ON statement_draft TO concord_runtime;
GRANT SELECT (session_id,version,verdict,reason,reviewed_at) ON draft_review TO concord_runtime;
GRANT SELECT (session_id,source_version,reference,replacement_minor,corrected_at,change_no)
    ON line_correction TO concord_runtime;
GRANT INSERT (session_id,version,agreement_id,reviewer,verdict,reason)
    ON draft_review TO concord_runtime;

-- BEFORE triggers run before WITH CHECK. Reject unrelated IDs before the
-- existing service guard can lock a row or reveal workflow state.
CREATE FUNCTION authorize_review() RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, concord, pg_temp AS $$
BEGIN
    IF current_user = 'concord_runtime' AND NOT EXISTS (
        SELECT FROM actor_scope() WHERE capability = 'representative'
        AND deal = NEW.agreement_id AND dinner = NEW.session_id AND delegate_id = NEW.reviewer
    ) THEN
        RAISE EXCEPTION 'Review denied' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION authorize_review() FROM PUBLIC;
CREATE TRIGGER authorize_before_service BEFORE INSERT ON draft_review
    FOR EACH ROW EXECUTE FUNCTION authorize_review();
-- The guard needs a session lock and private participant data. No such
-- permissions are granted to the application role itself.
ALTER FUNCTION check_service_record() SET search_path = pg_catalog, concord, pg_temp;
ALTER FUNCTION check_service_record() SECURITY DEFINER;
