-- Reuse the same session and context while the fixture owner revokes access.
SET LOCAL search_path = concord;
SET LOCAL ROLE concord_runtime;
SET LOCAL concord.actor = '00000000-0000-0000-0000-000000000001';
SET LOCAL concord.membership = '00000000-0000-0000-0000-000000000021';
DO $$
BEGIN
    IF (SELECT count(id) FROM agreement) <> 100 THEN RAISE EXCEPTION 'Unexpected initial scope'; END IF;
END $$;
SET LOCAL ROLE concord_owner;
UPDATE membership SET state='revoked' WHERE id='00000000-0000-0000-0000-000000000021';
SET LOCAL ROLE concord_runtime;
DO $$
BEGIN
    IF EXISTS (SELECT id FROM agreement) OR EXISTS (SELECT version FROM statement_draft) THEN
        RAISE EXCEPTION 'Revoked membership retained access';
    END IF;
    BEGIN
        INSERT INTO draft_review(session_id,version,agreement_id,reviewer,verdict)
            VALUES ('00000000-0000-0000-0000-000000011003',1,'00000000-0000-0000-0000-000000010003',
                    '00000000-0000-0000-0000-000000012003','ACCEPTED');
        RAISE EXCEPTION 'Revoked membership wrote a review';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END $$;
SET LOCAL concord.membership = '00000000-0000-0000-0000-000000000022';
DO $$
BEGIN
    IF (SELECT count(id) FROM agreement) <> 50 THEN RAISE EXCEPTION 'Independent membership lost'; END IF;
END $$;

SET LOCAL ROLE concord_owner;
UPDATE cashier_shift SET valid_during = tstzrange('2000-01-01','2001-01-01','[)')
    WHERE session_id='00000000-0000-0000-0000-000000011001';
UPDATE venue_assignment SET valid_during = tstzrange('2000-01-01','2001-01-01','[)')
    WHERE id='00000000-0000-0000-0000-000000006001';
SET LOCAL ROLE concord_runtime;
SET LOCAL concord.actor = '00000000-0000-0000-0000-000000007001';
SET LOCAL concord.membership = '00000000-0000-0000-0000-000000008001';
DO $$
BEGIN
    IF (SELECT array_agg(session_id) FROM statement_draft) IS DISTINCT FROM
        ARRAY['00000000-0000-0000-0000-000000011101'::uuid] THEN
        RAISE EXCEPTION 'Shift expiry did not isolate one session';
    END IF;
END $$;
SET LOCAL concord.actor = '00000000-0000-0000-0000-000000002001';
SET LOCAL concord.membership = '00000000-0000-0000-0000-000000003001';
DO $$
BEGIN
    IF EXISTS (SELECT id FROM agreement) THEN RAISE EXCEPTION 'Expired venue assignment still active'; END IF;
END $$;
