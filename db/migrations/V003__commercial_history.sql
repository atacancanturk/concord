-- Append-only commercial records. Runtime privileges follow with row policies in 2.4.
ALTER TABLE participant ADD UNIQUE (agreement_id, id, side);
ALTER TABLE cashier_shift ADD UNIQUE (session_id, id);
ALTER TABLE service_session ADD UNIQUE (id, agreement_id);

CREATE TABLE agreement_revision (
    agreement_id uuid REFERENCES agreement,
    revision integer CHECK (revision > 0),
    proposer uuid NOT NULL,
    side text NOT NULL,
    currency text NOT NULL DEFAULT 'TRY' CHECK (currency = 'TRY'),
    ceiling_minor bigint NOT NULL CHECK (ceiling_minor >= 0),
    mode text NOT NULL CHECK (mode IN ('REVIEW_EXCESS','REVIEW_TOTAL','REQUIRE_PRIOR_APPROVAL')),
    proposed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (agreement_id, revision),
    FOREIGN KEY (agreement_id, proposer, side) REFERENCES participant(agreement_id, id, side)
);

CREATE TABLE revision_acceptance (
    agreement_id uuid,
    revision integer,
    side text CHECK (side IN ('buyer','provider')),
    signer uuid NOT NULL,
    membership_id uuid NOT NULL REFERENCES membership,
    user_id uuid NOT NULL REFERENCES app_user,
    accepted_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (agreement_id, revision, side),
    UNIQUE (agreement_id, revision, user_id),
    FOREIGN KEY (agreement_id, revision) REFERENCES agreement_revision,
    FOREIGN KEY (agreement_id, signer, side) REFERENCES participant(agreement_id, id, side)
);

CREATE FUNCTION check_negotiation() RETURNS trigger LANGUAGE plpgsql
SET search_path = concord, pg_catalog AS $$
DECLARE
    latest integer;
    actor uuid;
    identity_row record;
BEGIN
    PERFORM 1 FROM agreement WHERE id = NEW.agreement_id AND state = 'proposed' FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Negotiation closed' USING ERRCODE = '23514'; END IF;
    SELECT coalesce(max(revision),0) INTO latest FROM agreement_revision WHERE agreement_id = NEW.agreement_id;
    IF TG_TABLE_NAME = 'agreement_revision' THEN
        IF NEW.revision <> latest + 1 OR (latest = 0 AND NEW.side <> 'buyer') THEN
            RAISE EXCEPTION 'Invalid proposal sequence' USING ERRCODE = '23514';
        END IF;
        actor := NEW.proposer;
    ELSE
        IF NEW.revision <> latest THEN RAISE EXCEPTION 'Stale acceptance' USING ERRCODE = '23514'; END IF;
        actor := NEW.signer;
    END IF;
    SELECT m.id, m.user_id, p.role INTO identity_row
    FROM participant p JOIN role_grant g ON g.id = p.grant_id
    JOIN membership m ON m.id = g.membership_id
    JOIN app_user u ON u.id = m.user_id
    JOIN organization o ON o.id = m.org_id
    WHERE p.id = actor AND p.agreement_id = NEW.agreement_id AND p.side = NEW.side
      AND m.state = 'active' AND u.active AND o.active
      AND p.valid_during @> statement_timestamp() AND g.valid_during @> statement_timestamp()
      AND (p.side = 'buyer' OR EXISTS (SELECT FROM venue_assignment v
          WHERE v.id = p.venue_assignment_id AND v.valid_during @> statement_timestamp()));
    IF NOT FOUND OR (identity_row.role = 'organizer' AND
        (TG_TABLE_NAME = 'revision_acceptance' OR latest > 0)) THEN
        RAISE EXCEPTION 'Invalid participant' USING ERRCODE = '23514';
    END IF;
    IF TG_TABLE_NAME = 'revision_acceptance' THEN
        NEW.membership_id := identity_row.id;
        NEW.user_id := identity_row.user_id;
        NEW.accepted_at := clock_timestamp();
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER proposal_guard BEFORE INSERT ON agreement_revision
    FOR EACH ROW EXECUTE FUNCTION check_negotiation();
CREATE TRIGGER signature_guard BEFORE INSERT ON revision_acceptance
    FOR EACH ROW EXECUTE FUNCTION check_negotiation();

CREATE FUNCTION activate_revision() RETURNS trigger LANGUAGE plpgsql
SET search_path = concord, pg_catalog AS $$
BEGIN
    IF (SELECT count(*) FROM revision_acceptance
        WHERE agreement_id = NEW.agreement_id AND revision = NEW.revision) = 2 THEN
        UPDATE agreement SET state = 'accepted' WHERE id = NEW.agreement_id;
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER bilateral_consent AFTER INSERT ON revision_acceptance
    FOR EACH ROW EXECUTE FUNCTION activate_revision();

ALTER TABLE service_session
    ADD FOREIGN KEY (agreement_id, accepted_revision) REFERENCES agreement_revision,
    ADD COLUMN attendance integer CHECK (attendance > 0),
    ADD CHECK (state = 'pending' OR attendance IS NOT NULL);
