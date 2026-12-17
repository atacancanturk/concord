-- One disposable database. The runtime login owns none of these objects.
CREATE TABLE membership (
    actor text PRIMARY KEY, org text NOT NULL, capability text NOT NULL,
    active boolean NOT NULL DEFAULT true
);
INSERT INTO membership VALUES ('buyer1','buyer1','BUYER'),('buyer2','buyer2','BUYER');
INSERT INTO membership SELECT 'venue'||i,'venue'||i,'SUPPLIER' FROM generate_series(1,100) i;
INSERT INTO membership SELECT 'cashier'||i,'venue'||i,'CASHIER' FROM generate_series(1,100) i;

CREATE TABLE booking (
    id uuid PRIMARY KEY,
    buyer text NOT NULL REFERENCES membership(actor),
    supplier text NOT NULL REFERENCES membership(actor),
    cashier text NOT NULL REFERENCES membership(actor),
    terms text NOT NULL,
    attendance integer,
    dinner text,
    CHECK (buyer <> supplier)
);
CREATE INDEX booking_buyer ON booking(buyer);
CREATE INDEX booking_supplier ON booking(supplier);
CREATE INDEX booking_cashier ON booking(cashier);

CREATE TABLE notice (
    booking_id uuid REFERENCES booking, reference text NOT NULL,
    attempts integer NOT NULL DEFAULT 0, delivered boolean NOT NULL DEFAULT false,
    PRIMARY KEY (booking_id, reference)
);
CREATE TABLE audit_event (
    at_time timestamptz NOT NULL DEFAULT now(), actor text NOT NULL,
    booking_id uuid NOT NULL, revision integer NOT NULL, action text NOT NULL
);

ALTER TABLE booking ENABLE ROW LEVEL SECURITY;
ALTER TABLE booking FORCE ROW LEVEL SECURITY;
CREATE POLICY named_parties ON booking USING (
    current_setting('concord.actor',true) IN (buyer,supplier,cashier)
    AND EXISTS (SELECT 1 FROM membership WHERE actor=current_setting('concord.actor',true) AND active)
);
ALTER TABLE notice ENABLE ROW LEVEL SECURITY;
ALTER TABLE notice FORCE ROW LEVEL SECURITY;
CREATE POLICY named_notice ON notice USING (EXISTS (SELECT FROM booking WHERE id=booking_id));
GRANT SELECT ON membership TO concord_app;
GRANT SELECT, INSERT, UPDATE (terms,attendance,dinner) ON booking TO concord_app;
GRANT SELECT, INSERT ON notice TO concord_app;
GRANT INSERT ON audit_event TO concord_app;

-- Synthetic transport only. First attempt fails, second delivers locally.
-- No document data or agreement mutation is exposed to the caller.
CREATE FUNCTION demo_delivery_tick() RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog
AS $$
    UPDATE public.notice SET attempts=attempts+1, delivered=(attempts>=1)
        WHERE NOT delivered;
$$;
REVOKE ALL ON FUNCTION demo_delivery_tick() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION demo_delivery_tick() TO concord_app;
