-- Only in the disposable HTTP test database. Keep membership writes out of runtime grants.
CREATE FUNCTION revoke_test_cashier() RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog
AS $$
    UPDATE public.membership SET active = false WHERE actor = 'cashier99';
$$;
REVOKE ALL ON FUNCTION revoke_test_cashier() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION revoke_test_cashier() TO concord_app;

CREATE FUNCTION reassign_test_booking(target uuid) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog
AS $$
    INSERT INTO public.membership VALUES ('backup98','venue98','CASHIER');
    UPDATE public.booking SET cashier = 'backup98'
        WHERE id = target AND cashier = 'cashier98' AND supplier = 'venue98';
$$;
REVOKE ALL ON FUNCTION reassign_test_booking(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION reassign_test_booking(uuid) TO concord_app;