CREATE FUNCTION pin_session() RETURNS trigger LANGUAGE plpgsql
SET search_path = concord, pg_catalog AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND (NEW.agreement_id <> OLD.agreement_id OR
       (OLD.state <> 'pending' AND (NEW.accepted_revision IS DISTINCT FROM OLD.accepted_revision
         OR NEW.attendance IS DISTINCT FROM OLD.attendance OR NEW.state = 'pending'))
       OR (OLD.state = 'closed' AND NEW.state <> 'closed')) THEN
        RAISE EXCEPTION 'Session is pinned' USING ERRCODE = '23514';
    END IF;
    IF NEW.accepted_revision IS NOT NULL AND (SELECT count(*) FROM revision_acceptance
        WHERE agreement_id = NEW.agreement_id AND revision = NEW.accepted_revision) <> 2 THEN
        RAISE EXCEPTION 'Both signatures required' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER session_guard BEFORE INSERT OR UPDATE ON service_session
    FOR EACH ROW EXECUTE FUNCTION pin_session();

CREATE TABLE service_order (
    session_id uuid,
    reference text CHECK (reference ~ '^[A-Za-z0-9_-]{1,64}$'),
    shift_id uuid NOT NULL,
    quantity integer NOT NULL CHECK (quantity > 0),
    unit_minor bigint NOT NULL CHECK (unit_minor >= 0),
    amount_minor bigint GENERATED ALWAYS AS (quantity::bigint * unit_minor) STORED,
    held boolean NOT NULL DEFAULT false,
    ordered_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (session_id, reference),
    FOREIGN KEY (session_id, shift_id) REFERENCES cashier_shift(session_id, id)
);
CREATE TABLE delivery_line (
    session_id uuid,
    reference text,
    shift_id uuid NOT NULL,
    delivered_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (session_id, reference),
    FOREIGN KEY (session_id, reference) REFERENCES service_order,
    FOREIGN KEY (session_id, shift_id) REFERENCES cashier_shift(session_id, id)
);
CREATE TABLE statement_draft (
    session_id uuid,
    version integer CHECK (version > 0),
    shift_id uuid NOT NULL,
    actual_minor bigint NOT NULL CHECK (actual_minor >= 0),
    submitted_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (session_id, version),
    FOREIGN KEY (session_id, shift_id) REFERENCES cashier_shift(session_id, id)
);
CREATE TABLE draft_review (
    session_id uuid,
    version integer,
    agreement_id uuid NOT NULL,
    reviewer uuid NOT NULL,
    side text NOT NULL DEFAULT 'buyer' CHECK (side = 'buyer'),
    verdict text NOT NULL CHECK (verdict IN ('ACCEPTED','DISPUTED','CORRECTION_REQUESTED')),
    reason text,
    reviewed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    CHECK (verdict = 'ACCEPTED' OR coalesce(btrim(reason),'') <> ''),
    PRIMARY KEY (session_id, version),
    FOREIGN KEY (session_id, version) REFERENCES statement_draft,
    FOREIGN KEY (session_id, agreement_id) REFERENCES service_session(id, agreement_id),
    FOREIGN KEY (agreement_id, reviewer, side) REFERENCES participant(agreement_id, id, side)
);
CREATE TABLE line_correction (
    session_id uuid,
    source_version integer,
    reference text,
    shift_id uuid NOT NULL,
    replacement_minor bigint NOT NULL CHECK (replacement_minor >= 0),
    reason text NOT NULL CHECK (btrim(reason) <> ''),
    corrected_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    change_no bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    FOREIGN KEY (session_id, source_version) REFERENCES draft_review,
    FOREIGN KEY (session_id, reference) REFERENCES delivery_line,
    FOREIGN KEY (session_id, shift_id) REFERENCES cashier_shift(session_id, id)
);

-- Corrections on version N first affect N+1. Closing the session freezes its delivery set.
CREATE FUNCTION draft_lines(target uuid, requested integer)
RETURNS TABLE(reference text, amount_minor bigint) LANGUAGE sql STABLE
SET search_path = concord, pg_catalog AS $$
    SELECT d.reference, coalesce((
        SELECT c.replacement_minor FROM line_correction c
        WHERE c.session_id = d.session_id AND c.reference = d.reference AND c.source_version < requested
        ORDER BY c.source_version DESC, c.change_no DESC LIMIT 1
    ), o.amount_minor)
    FROM delivery_line d JOIN service_order o USING (session_id, reference)
    WHERE d.session_id = target
$$;

CREATE FUNCTION check_service_record() RETURNS trigger LANGUAGE plpgsql
SET search_path = concord, pg_catalog AS $$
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
            WHERE session_id = NEW.session_id AND reference = NEW.reference AND held) THEN
            RAISE EXCEPTION 'Held order requires approval' USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN NEW;
END $$;

CREATE FUNCTION close_service() RETURNS trigger LANGUAGE plpgsql
SET search_path = concord, pg_catalog AS $$
BEGIN
    UPDATE service_session SET state = 'closed' WHERE id = NEW.session_id AND state = 'open';
    RETURN NEW;
END $$;
CREATE TRIGGER first_submission AFTER INSERT ON statement_draft
    FOR EACH ROW EXECUTE FUNCTION close_service();

CREATE FUNCTION reject_history_edit() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'Commercial history is append-only' USING ERRCODE = '23514';
END $$;
DO $$
DECLARE
    relation text;
BEGIN
    FOREACH relation IN ARRAY ARRAY['agreement_revision','revision_acceptance','service_order',
        'delivery_line','statement_draft','draft_review','line_correction'] LOOP
        EXECUTE format('CREATE TRIGGER immutable_history BEFORE UPDATE OR DELETE OR TRUNCATE ON %I
            FOR EACH STATEMENT EXECUTE FUNCTION reject_history_edit()', relation);
        IF relation NOT IN ('agreement_revision','revision_acceptance') THEN
            EXECUTE format('CREATE TRIGGER service_guard BEFORE INSERT ON %I
                FOR EACH ROW EXECUTE FUNCTION check_service_record()', relation);
        END IF;
    END LOOP;
END $$;
