-- The immutable request doubles as a transactional outbox entry.
ALTER TABLE service_session ADD COLUMN decision_version bigint NOT NULL DEFAULT 0
    CHECK (decision_version >= 0),
    ADD COLUMN approved_ceiling bigint CHECK (approved_ceiling >= 0);

CREATE TABLE overrun_request (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    session_id uuid NOT NULL,
    reference text NOT NULL,
    agreement_id uuid NOT NULL,
    revision integer NOT NULL,
    session_version bigint NOT NULL CHECK (session_version > 0),
    previous_limit bigint NOT NULL CHECK (previous_limit >= 0),
    proposed_limit bigint NOT NULL CHECK (proposed_limit > previous_limit),
    requested_at timestamptz NOT NULL,
    deadline timestamptz NOT NULL CHECK (deadline > requested_at),
    UNIQUE(session_id,reference),
    UNIQUE(session_id,session_version),
    FOREIGN KEY (session_id,reference) REFERENCES service_order,
    FOREIGN KEY (session_id,agreement_id) REFERENCES service_session(id,agreement_id),
    FOREIGN KEY (agreement_id,revision) REFERENCES agreement_revision
);
CREATE TABLE overrun_response (
    request_id uuid PRIMARY KEY REFERENCES overrun_request,
    signer uuid NOT NULL REFERENCES participant,
    approve boolean NOT NULL,
    outcome text NOT NULL CHECK (outcome IN ('APPROVED','DENIED','LATE_REVIEW')),
    answered_at timestamptz NOT NULL,
    CHECK (outcome = 'LATE_REVIEW' OR approve = (outcome = 'APPROVED'))
);
CREATE TABLE notice_attempt (
    request_id uuid REFERENCES overrun_request,
    attempt integer CHECK (attempt BETWEEN 1 AND 3),
    delivered boolean NOT NULL,
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (request_id,attempt)
);
CREATE UNIQUE INDEX one_receipt ON notice_attempt(request_id) WHERE delivered;
DO $$
DECLARE rel text;
BEGIN
    FOREACH rel IN ARRAY ARRAY['overrun_request','overrun_response','notice_attempt'] LOOP
        EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY',rel);
        EXECUTE format('CREATE TRIGGER immutable_history BEFORE UPDATE OR DELETE OR TRUNCATE ON %I
            FOR EACH STATEMENT EXECUTE FUNCTION reject_history_edit()',rel);
    END LOOP;
END $$;

-- Buyer inbox and transport both require the pinned representative.
CREATE FUNCTION buyer_notices(meal_id uuid)
RETURNS TABLE(notice_id uuid, order_key text, rev integer, expected_version bigint,
    currency_code text, fallback text, old_limit bigint, new_limit bigint,
    expires_at timestamptz, status text, attempts integer, received boolean)
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
    SELECT q.id,q.reference,q.revision,q.session_version,r.currency,r.mode,
        q.previous_limit,q.proposed_limit,q.deadline,
        CASE WHEN a.outcome IS NOT NULL THEN a.outcome
             WHEN s.state <> 'open' THEN 'CLOSED_REVIEW'
             WHEN clock_timestamp() >= q.deadline THEN 'EXPIRED'
             WHEN s.decision_version <> q.session_version THEN 'STALE'
             ELSE 'PENDING' END,
        (SELECT count(*)::integer FROM notice_attempt t WHERE t.request_id=q.id),
        EXISTS (SELECT FROM notice_attempt t WHERE t.request_id=q.id AND delivered)
    FROM overrun_request q JOIN service_session s ON s.id=q.session_id
    JOIN agreement_revision r ON r.agreement_id=q.agreement_id AND r.revision=q.revision
    LEFT JOIN overrun_response a ON a.request_id=q.id
    WHERE q.session_id=meal_id AND EXISTS (SELECT FROM actor_scope()
        WHERE dinner=meal_id AND capability='representative' AND delegate_id=r.decision_contact)
    ORDER BY q.session_version
$$;

CREATE FUNCTION lock_notice(meal_id uuid, token uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
BEGIN
    IF NOT EXISTS (SELECT FROM buyer_notices(meal_id) WHERE notice_id=token) THEN
        RAISE EXCEPTION 'Notice denied' USING ERRCODE='42501';
    END IF;
    PERFORM 1 FROM service_session WHERE id=meal_id FOR UPDATE;
    PERFORM require_contact(q.agreement_id,r.decision_contact,clock_timestamp())
        FROM overrun_request q JOIN agreement_revision r
        ON r.agreement_id=q.agreement_id AND r.revision=q.revision WHERE q.id=token;
END $$;

CREATE FUNCTION answer_notice(meal_id uuid, token uuid, expected_rev integer,
    expected_version bigint, consent boolean) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    n record;
    prior boolean;
    result text;
    instant timestamptz;
BEGIN
    PERFORM lock_notice(meal_id,token);
    SELECT * INTO STRICT n FROM buyer_notices(meal_id) WHERE notice_id=token;
    IF expected_rev IS DISTINCT FROM n.rev OR expected_version IS DISTINCT FROM n.expected_version
       OR consent IS NULL THEN RAISE EXCEPTION 'Mismatched response' USING ERRCODE='23514'; END IF;
    SELECT approve INTO prior FROM overrun_response WHERE request_id=token;
    IF FOUND THEN
        IF prior <> consent THEN RAISE EXCEPTION 'Conflicting response' USING ERRCODE='23505'; END IF;
        RETURN n.status;
    END IF;
    instant := clock_timestamp();
    result := CASE WHEN n.status <> 'PENDING' OR instant >= n.expires_at THEN 'LATE_REVIEW'
                   WHEN consent THEN 'APPROVED' ELSE 'DENIED' END;
    INSERT INTO overrun_response(request_id,signer,approve,outcome,answered_at)
        SELECT token,r.decision_contact,consent,result,instant
        FROM overrun_request q JOIN agreement_revision r ON r.agreement_id=q.agreement_id
          AND r.revision=q.revision WHERE q.id=token;
    IF result <> 'LATE_REVIEW' THEN
        UPDATE service_session SET decision_version=decision_version+1,
            approved_ceiling=CASE WHEN consent THEN n.new_limit ELSE approved_ceiling END
            WHERE id=meal_id;
    END IF;
    RETURN result;
END $$;

-- Test transport only. The caller holds the session lock across the local callback.
CREATE FUNCTION prepare_attempt(meal_id uuid, token uuid) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE next_attempt integer;
BEGIN
    PERFORM lock_notice(meal_id,token);
    SELECT attempts+1 INTO next_attempt FROM buyer_notices(meal_id)
        WHERE notice_id=token AND status='PENDING' AND NOT received AND attempts<3;
    RETURN coalesce(next_attempt,0);
END $$;
CREATE FUNCTION finish_attempt(meal_id uuid, token uuid, seq integer, success boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
BEGIN
    PERFORM lock_notice(meal_id,token);
    IF NOT EXISTS (SELECT FROM buyer_notices(meal_id) WHERE notice_id=token
        AND NOT received AND attempts+1=seq AND status IN ('PENDING','EXPIRED')) THEN
        RAISE EXCEPTION 'Invalid attempt' USING ERRCODE='23514';
    END IF;
    INSERT INTO notice_attempt(request_id,attempt,delivered) VALUES (token,seq,success);
END $$;

-- Preserve V006 retry semantics and enqueue only on first insert.
CREATE OR REPLACE FUNCTION record_order(target uuid, order_key text, units integer, price bigint,
                             product_group text, served boolean)
RETURNS TABLE(pinned_revision integer, line_minor bigint, projected bigint,
              on_hold boolean, exceptional boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    staff uuid;
    meal service_session%ROWTYPE;
    terms agreement_revision%ROWTYPE;
    previous service_order%ROWTYPE;
    consumed bigint;
    ceiling_now bigint;
    placed timestamptz;
    needs_permission boolean;
BEGIN
    IF active_cashier(target) IS NULL THEN
        RAISE EXCEPTION 'Order denied' USING ERRCODE = '42501';
    END IF;
    -- Subsequent statements need fresh snapshots after waiting on another writer.
    IF current_setting('transaction_isolation') <> 'read committed' THEN
        RAISE EXCEPTION 'Orders require read committed' USING ERRCODE = '25000';
    END IF;
    SELECT * INTO STRICT meal FROM service_session WHERE id = target FOR UPDATE;
    staff := active_cashier(target);
    IF staff IS NULL THEN RAISE EXCEPTION 'Order denied' USING ERRCODE = '42501'; END IF;
    pinned_revision := meal.accepted_revision;
    SELECT * INTO previous FROM service_order WHERE session_id = target AND reference = order_key;
    IF FOUND THEN
        IF previous.projected_minor IS NULL OR
           (previous.shift_id, previous.quantity, previous.unit_minor, previous.category, previous.reported_served)
            IS DISTINCT FROM (staff, units, price, product_group, served) THEN
            RAISE EXCEPTION 'Order reference conflict' USING ERRCODE = '23505';
        END IF;
        RETURN QUERY SELECT pinned_revision, previous.amount_minor, previous.projected_minor,
                            previous.held, previous.prior_approval_exception;
        RETURN;
    END IF;
    IF meal.state <> 'open' OR served IS NULL OR units IS NULL OR units <= 0
       OR price IS NULL OR price < 0 THEN
        RAISE EXCEPTION 'Invalid order or closed session' USING ERRCODE = '23514';
    END IF;

    SELECT * INTO STRICT terms FROM agreement_revision
        WHERE agreement_id = meal.agreement_id AND revision = pinned_revision;
    SELECT coalesce(sum(o.amount_minor),0) INTO consumed
        FROM delivery_line d JOIN service_order o USING (session_id,reference)
        WHERE d.session_id = target;
    line_minor := units::bigint * price;
    projected := consumed + line_minor;
    ceiling_now := coalesce(meal.approved_ceiling,terms.ceiling_minor);
    needs_permission := terms.mode = 'REQUIRE_PRIOR_APPROVAL' AND projected > ceiling_now;
    on_hold := needs_permission AND NOT served;
    exceptional := needs_permission AND served;

    -- Existing triggers enforce the window, category and service state.
    INSERT INTO service_order(session_id,reference,shift_id,quantity,unit_minor,category,held,
                              reported_served,projected_minor,prior_approval_exception)
        VALUES (target,order_key,staff,units,price,product_group,on_hold,served,projected,exceptional)
        RETURNING ordered_at INTO placed;
    UPDATE service_session SET decision_version=decision_version+1 WHERE id=target;
    IF projected > ceiling_now THEN
        INSERT INTO overrun_request(session_id,reference,agreement_id,revision,session_version,
            previous_limit,proposed_limit,requested_at,deadline)
        VALUES (target,order_key,meal.agreement_id,pinned_revision,meal.decision_version+1,
            ceiling_now,projected,placed,least(placed+interval '15 minutes',terms.service_end));
    END IF;
    IF NOT on_hold THEN
        INSERT INTO delivery_line(session_id,reference,shift_id) VALUES (target,order_key,staff);
    END IF;
    RETURN NEXT;
END $$;

-- Preserve V003 service checks and V004 execution privileges.
CREATE OR REPLACE FUNCTION check_service_record() RETURNS trigger LANGUAGE plpgsql
SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    phase text;
    latest integer;
BEGIN
    SELECT state INTO phase FROM service_session WHERE id = NEW.session_id FOR UPDATE;
    IF phase IS NULL OR phase = 'pending' THEN
        RAISE EXCEPTION 'Service not started' USING ERRCODE = '23514';
    END IF;
    SELECT coalesce(max(version),0) INTO latest FROM statement_draft WHERE session_id = NEW.session_id;
    IF TG_TABLE_NAME = 'draft_review' THEN
        IF NEW.version <> latest OR NOT EXISTS (
            SELECT FROM participant p WHERE p.id = NEW.reviewer AND p.role = 'representative'
        ) THEN RAISE EXCEPTION 'Invalid draft review' USING ERRCODE = '23514'; END IF;
    ELSIF TG_TABLE_NAME = 'line_correction' THEN
        IF NEW.source_version <> latest OR NOT EXISTS (
            SELECT FROM draft_review WHERE session_id = NEW.session_id AND version = latest
                AND verdict IN ('DISPUTED','CORRECTION_REQUESTED')
        ) THEN RAISE EXCEPTION 'Correction requires open review' USING ERRCODE = '23514'; END IF;
    ELSIF TG_TABLE_NAME = 'statement_draft' THEN
        IF NEW.version <> latest + 1 OR (latest = 0 AND phase <> 'open') OR
           (latest > 0 AND NOT EXISTS (SELECT FROM line_correction
                WHERE session_id = NEW.session_id AND source_version = latest)) THEN
            RAISE EXCEPTION 'Invalid draft sequence' USING ERRCODE = '23514';
        END IF;
        SELECT coalesce(sum(amount_minor),0) INTO NEW.actual_minor FROM draft_lines(NEW.session_id, NEW.version);
    ELSE
        IF phase <> 'open' OR latest > 0 THEN
            RAISE EXCEPTION 'Service already closed' USING ERRCODE = '23514';
        END IF;
        IF TG_TABLE_NAME = 'delivery_line' AND EXISTS (SELECT FROM service_order
            WHERE session_id = NEW.session_id AND reference = NEW.reference AND held)
            AND NOT EXISTS (SELECT FROM overrun_request q JOIN overrun_response a ON a.request_id=q.id
                WHERE q.session_id=NEW.session_id AND q.reference=NEW.reference AND a.outcome='APPROVED') THEN
            RAISE EXCEPTION 'Held order requires approval' USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN NEW;
END $$;

-- Consent changes only the ceiling. A cashier must separately report fulfillment.
CREATE FUNCTION fulfill_approved(meal_id uuid, order_key text) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    staff uuid;
    meal service_session%ROWTYPE;
    line_cost bigint;
    actual bigint;
BEGIN
    IF active_cashier(meal_id) IS NULL THEN RAISE EXCEPTION 'Denied' USING ERRCODE='42501'; END IF;
    SELECT * INTO STRICT meal FROM service_session WHERE id=meal_id FOR UPDATE;
    staff := active_cashier(meal_id);
    IF staff IS NULL THEN RAISE EXCEPTION 'Denied' USING ERRCODE='42501'; END IF;
    SELECT o.amount_minor INTO line_cost FROM service_order o
        JOIN overrun_request q USING(session_id,reference)
        JOIN overrun_response a ON a.request_id=q.id AND a.outcome='APPROVED'
        WHERE o.session_id=meal_id AND o.reference=order_key AND o.held;
    IF NOT FOUND THEN RAISE EXCEPTION 'Approval required' USING ERRCODE='23514'; END IF;
    IF EXISTS (SELECT FROM delivery_line WHERE session_id=meal_id AND reference=order_key) THEN
        RETURN false;
    END IF;
    SELECT coalesce(sum(o.amount_minor),0) INTO actual FROM delivery_line d
        JOIN service_order o USING(session_id,reference) WHERE d.session_id=meal_id;
    IF meal.state <> 'open' OR meal.approved_ceiling IS NULL OR actual+line_cost > meal.approved_ceiling
       OR NOT EXISTS (SELECT FROM agreement_revision WHERE agreement_id=meal.agreement_id
            AND revision=meal.accepted_revision AND clock_timestamp() < service_end) THEN
        RAISE EXCEPTION 'Fulfillment requires review' USING ERRCODE='23514';
    END IF;
    INSERT INTO delivery_line(session_id,reference,shift_id) VALUES (meal_id,order_key,staff);
    UPDATE service_session SET decision_version=decision_version+1 WHERE id=meal_id;
    RETURN true;
END $$;

REVOKE EXECUTE ON FUNCTION buyer_notices,lock_notice,answer_notice,prepare_attempt,finish_attempt,
    fulfill_approved FROM PUBLIC;
GRANT EXECUTE ON FUNCTION buyer_notices,answer_notice,prepare_attempt,finish_attempt,
    fulfill_approved TO concord_runtime;
CREATE FUNCTION service_balance(meal_id uuid)
RETURNS TABLE(actual_minor bigint, effective_limit bigint, fallback text)
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
    SELECT (SELECT coalesce(sum(o.amount_minor),0)::bigint
        FROM delivery_line d JOIN service_order o USING(session_id,reference)
        WHERE d.session_id=s.id), coalesce(s.approved_ceiling,r.ceiling_minor),r.mode
    FROM service_session s JOIN agreement_revision r
        ON r.agreement_id=s.agreement_id AND r.revision=s.accepted_revision
    WHERE s.id=meal_id AND EXISTS (SELECT FROM actor_scope() WHERE dinner=s.id
        AND capability IN ('representative','owner'))
$$;
REVOKE EXECUTE ON FUNCTION service_balance FROM PUBLIC;
GRANT EXECUTE ON FUNCTION service_balance TO concord_runtime;
