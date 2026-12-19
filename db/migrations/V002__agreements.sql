CREATE TABLE agreement (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    buyer_org_id uuid NOT NULL REFERENCES organization,
    provider_org_id uuid NOT NULL REFERENCES organization,
    venue_id uuid NOT NULL,
    state text NOT NULL DEFAULT 'proposed' CHECK (state IN ('proposed','accepted','closed','cancelled')),
    CHECK (buyer_org_id <> provider_org_id),
    FOREIGN KEY (venue_id, provider_org_id) REFERENCES venue(id, provider_org_id),
    UNIQUE (id, venue_id),
    UNIQUE (id, venue_id, buyer_org_id),
    UNIQUE (id, venue_id, provider_org_id)
);
CREATE FUNCTION freeze_parties() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (NEW.buyer_org_id, NEW.provider_org_id, NEW.venue_id)
        IS DISTINCT FROM (OLD.buyer_org_id, OLD.provider_org_id, OLD.venue_id) THEN
        RAISE EXCEPTION 'Agreement parties and location are immutable' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER fixed_parties BEFORE UPDATE ON agreement
    FOR EACH ROW EXECUTE FUNCTION freeze_parties();

-- Exactly one generated side key is non-null, activating its composite FK.
CREATE TABLE participant (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    agreement_id uuid NOT NULL,
    venue_id uuid NOT NULL,
    grant_id uuid NOT NULL,
    org_id uuid NOT NULL,
    role business_role NOT NULL,
    side text NOT NULL CHECK (side IN ('buyer','provider')),
    venue_assignment_id uuid,
    valid_during validity DEFAULT tstzrange(current_timestamp, NULL, '[)'),
    buyer_id uuid GENERATED ALWAYS AS (CASE WHEN side = 'buyer' THEN org_id END) STORED,
    provider_id uuid GENERATED ALWAYS AS (CASE WHEN side = 'provider' THEN org_id END) STORED,
    CHECK ((side = 'buyer' AND role IN ('organizer','representative') AND venue_assignment_id IS NULL)
        OR (side = 'provider' AND role = 'owner' AND venue_assignment_id IS NOT NULL)),
    FOREIGN KEY (grant_id, org_id, role) REFERENCES role_grant(id, org_id, role),
    FOREIGN KEY (agreement_id, venue_id, buyer_id) REFERENCES agreement(id, venue_id, buyer_org_id),
    FOREIGN KEY (agreement_id, venue_id, provider_id) REFERENCES agreement(id, venue_id, provider_org_id),
    FOREIGN KEY (venue_assignment_id, grant_id, venue_id) REFERENCES venue_assignment(id, grant_id, venue_id)
);
CREATE TABLE service_session (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    agreement_id uuid NOT NULL UNIQUE,
    venue_id uuid NOT NULL,
    state text NOT NULL DEFAULT 'pending' CHECK (state IN ('pending','open','closed')),
    accepted_revision integer CHECK (accepted_revision > 0),
    CHECK (state = 'pending' OR accepted_revision IS NOT NULL),
    FOREIGN KEY (agreement_id, venue_id) REFERENCES agreement(id, venue_id),
    UNIQUE (id, venue_id)
);
CREATE TABLE cashier_shift (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    session_id uuid NOT NULL,
    venue_assignment_id uuid NOT NULL,
    venue_id uuid NOT NULL,
    role business_role NOT NULL DEFAULT 'cashier' CHECK (role = 'cashier'),
    valid_during validity DEFAULT tstzrange(current_timestamp, NULL, '[)'),
    FOREIGN KEY (session_id, venue_id) REFERENCES service_session(id, venue_id),
    FOREIGN KEY (venue_assignment_id, venue_id, role) REFERENCES venue_assignment(id, venue_id, role)
);
