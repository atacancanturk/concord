CREATE TABLE organization (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name text NOT NULL CHECK (btrim(name) <> ''),
    active boolean NOT NULL DEFAULT true
);
CREATE TABLE app_user (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    issuer text NOT NULL CHECK (btrim(issuer) <> ''),
    subject text NOT NULL CHECK (btrim(subject) <> ''),
    active boolean NOT NULL DEFAULT true,
    UNIQUE (issuer, subject)
);
CREATE TABLE membership (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES app_user,
    org_id uuid NOT NULL REFERENCES organization,
    state text NOT NULL CHECK (state IN ('invited','active','revoked')),
    UNIQUE (id, org_id)
);
CREATE UNIQUE INDEX one_active_membership ON membership(user_id, org_id)
    WHERE state = 'active';

CREATE TYPE business_role AS ENUM ('organizer','representative','owner','cashier');
CREATE DOMAIN validity AS tstzrange NOT NULL
    CHECK (NOT isempty(VALUE) AND lower_inc(VALUE) AND NOT upper_inc(VALUE));

CREATE TABLE role_grant (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    membership_id uuid NOT NULL,
    org_id uuid NOT NULL,
    role business_role NOT NULL,
    valid_during validity DEFAULT tstzrange(current_timestamp, NULL, '[)'),
    FOREIGN KEY (membership_id, org_id) REFERENCES membership(id, org_id),
    UNIQUE (id, org_id, role)
);
CREATE TABLE venue (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    provider_org_id uuid NOT NULL REFERENCES organization,
    name text NOT NULL CHECK (btrim(name) <> ''),
    active boolean NOT NULL DEFAULT true,
    UNIQUE (id, provider_org_id)
);
CREATE TABLE venue_assignment (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    grant_id uuid NOT NULL,
    provider_org_id uuid NOT NULL,
    role business_role NOT NULL CHECK (role IN ('owner','cashier')),
    venue_id uuid NOT NULL,
    valid_during validity DEFAULT tstzrange(current_timestamp, NULL, '[)'),
    FOREIGN KEY (grant_id, provider_org_id, role) REFERENCES role_grant(id, org_id, role),
    FOREIGN KEY (venue_id, provider_org_id) REFERENCES venue(id, provider_org_id),
    UNIQUE (id, grant_id, venue_id),
    UNIQUE (id, venue_id, role)
);
