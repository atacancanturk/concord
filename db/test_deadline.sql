-- Disposable rehearsal only. Backdate one request without changing application time.
SET LOCAL ROLE concord_owner;
SET LOCAL search_path = concord;
CREATE FUNCTION fixture_elapsed() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    NEW.requested_at := NEW.requested_at - interval '16 minutes';
    NEW.deadline := NEW.deadline - interval '16 minutes';
    RETURN NEW;
END $$;
CREATE TRIGGER elapsed_fixture BEFORE INSERT ON overrun_request
    FOR EACH ROW WHEN (NEW.session_id = '00000000-0000-0000-0000-000000011147')
    EXECUTE FUNCTION fixture_elapsed();
