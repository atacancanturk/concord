-- Leave historical records untouched. A legacy row cannot acquire new consent.
ALTER TABLE agreement_revision
    ADD COLUMN valid_from timestamptz,
    ADD COLUMN valid_until timestamptz,
    ADD COLUMN service_start timestamptz,
    ADD COLUMN service_end timestamptz,
    ADD COLUMN payment_due timestamptz,
    ADD COLUMN planned_count integer,
    ADD COLUMN categories text[],
    ADD COLUMN verification text,
    ADD COLUMN decision_contact uuid,
    ADD COLUMN expiry_action text;
ALTER TABLE agreement_revision
    ADD FOREIGN KEY (decision_contact) REFERENCES participant(id),
    ADD CONSTRAINT complete_revision CHECK (
        valid_from IS NOT NULL AND valid_until IS NOT NULL AND service_start IS NOT NULL
        AND service_end IS NOT NULL AND payment_due IS NOT NULL
        AND isfinite(valid_from) AND isfinite(payment_due)
        AND valid_from <= service_start AND service_start < service_end
        AND service_end <= valid_until AND isfinite(valid_until) AND payment_due >= service_end
        AND planned_count IS NOT NULL AND planned_count > 0
        AND categories IS NOT NULL AND cardinality(categories) > 0 AND array_ndims(categories) = 1
        AND verification IS NOT NULL AND verification IN ('REPRESENTATIVE','INVITATION')
        AND decision_contact IS NOT NULL
        AND expiry_action IS NOT NULL AND expiry_action = 'STOP_NEW_SERVICE'
    ) NOT VALID;

CREATE FUNCTION require_contact(target uuid, contact uuid, at_time timestamptz)
RETURNS void LANGUAGE plpgsql SET search_path = pg_catalog, concord, pg_temp AS $$
BEGIN
    IF NOT EXISTS (
        SELECT FROM participant p JOIN role_grant g ON g.id = p.grant_id
        JOIN membership m ON m.id = g.membership_id AND m.state = 'active'
        JOIN app_user u ON u.id = m.user_id AND u.active
        JOIN organization o ON o.id = m.org_id AND o.active
        WHERE p.id = contact AND p.agreement_id = target AND p.side = 'buyer'
          AND p.role = 'representative' AND p.valid_during @> at_time AND g.valid_during @> at_time
    ) THEN RAISE EXCEPTION 'Invalid decision contact' USING ERRCODE = '23514'; END IF;
END $$;

-- Alphabetically after proposal_guard / signature_guard: V003 has locked the deal.
CREATE FUNCTION validate_terms() RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    terms agreement_revision%ROWTYPE;
    instant timestamptz := clock_timestamp();
BEGIN
    IF TG_TABLE_NAME = 'agreement_revision' THEN
        NEW.proposed_at := instant;
        IF NEW.service_end <= instant OR cardinality(NEW.categories) <>
           (SELECT count(DISTINCT code) FROM unnest(NEW.categories) code
            WHERE code COLLATE "C" ~ '^[A-Z][A-Z0-9_]{0,31}$') THEN
            RAISE EXCEPTION 'Expired proposal or invalid categories' USING ERRCODE = '23514';
        END IF;
        PERFORM require_contact(NEW.agreement_id, NEW.decision_contact, instant);
    ELSE
        SELECT * INTO STRICT terms FROM agreement_revision
            WHERE agreement_id = NEW.agreement_id AND revision = NEW.revision;
        IF terms.valid_from IS NULL OR instant < terms.valid_from OR instant >= terms.service_end
           OR (NEW.side = 'buyer' AND NEW.signer <> terms.decision_contact) THEN
            RAISE EXCEPTION 'Invalid signature time or signer' USING ERRCODE = '23514';
        END IF;
        PERFORM require_contact(NEW.agreement_id, terms.decision_contact, instant);
        NEW.accepted_at := instant;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER terms_guard BEFORE INSERT ON agreement_revision
    FOR EACH ROW EXECUTE FUNCTION validate_terms();
CREATE TRIGGER terms_guard BEFORE INSERT ON revision_acceptance
    FOR EACH ROW EXECUTE FUNCTION validate_terms();

