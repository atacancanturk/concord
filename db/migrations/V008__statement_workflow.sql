-- The client names the last version it saw, never a total or shift.
CREATE FUNCTION submit_statement(meal_id uuid, expected integer, refs text[],
                                 amounts bigint[], explanations text[])
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, concord, pg_temp AS $$
DECLARE
    staff uuid;
    latest integer;
    total bigint;
BEGIN
    IF active_cashier(meal_id) IS NULL THEN
        RAISE EXCEPTION 'Statement denied' USING ERRCODE='42501';
    END IF;
    IF current_setting('transaction_isolation') <> 'read committed' THEN
        RAISE EXCEPTION 'Statements require read committed' USING ERRCODE='25000';
    END IF;
    PERFORM 1 FROM service_session WHERE id=meal_id FOR UPDATE;
    staff := active_cashier(meal_id);
    IF staff IS NULL THEN RAISE EXCEPTION 'Statement denied' USING ERRCODE='42501'; END IF;
    SELECT coalesce(max(version),0) INTO latest FROM statement_draft WHERE session_id=meal_id;
    IF expected IS DISTINCT FROM latest THEN
        RAISE EXCEPTION 'Stale statement' USING ERRCODE='23514';
    END IF;
    IF refs IS NULL OR amounts IS NULL OR explanations IS NULL
       OR cardinality(refs) <> cardinality(amounts)
       OR cardinality(refs) <> cardinality(explanations)
       OR (latest=0) <> (cardinality(refs)=0)
       OR cardinality(refs) <> (SELECT count(DISTINCT code) FROM unnest(refs) code) THEN
        RAISE EXCEPTION 'Invalid correction set' USING ERRCODE='23514';
    END IF;
    IF latest > 0 THEN
        IF EXISTS (
            SELECT FROM unnest(refs,amounts,explanations) c(code,cost,note)
            LEFT JOIN draft_lines(meal_id,latest) l ON l.reference=c.code
            WHERE l.reference IS NULL OR c.cost IS NULL OR c.cost < 0 OR c.cost=l.amount_minor
               OR c.note IS NULL OR c.note !~ '[^[:space:]]'
        ) THEN RAISE EXCEPTION 'Invalid delivered line correction' USING ERRCODE='23514'; END IF;
        -- V003 verifies that the buyer disputed this version or requested changes.
        INSERT INTO line_correction(session_id,source_version,reference,shift_id,replacement_minor,reason)
            SELECT meal_id,latest,code,staff,cost,note
            FROM unnest(refs,amounts,explanations) c(code,cost,note);
    END IF;
    -- Existing triggers compute the amount from deliveries and close service once.
    INSERT INTO statement_draft(session_id,version,shift_id) VALUES(meal_id,latest+1,staff)
        RETURNING actual_minor INTO total;
    RETURN total;
END $$;

-- A single snapshot includes the version, its review and only its published lines.
-- Cashiers see the operational status but not the buyer's review text.
CREATE FUNCTION statement_details(meal_id uuid, requested integer)
RETURNS TABLE(total_minor bigint, status text, review_note text, item_ref text,
              original_minor bigint, billed_minor bigint, correction_note text,
              exceptional boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, concord, pg_temp AS $$
    WITH viewer AS (
        SELECT bool_or(capability IN ('owner','representative')) AS party
        FROM actor_scope() WHERE dinner=meal_id AND capability IN ('owner','representative','cashier')
        HAVING count(*) > 0
    )
    SELECT d.actual_minor,coalesce(r.verdict,'SUBMITTED'),
        CASE WHEN viewer.party THEN r.reason END,
        l.reference,o.amount_minor,l.amount_minor,c.reason,coalesce(o.prior_approval_exception,false)
    FROM viewer CROSS JOIN statement_draft d
    LEFT JOIN draft_review r USING(session_id,version)
    LEFT JOIN LATERAL draft_lines(d.session_id,d.version) l ON true
    LEFT JOIN service_order o ON o.session_id=d.session_id AND o.reference=l.reference
    LEFT JOIN LATERAL (
        SELECT lc.reason FROM line_correction lc
        WHERE lc.session_id=d.session_id AND lc.reference=l.reference
          AND lc.source_version<d.version
        ORDER BY lc.source_version DESC,lc.change_no DESC LIMIT 1
    ) c ON true
    WHERE d.session_id=meal_id AND d.version=requested
    ORDER BY l.reference
$$;

ALTER TABLE draft_review ADD CONSTRAINT substantive_review_reason
    CHECK (verdict='ACCEPTED' OR coalesce(reason,'') ~ '[^[:space:]]') NOT VALID;
REVOKE EXECUTE ON FUNCTION submit_statement,statement_details FROM PUBLIC;
GRANT EXECUTE ON FUNCTION submit_statement,statement_details TO concord_runtime;
