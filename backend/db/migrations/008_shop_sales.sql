-- World of Warriors backend, schema 8: Life mode's stalls buy from players.
--
-- 1. wow_apply_transaction() as in schema 6, with a check for kind 'sale': the money entries sum
--    to 0, exactly one shop pays, exactly one account is paid and only it gives goods, goods arrive
--    only at the paying shop and none is made.
-- 2. Each shop gets a purse to buy with (a reward, recorded in the ledger like any other money).

CREATE OR REPLACE FUNCTION wow_apply_transaction(p jsonb, p_actor text) RETURNS jsonb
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
                IF (bal * pct) / 100 = 0 THEN
                    -- Nothing to take (under 100 / pct money): done, and recorded as done, so the
                    -- same death sent again is a duplicate, not a refusal.
                    INSERT INTO transactions (id, kind, reason, actor) VALUES (tx_id, tx_kind, tx_reason, p_actor);
                    INSERT INTO audit_log (actor, action, transaction_id, result, detail)
                        VALUES (p_actor, 'economy:' || tx_kind, tx_id, 'applied', jsonb_build_object('reason', tx_reason, 'note', 'nothing to take'));
                    RETURN jsonb_build_object('result', 'applied', 'entries', '[]'::jsonb);
                END IF;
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

    -- A purchase (schema 6): the money nets to nothing, exactly one shop is paid, and only the
    -- account that pays receives goods.
    IF result IS NULL AND tx_kind = 'purchase' THEN
        IF (SELECT coalesce(sum(coalesce((x->>'money')::bigint, 0)), 0) FROM jsonb_array_elements(entries) x) <> 0
           OR (SELECT count(DISTINCT x->>'account') FROM jsonb_array_elements(entries) x
                WHERE x->>'account' LIKE 'shop:%' AND coalesce((x->>'money')::bigint, 0) > 0) <> 1
           OR EXISTS (SELECT 1 FROM jsonb_array_elements(entries) x
                WHERE coalesce((x->>'count')::integer, 0) > 0
                  AND x->>'account' NOT IN (SELECT y->>'account' FROM jsonb_array_elements(entries) y
                                             WHERE coalesce((y->>'money')::bigint, 0) < 0)) THEN
            result := 'bad_transaction';
        END IF;
    END IF;

    -- A sale (schema 8): one account is paid and gives goods (and only it gives goods), one shop
    -- pays the same money, goods arrive only at that shop and none is made. (Life mode's stalls
    -- send no goods to the shop: the trader takes them out of the world, so a stall never fills.)
    IF result IS NULL AND tx_kind = 'sale' THEN
        IF (SELECT coalesce(sum(coalesce((x->>'money')::bigint, 0)), 0) FROM jsonb_array_elements(entries) x) <> 0
           OR (SELECT count(DISTINCT x->>'account') FROM jsonb_array_elements(entries) x
                WHERE coalesce((x->>'money')::bigint, 0) > 0) <> 1
           OR (SELECT count(DISTINCT x->>'account') FROM jsonb_array_elements(entries) x
                WHERE coalesce((x->>'money')::bigint, 0) < 0) <> 1
           OR EXISTS (SELECT 1 FROM jsonb_array_elements(entries) x
                WHERE coalesce((x->>'money')::bigint, 0) < 0 AND x->>'account' NOT LIKE 'shop:%')
           OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(entries) x WHERE coalesce((x->>'count')::integer, 0) < 0)
           -- goods may arrive only at the paying shop, and none is made (per item, no more arrives
           -- than leaves)
           OR EXISTS (SELECT 1 FROM jsonb_array_elements(entries) x
                WHERE coalesce((x->>'count')::integer, 0) > 0
                  AND x->>'account' NOT IN (SELECT y->>'account' FROM jsonb_array_elements(entries) y
                                             WHERE coalesce((y->>'money')::bigint, 0) < 0))
           OR EXISTS (SELECT 1 FROM jsonb_array_elements(entries) x WHERE nullif(x->>'item', '') IS NOT NULL
                GROUP BY x->>'item' HAVING sum((x->>'count')::integer) > 0)
           OR EXISTS (SELECT 1 FROM jsonb_array_elements(entries) x
                WHERE coalesce((x->>'count')::integer, 0) < 0
                  AND x->>'account' NOT IN (SELECT y->>'account' FROM jsonb_array_elements(entries) y
                                             WHERE coalesce((y->>'money')::bigint, 0) > 0)) THEN
            result := 'bad_transaction';
        END IF;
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

-- (CREATE OR REPLACE resets these; the grants stay.)
ALTER FUNCTION wow_apply_transaction(jsonb, text) SECURITY DEFINER SET search_path = public, pg_temp;

-- The shops' purses (once: the ids make a second run a duplicate; a refusal stops the migration).
DO $$
DECLARE
    r jsonb;
    s text;
BEGIN
    FOREACH s IN ARRAY ARRAY['camp', 'village', 'oasis'] LOOP
        r := wow_apply_transaction(jsonb_build_object('id', 'seed:purse:' || s, 'kind', 'reward', 'reason', 'shop purse',
                 'entries', jsonb_build_array(jsonb_build_object('account', 'shop:' || s, 'money', 50000))), 'migration:008');
        IF r->>'result' NOT IN ('applied', 'duplicate') THEN
            RAISE EXCEPTION 'shop purse for %: %', s, r;
        END IF;
    END LOOP;
END;
$$;