ALTER TABLE service_order ADD COLUMN category text;
CREATE FUNCTION enforce_service_window() RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    terms agreement_revision%ROWTYPE;
    instant timestamptz := clock_timestamp();
BEGIN
    IF TG_TABLE_NAME = 'service_session' THEN
        IF NEW.state = 'pending' OR (TG_OP = 'UPDATE' AND OLD.state <> 'pending') THEN RETURN NEW; END IF;
        SELECT * INTO STRICT terms FROM agreement_revision
            WHERE agreement_id = NEW.agreement_id AND revision = NEW.accepted_revision;
        PERFORM require_contact(terms.agreement_id, terms.decision_contact, instant);
    ELSE
        SELECT r.* INTO STRICT terms FROM agreement_revision r JOIN service_session s
            ON s.agreement_id = r.agreement_id AND s.accepted_revision = r.revision
            WHERE s.id = NEW.session_id;
        IF NEW.category IS NULL OR NOT (NEW.category = ANY(terms.categories)) THEN
            RAISE EXCEPTION 'Category not permitted' USING ERRCODE = '23514';
        END IF;
        NEW.ordered_at := instant;
    END IF;
    IF terms.service_start IS NULL OR instant < terms.service_start OR instant >= terms.service_end THEN
        RAISE EXCEPTION 'Outside service window' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER window_guard BEFORE INSERT OR UPDATE ON service_session
    FOR EACH ROW EXECUTE FUNCTION enforce_service_window();
CREATE TRIGGER window_guard BEFORE INSERT ON service_order
    FOR EACH ROW EXECUTE FUNCTION enforce_service_window();

GRANT SELECT (valid_from,valid_until,service_start,service_end,payment_due,planned_count,
    categories,verification,decision_contact,expiry_action) ON agreement_revision TO concord_runtime;
GRANT SELECT (category) ON service_order TO concord_runtime;

-- Resolve the signing identity from the transaction, never from command parameters.
CREATE FUNCTION submit_terms(target uuid, expected integer, starts timestamptz, expires timestamptz,
    opens timestamptz, ends timestamptz, due timestamptz, people integer, money text,
    amount bigint, policy text, allowed text[], method text, contact uuid, expiry text)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    delegate uuid;
    party text;
BEGIN
    SELECT delegate_id, CASE WHEN capability = 'owner' THEN 'provider' ELSE 'buyer' END
        INTO delegate, party FROM actor_scope() WHERE deal = target AND
        (capability IN ('owner','representative') OR (capability = 'organizer' AND expected = 0))
        ORDER BY capability = 'organizer', delegate_id LIMIT 1;
    IF delegate IS NULL THEN RAISE EXCEPTION 'Denied' USING ERRCODE = '42501'; END IF;
    INSERT INTO agreement_revision(agreement_id,revision,proposer,side,valid_from,valid_until,
        service_start,service_end,payment_due,planned_count,currency,ceiling_minor,mode,categories,
        verification,decision_contact,expiry_action)
    VALUES (target,expected+1,delegate,party,starts,expires,opens,ends,due,people,money,amount,
        policy,allowed,method,contact,expiry);
    RETURN expected+1;
END $$;

CREATE FUNCTION sign_terms(target uuid, expected integer) RETURNS void LANGUAGE plpgsql
SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    delegate uuid;
    party text;
BEGIN
    SELECT delegate_id, CASE WHEN capability = 'owner' THEN 'provider' ELSE 'buyer' END
        INTO delegate, party FROM actor_scope() WHERE deal = target AND
        (capability = 'owner' OR (capability = 'representative' AND delegate_id =
            (SELECT decision_contact FROM agreement_revision WHERE agreement_id = target AND revision = expected)))
        ORDER BY delegate_id LIMIT 1;
    IF delegate IS NULL THEN RAISE EXCEPTION 'Denied' USING ERRCODE = '42501'; END IF;
    INSERT INTO revision_acceptance(agreement_id,revision,side,signer)
        VALUES (target,expected,party,delegate);
END $$;

REVOKE EXECUTE ON FUNCTION require_contact, validate_terms, enforce_service_window, submit_terms, sign_terms FROM PUBLIC;
GRANT EXECUTE ON FUNCTION submit_terms, sign_terms TO concord_runtime;
