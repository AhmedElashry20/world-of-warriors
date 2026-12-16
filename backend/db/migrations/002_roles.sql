-- World of Warriors backend, schema 2: the application's database role.
-- The API connects as wow_app. It can read everything, create players, characters and accounts,
-- and save characters; it cannot change money or items except through wow_apply_transaction()
-- (which runs with the owner's rights), and it can only add to the audit log, never change or
-- delete it (PROJECT_NOTES.md rule 8: no hidden wipes; admin actions audited).

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'wow_app') THEN
        -- No password here: it is set from the secret manager when the database is provisioned.
        CREATE ROLE wow_app LOGIN;
    END IF;
END
$$;

GRANT USAGE ON SCHEMA public TO wow_app;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO wow_app;
GRANT INSERT ON players, characters TO wow_app;
-- An account is opened empty (the balance takes its default, 0): money and items only ever
-- arrive by a transaction, so opening an account cannot make money.
GRANT INSERT (id, character_id) ON accounts TO wow_app;
GRANT UPDATE (name, attributes, skills, level, xp, version, updated_at) ON characters TO wow_app;
GRANT UPDATE (banned) ON players TO wow_app;
GRANT INSERT ON audit_log TO wow_app;
GRANT USAGE ON SEQUENCE audit_log_seq_seq TO wow_app;
-- Not granted: UPDATE / DELETE on accounts, account_items, transactions, transaction_entries,
-- audit_log; INSERT on account_items, transactions, transaction_entries.

ALTER FUNCTION wow_apply_transaction(jsonb, text) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_apply_transaction(jsonb, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_apply_transaction(jsonb, text) TO wow_app;
