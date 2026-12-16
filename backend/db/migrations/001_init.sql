-- World of Warriors backend, schema 1: players, characters, items, the economy ledger, the audit log.
-- PostgreSQL 16. Applied once by backend/db/migrate.py (recorded in schema_migrations).
--
-- The economy follows PROJECT_NOTES.md rule 4 and matches unreal/Source/WorldOfWarriors/Rules/WowEconomy:
-- every reward, purchase, sale, trade, loot pickup, drop and death penalty is one transaction with a
-- unique id, applied by wow_apply_transaction() all-or-nothing inside one database transaction.
-- The same id twice changes nothing; no balance or item count below zero (CHECK constraints back the
-- function up); every attempt is in the audit log.

CREATE TABLE players (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    -- The identity service's id (Epic Online Services or equivalent); never a real name.
    external_id  text NOT NULL UNIQUE CHECK (char_length(external_id) BETWEEN 1 AND 128),
    created_at   timestamptz NOT NULL DEFAULT now(),
    banned       boolean NOT NULL DEFAULT false
);

CREATE TABLE characters (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    player_id    uuid NOT NULL REFERENCES players(id),
    name         text NOT NULL CHECK (char_length(name) BETWEEN 2 AND 16),
    -- Six attributes and four skills, as the game rules define them (validated by the API).
    attributes   jsonb NOT NULL,
    skills       jsonb NOT NULL,
    level        integer NOT NULL DEFAULT 1 CHECK (level BETWEEN 1 AND 60),
    xp           double precision NOT NULL DEFAULT 0 CHECK (xp >= 0),
    -- Optimistic locking: a save carries the version it read; a stale save is refused.
    version      integer NOT NULL DEFAULT 1,
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX characters_name_unique ON characters (lower(name));
CREATE INDEX characters_player ON characters (player_id);

-- Item definitions (the game's item Data Table, mirrored).
CREATE TABLE items (
    id         text PRIMARY KEY CHECK (id ~ '^item\.[a-z0-9_]+$'),
    weight_kg  numeric(8, 3) NOT NULL DEFAULT 0 CHECK (weight_kg >= 0),
    max_stack  integer NOT NULL DEFAULT 999 CHECK (max_stack BETWEEN 1 AND 999)
);

-- Anything that holds money and items: a character ("char:<uuid>"), a loot container in the world
-- ("container:<id>"), a shop ("shop:<id>").
CREATE TABLE accounts (
    id            text PRIMARY KEY CHECK (id ~ '^(char|container|shop):[A-Za-z0-9_.-]{1,60}$'),
    character_id  uuid REFERENCES characters(id),
    balance       bigint NOT NULL DEFAULT 0 CHECK (balance >= 0 AND balance <= 1000000000000),
    created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE account_items (
    account_id  text NOT NULL REFERENCES accounts(id),
    item_id     text NOT NULL REFERENCES items(id),
    count       integer NOT NULL CHECK (count > 0 AND count <= 999),
    PRIMARY KEY (account_id, item_id)
);

-- Applied transactions only (a refused one changed nothing, so it may be tried again).
CREATE TABLE transactions (
    id          text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 64),
    kind        text NOT NULL CHECK (kind IN ('reward', 'purchase', 'sale', 'trade', 'loot', 'drop', 'death_penalty')),
    reason      text NOT NULL DEFAULT '',
    actor       text NOT NULL,
    applied_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE transaction_entries (
    transaction_id  text NOT NULL REFERENCES transactions(id),
    seq             integer NOT NULL,
    account_id      text NOT NULL REFERENCES accounts(id),
    money_delta     bigint NOT NULL DEFAULT 0,
    item_id         text REFERENCES items(id),
    item_delta      integer NOT NULL DEFAULT 0,
    PRIMARY KEY (transaction_id, seq)
);
CREATE INDEX transaction_entries_account ON transaction_entries (account_id);

-- Every attempt (applied, duplicate or refused) and every admin action. Append-only: the
-- application role is given INSERT and SELECT on it, never UPDATE or DELETE (see 002_roles.sql).
CREATE TABLE audit_log (
    seq             bigserial PRIMARY KEY,
    at              timestamptz NOT NULL DEFAULT now(),
    actor           text NOT NULL,
    action          text NOT NULL,
    transaction_id  text,
    result          text NOT NULL,
    detail          jsonb NOT NULL DEFAULT '{}'::jsonb
);

-- Applies one economy transaction. `p`:
--   {"id": "...", "kind": "...", "reason": "...",
--    "entries": [{"account": "...", "money": 0, "item": "item.x", "count": 0}, ...],
--    "penalty_percent": 20, "penalty_account": "char:..."}   (death_penalty only)
-- Returns {"result": "applied" | "duplicate" | <refusal>, "entries": [...]}.
-- Refusals: bad_transaction, unknown_item, unknown_account, insufficient_money,
-- insufficient_items, stack_full, money_limit (the same names as WowEconomy's StatusName).
CREATE FUNCTION wow_apply_transaction(p jsonb, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    tx_id      text := p->>'id';
    tx_kind    text := p->>'kind';
    tx_reason  text := coalesce(p->>'reason', '');
    entries    jsonb := coalesce(p->'entries', '[]'::jsonb);
    e          jsonb;
    acc        text;
    item       text;
    money      bigint;
    cnt        integer;
    pct        integer;
    bal        bigint;
    have       integer;
    result     text := NULL;
    prior      jsonb;
    i          integer := 0;
BEGIN
    IF tx_id IS NULL OR char_length(tx_id) NOT BETWEEN 1 AND 64
       OR tx_kind IS NULL OR tx_kind NOT IN ('reward', 'purchase', 'sale', 'trade', 'loot', 'drop', 'death_penalty')
       OR jsonb_typeof(entries) <> 'array' THEN
        result := 'bad_transaction';
    END IF;

    IF result IS NULL THEN
        -- Two requests with the same id at once: the second waits here for the first to finish.
        PERFORM pg_advisory_xact_lock(hashtextextended(tx_id, 0));
        SELECT jsonb_agg(jsonb_build_object('account', account_id, 'money', money_delta, 'item', item_id, 'count', item_delta) ORDER BY seq)
          INTO prior FROM transaction_entries WHERE transaction_id = tx_id;
        IF EXISTS (SELECT 1 FROM transactions WHERE id = tx_id) THEN
            INSERT INTO audit_log (actor, action, transaction_id, result, detail)
                VALUES (p_actor, 'economy:' || tx_kind, tx_id, 'duplicate', jsonb_build_object('reason', tx_reason));
            RETURN jsonb_build_object('result', 'duplicate', 'entries', coalesce(prior, '[]'::jsonb));
        END IF;
    END IF;

    -- A death penalty: its share of the money now, rounded down, worked out under the row lock.
    IF result IS NULL AND tx_kind = 'death_penalty' THEN
        pct := (p->>'penalty_percent')::integer;
        acc := p->>'penalty_account';
        IF jsonb_array_length(entries) <> 0 OR pct IS NULL OR pct NOT BETWEEN 1 AND 100 THEN
            result := 'bad_transaction';
        ELSE
            SELECT balance INTO bal FROM accounts WHERE id = acc FOR UPDATE;
            IF NOT FOUND THEN
                result := 'unknown_account';
            ELSE
                entries := jsonb_build_array(jsonb_build_object('account', acc, 'money', -((bal * pct) / 100), 'item', NULL, 'count', 0));
            END IF;
        END IF;
    END IF;

    IF result IS NULL AND jsonb_array_length(entries) = 0 THEN
        result := 'bad_transaction';
    END IF;

    -- Each entry well formed; a reward only gives.
    IF result IS NULL THEN
        FOR e IN SELECT * FROM jsonb_array_elements(entries) LOOP
            money := coalesce((e->>'money')::bigint, 0);
            cnt := coalesce((e->>'count')::integer, 0);
            item := nullif(e->>'item', '');
            IF e->>'account' IS NULL OR (money = 0 AND cnt = 0) OR ((item IS NULL) <> (cnt = 0))
               OR abs(money) > 1000000000000 OR abs(cnt) > 999
               OR (tx_kind = 'reward' AND (money < 0 OR cnt < 0)) THEN
                result := 'bad_transaction';
                EXIT;
            END IF;
        END LOOP;
    END IF;

    -- Lock every account it touches, always in the same order (no deadlocks between transactions).
    IF result IS NULL THEN
        FOR acc IN SELECT DISTINCT x->>'account' FROM jsonb_array_elements(entries) x ORDER BY 1 LOOP
            PERFORM 1 FROM accounts WHERE id = acc FOR UPDATE;
            IF NOT FOUND THEN
                result := 'unknown_account';
                EXIT;
            END IF;
        END LOOP;
    END IF;

    IF result IS NULL AND EXISTS (
        SELECT 1 FROM jsonb_array_elements(entries) x
        WHERE nullif(x->>'item', '') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM items WHERE id = x->>'item')) THEN
        result := 'unknown_item';
    END IF;

    -- What each account and stack comes to after all the entries together.
    IF result IS NULL THEN
        SELECT CASE WHEN bool_or(a.balance + t.delta < 0) THEN 'insufficient_money'
                    WHEN bool_or(a.balance + t.delta > 1000000000000) THEN 'money_limit' END
          INTO result
          FROM (SELECT x->>'account' AS account, sum(coalesce((x->>'money')::bigint, 0)) AS delta
                  FROM jsonb_array_elements(entries) x GROUP BY 1) t
          JOIN accounts a ON a.id = t.account;
    END IF;
    IF result IS NULL THEN
        SELECT CASE WHEN bool_or(coalesce(ai.count, 0) + t.delta < 0) THEN 'insufficient_items'
                    WHEN bool_or(coalesce(ai.count, 0) + t.delta > it.max_stack) THEN 'stack_full' END
          INTO result
          FROM (SELECT x->>'account' AS account, x->>'item' AS item, sum((x->>'count')::integer) AS delta
                  FROM jsonb_array_elements(entries) x WHERE nullif(x->>'item', '') IS NOT NULL GROUP BY 1, 2) t
          JOIN items it ON it.id = t.item
          LEFT JOIN account_items ai ON ai.account_id = t.account AND ai.item_id = t.item;
    END IF;

    IF result IS NOT NULL THEN
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'economy:' || coalesce(tx_kind, '?'), tx_id, result, jsonb_build_object('reason', tx_reason, 'entries', entries));
        RETURN jsonb_build_object('result', result, 'entries', '[]'::jsonb);
    END IF;

    -- Apply: the totals per account and per stack (entries for one account are summed first, so
    -- a pay-then-receive pair never dips below zero half way and trips the CHECK constraints).
    INSERT INTO transactions (id, kind, reason, actor) VALUES (tx_id, tx_kind, tx_reason, p_actor);
    UPDATE accounts a SET balance = a.balance + t.delta
      FROM (SELECT x->>'account' AS account, sum(coalesce((x->>'money')::bigint, 0)) AS delta
              FROM jsonb_array_elements(entries) x GROUP BY 1) t
     WHERE a.id = t.account AND t.delta <> 0;
    FOR acc, item, cnt IN
        SELECT x->>'account', x->>'item', sum((x->>'count')::integer)::integer
          FROM jsonb_array_elements(entries) x WHERE nullif(x->>'item', '') IS NOT NULL GROUP BY 1, 2
    LOOP
        CONTINUE WHEN cnt = 0;
        SELECT count INTO have FROM account_items WHERE account_id = acc AND item_id = item;
        IF NOT FOUND THEN
            INSERT INTO account_items (account_id, item_id, count) VALUES (acc, item, cnt);
        ELSIF have + cnt = 0 THEN
            DELETE FROM account_items WHERE account_id = acc AND item_id = item;
        ELSE
            UPDATE account_items SET count = have + cnt WHERE account_id = acc AND item_id = item;
        END IF;
    END LOOP;
    FOR e IN SELECT * FROM jsonb_array_elements(entries) LOOP
        INSERT INTO transaction_entries (transaction_id, seq, account_id, money_delta, item_id, item_delta)
            VALUES (tx_id, i, e->>'account', coalesce((e->>'money')::bigint, 0), nullif(e->>'item', ''), coalesce((e->>'count')::integer, 0));
        i := i + 1;
    END LOOP;
    INSERT INTO audit_log (actor, action, transaction_id, result, detail)
        VALUES (p_actor, 'economy:' || tx_kind, tx_id, 'applied', jsonb_build_object('reason', tx_reason, 'entries', entries));
    RETURN jsonb_build_object('result', 'applied', 'entries', entries);
END;
$$;
