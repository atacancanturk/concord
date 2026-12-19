DO $$
BEGIN
    IF (SELECT count(*) FROM concord.organization WHERE name = 'Restart probe') <> 1
       OR (SELECT count(*) FROM concord.cashier_shift) <> 1
       OR (SELECT count(*) FROM concord.schema_history) < 2 THEN
        RAISE EXCEPTION 'Unexpected data after migration replay and restart';
    END IF;
END $$;
