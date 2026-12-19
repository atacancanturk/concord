-- V003 keeps orders immutable. Null receipt fields identify pre-command records.
ALTER TABLE service_order
    ADD COLUMN reported_served boolean,
    ADD COLUMN projected_minor bigint,
    ADD COLUMN prior_approval_exception boolean,
    ADD CONSTRAINT receipt_shape CHECK (
        (reported_served IS NULL AND projected_minor IS NULL AND prior_approval_exception IS NULL)
        OR (reported_served IS NOT NULL AND projected_minor IS NOT NULL
            AND projected_minor >= amount_minor AND prior_approval_exception IS NOT NULL
            AND NOT (held AND reported_served)
            AND (NOT prior_approval_exception OR reported_served))
    );

-- Resolve the shift from the authenticated membership, never from an order field.
CREATE FUNCTION active_cashier(target uuid) RETURNS uuid
LANGUAGE sql VOLATILE SET search_path = pg_catalog, concord, pg_temp AS $$
    SELECT c.id FROM cashier_shift c
    JOIN venue_assignment a ON a.id = c.venue_assignment_id
    JOIN venue v ON v.id = a.venue_id AND v.active
    JOIN role_grant g ON g.id = a.grant_id AND g.role = 'cashier'
    JOIN membership m ON m.id = g.membership_id AND m.state = 'active'
    JOIN organization o ON o.id = m.org_id AND o.active
    JOIN app_user u ON u.id = m.user_id AND u.active
    WHERE c.session_id = target
      AND m.id = nullif(current_setting('concord.membership',true),'')::uuid
      AND u.id = nullif(current_setting('concord.actor',true),'')::uuid
      AND c.valid_during @> clock_timestamp() AND a.valid_during @> clock_timestamp()
      AND g.valid_during @> clock_timestamp()
    ORDER BY c.id LIMIT 1
$$;

CREATE FUNCTION record_order(target uuid, order_key text, units integer, price bigint,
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
    needs_permission := terms.mode = 'REQUIRE_PRIOR_APPROVAL' AND projected > terms.ceiling_minor;
    on_hold := needs_permission AND NOT served;
    exceptional := needs_permission AND served;

    -- Existing triggers enforce the window, category and service state.
    INSERT INTO service_order(session_id,reference,shift_id,quantity,unit_minor,category,held,
                              reported_served,projected_minor,prior_approval_exception)
        VALUES (target,order_key,staff,units,price,product_group,on_hold,served,projected,exceptional);
    IF NOT on_hold THEN
        INSERT INTO delivery_line(session_id,reference,shift_id) VALUES (target,order_key,staff);
    END IF;
    RETURN NEXT;
END $$;

REVOKE EXECUTE ON FUNCTION active_cashier, record_order FROM PUBLIC;
GRANT EXECUTE ON FUNCTION record_order TO concord_runtime;
GRANT SELECT (prior_approval_exception) ON service_order TO concord_runtime;
