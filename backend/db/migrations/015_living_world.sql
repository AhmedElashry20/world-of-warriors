-- World of Warriors backend, schema 15: the Living World mode (docs/LIVING_WORLD.md).
--
-- A paid feature: a player holds an entitlement with an expiry, granted by a one-use id (an
-- audited admin grant today, a store receipt later). Each talk with a person counts against a
-- daily limit per character, taken before the language model is called (given back if the call
-- fails). The missions the server accepted from a conversation are kept here; finishing one pays
-- its reward and experience once, with the mission's own id, through the ledger.

CREATE TABLE entitlements (
    player_id   uuid NOT NULL REFERENCES players(id),
    feature     text NOT NULL CHECK (feature ~ '^[a-z_]{1,32}$'),
    expires_at  timestamptz NOT NULL,
    PRIMARY KEY (player_id, feature)
);

CREATE TABLE entitlement_grants (
    id          text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 128),
    player_id   uuid NOT NULL REFERENCES players(id),
    feature     text NOT NULL,
    days        integer NOT NULL CHECK (days BETWEEN 1 AND 3660),
    source      text NOT NULL,
    actor       text NOT NULL,
    granted_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE living_usage (
    character_id  uuid NOT NULL REFERENCES characters(id),
    day           date NOT NULL,
    messages      integer NOT NULL CHECK (messages >= 0),
    PRIMARY KEY (character_id, day)
);

CREATE TABLE living_missions (
    id            text PRIMARY KEY CHECK (id ~ '^living:[0-9a-f-]{36}$'),
    character_id  uuid NOT NULL REFERENCES characters(id),
    npc           text NOT NULL CHECK (npc ~ '^[a-z0-9_]{1,32}$'),
    spec          jsonb NOT NULL,
    money         bigint NOT NULL CHECK (money BETWEEN 0 AND 1000000),
    xp            double precision NOT NULL CHECK (xp >= 0 AND xp <= 100000),
    state         text NOT NULL CHECK (state IN ('offered', 'accepted', 'done', 'failed', 'expired')),
    created_at    timestamptz NOT NULL DEFAULT now(),
    updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX living_missions_open ON living_missions (character_id, state, created_at);

CREATE TABLE living_memory (
    character_id  uuid NOT NULL REFERENCES characters(id),
    npc           text NOT NULL CHECK (npc ~ '^[a-z0-9_]{1,32}$'),
    summary       text NOT NULL CHECK (char_length(summary) <= 1000),
    updated_at    timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (character_id, npc)
);

-- Results: granted, duplicate, unknown_player, bad_grant.
CREATE FUNCTION wow_grant_entitlement(p_id text, p_player uuid, p_feature text, p_days integer, p_source text, p_actor text)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
    until timestamptz;
BEGIN
    IF p_id IS NULL OR char_length(p_id) NOT BETWEEN 1 AND 128 OR p_player IS NULL
       OR p_feature IS NULL OR p_feature !~ '^[a-z_]{1,32}$' OR p_days IS NULL OR p_days NOT BETWEEN 1 AND 3660 THEN
        RETURN jsonb_build_object('result', 'bad_grant');
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended('grant:' || p_id, 0));
    IF EXISTS (SELECT 1 FROM entitlement_grants WHERE id = p_id) THEN
        SELECT expires_at INTO until FROM entitlements e JOIN entitlement_grants g ON g.player_id = e.player_id AND g.feature = e.feature
         WHERE g.id = p_id;
        RETURN jsonb_build_object('result', 'duplicate', 'expires_at', until);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM players WHERE id = p_player) THEN
        RETURN jsonb_build_object('result', 'unknown_player');
    END IF;
    INSERT INTO entitlement_grants (id, player_id, feature, days, source, actor)
        VALUES (p_id, p_player, p_feature, p_days, left(coalesce(p_source, ''), 200), p_actor);
    -- Extended from the later of now and the current expiry.
    INSERT INTO entitlements AS e (player_id, feature, expires_at)
        VALUES (p_player, p_feature, now() + make_interval(days => p_days))
        ON CONFLICT (player_id, feature) DO UPDATE
           SET expires_at = greatest(e.expires_at, now()) + make_interval(days => p_days)
        RETURNING expires_at INTO until;
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES (p_actor, 'entitlement:grant', 'granted', jsonb_build_object('id', p_id, 'player', p_player, 'feature', p_feature,
                'days', p_days, 'source', left(coalesce(p_source, ''), 200), 'expires_at', until));
    RETURN jsonb_build_object('result', 'granted', 'expires_at', until);
END;
$$;

-- One talk, counted. Results: ok, locked (no live entitlement, or banned), limit, unknown_character.
CREATE FUNCTION wow_living_spend(p_character uuid, p_feature text, p_limit integer) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    used integer;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM characters WHERE id = p_character) THEN
        RETURN jsonb_build_object('result', 'unknown_character');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM characters c JOIN players p ON p.id = c.player_id
                     JOIN entitlements e ON e.player_id = p.id AND e.feature = p_feature
                    WHERE c.id = p_character AND NOT p.banned AND e.expires_at > now()) THEN
        RETURN jsonb_build_object('result', 'locked');
    END IF;
    INSERT INTO living_usage AS u (character_id, day, messages) VALUES (p_character, (now() AT TIME ZONE 'utc')::date, 1)
        ON CONFLICT (character_id, day) DO UPDATE SET messages = u.messages + 1 WHERE u.messages < p_limit
        RETURNING messages INTO used;
    IF used IS NULL OR used > p_limit THEN
        IF used IS NOT NULL THEN  -- (a limit of 0: the first insert went through)
            UPDATE living_usage SET messages = messages - 1 WHERE character_id = p_character AND day = (now() AT TIME ZONE 'utc')::date;
        END IF;
        RETURN jsonb_build_object('result', 'limit', 'used', p_limit, 'limit', p_limit);
    END IF;
    RETURN jsonb_build_object('result', 'ok', 'used', used, 'limit', p_limit);
END;
$$;

-- A talk whose model call failed: its count given back.
CREATE FUNCTION wow_living_refund(p_character uuid) RETURNS void
LANGUAGE sql AS $$
    UPDATE living_usage SET messages = messages - 1
     WHERE character_id = p_character AND day = (now() AT TIME ZONE 'utc')::date AND messages > 0;
$$;

-- A mission the server accepted from a conversation. At most p_max_open open offers per
-- character: older ones expire. Results: offered, unknown_character, bad_offer.
CREATE FUNCTION wow_living_offer(p_id text, p_character uuid, p_npc text, p_spec jsonb, p_money bigint, p_xp double precision,
                                 p_max_open integer, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
BEGIN
    IF p_id IS NULL OR p_id !~ '^living:[0-9a-f-]{36}$' OR p_npc IS NULL OR p_npc !~ '^[a-z0-9_]{1,32}$'
       OR p_spec IS NULL OR jsonb_typeof(p_spec) <> 'object' OR p_money IS NULL OR p_money NOT BETWEEN 0 AND 1000000
       OR p_xp IS NULL OR p_xp = 'NaN'::double precision OR p_xp < 0 OR p_xp > 100000 OR p_max_open IS NULL OR p_max_open < 1 THEN
        RETURN jsonb_build_object('result', 'bad_offer');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM characters WHERE id = p_character) THEN
        RETURN jsonb_build_object('result', 'unknown_character');
    END IF;
    UPDATE living_missions SET state = 'expired', updated_at = now()
     WHERE id IN (SELECT id FROM living_missions WHERE character_id = p_character AND state = 'offered'
                   ORDER BY created_at DESC, id OFFSET p_max_open - 1);
    INSERT INTO living_missions (id, character_id, npc, spec, money, xp, state)
        VALUES (p_id, p_character, p_npc, p_spec, p_money, p_xp, 'offered');
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES (p_actor, 'living:offer', 'offered', jsonb_build_object('id', p_id, 'character', p_character, 'npc', p_npc,
                'money', p_money, 'xp', p_xp, 'spec', p_spec));
    RETURN jsonb_build_object('result', 'offered');
END;
$$;

-- offered -> accepted or failed (turned down); accepted -> done or failed. Done pays the reward
-- and the experience, each once by the mission's id. Results: accepted, done, failed, already,
-- bad_state, unknown_mission, ledger (the reward was refused: nothing changed).
CREATE FUNCTION wow_living_finish(p_id text, p_character uuid, p_state text, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    m living_missions%ROWTYPE;
    r jsonb;
    x jsonb := NULL;
BEGIN
    SELECT * INTO m FROM living_missions WHERE id = p_id AND character_id = p_character FOR UPDATE;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('result', 'unknown_mission');
    END IF;
    IF m.state = p_state THEN
        RETURN jsonb_build_object('result', 'already', 'state', m.state);
    END IF;
    IF NOT ((m.state = 'offered' AND p_state IN ('accepted', 'failed')) OR (m.state = 'accepted' AND p_state IN ('done', 'failed'))) THEN
        RETURN jsonb_build_object('result', 'bad_state', 'state', m.state);
    END IF;
    IF p_state = 'done' THEN
        IF m.money > 0 THEN
            r := wow_apply_transaction(jsonb_build_object('id', p_id, 'kind', 'reward', 'reason', 'living:' || m.npc,
                     'entries', jsonb_build_array(jsonb_build_object('account', 'char:' || p_character, 'money', m.money))), p_actor);
            IF r->>'result' NOT IN ('applied', 'duplicate') THEN
                RETURN jsonb_build_object('result', 'ledger', 'ledger', r);
            END IF;
        END IF;
        IF m.xp > 0 THEN
            x := wow_add_xp(p_id, p_character, m.xp, 'living:' || m.npc, p_actor);
            IF x->>'result' NOT IN ('applied', 'duplicate') THEN
                RAISE EXCEPTION 'living mission % experience refused: %', p_id, x;
            END IF;
        END IF;
    END IF;
    UPDATE living_missions SET state = p_state, updated_at = now() WHERE id = p_id;
    INSERT INTO audit_log (actor, action, transaction_id, result, detail)
        VALUES (p_actor, 'living:finish', CASE WHEN p_state = 'done' THEN p_id END, p_state,
                jsonb_build_object('id', p_id, 'character', p_character, 'from', m.state));
    RETURN jsonb_build_object('result', p_state, 'money', CASE WHEN p_state = 'done' THEN m.money ELSE 0 END, 'progress', x);
END;
$$;

CREATE FUNCTION wow_living_remember(p_character uuid, p_npc text, p_summary text) RETURNS void
LANGUAGE sql AS $$
    INSERT INTO living_memory AS m (character_id, npc, summary) VALUES (p_character, p_npc, left(p_summary, 1000))
        ON CONFLICT (character_id, npc) DO UPDATE SET summary = left(p_summary, 1000), updated_at = now();
$$;

ALTER FUNCTION wow_grant_entitlement(text, uuid, text, integer, text, text) SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION wow_living_spend(uuid, text, integer) SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION wow_living_refund(uuid) SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION wow_living_offer(text, uuid, text, jsonb, bigint, double precision, integer, text) SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION wow_living_finish(text, uuid, text, text) SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION wow_living_remember(uuid, text, text) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_grant_entitlement(text, uuid, text, integer, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION wow_living_spend(uuid, text, integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION wow_living_refund(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION wow_living_offer(text, uuid, text, jsonb, bigint, double precision, integer, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION wow_living_finish(text, uuid, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION wow_living_remember(uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_grant_entitlement(text, uuid, text, integer, text, text) TO wow_app;
GRANT EXECUTE ON FUNCTION wow_living_spend(uuid, text, integer) TO wow_app;
GRANT EXECUTE ON FUNCTION wow_living_refund(uuid) TO wow_app;
GRANT EXECUTE ON FUNCTION wow_living_offer(text, uuid, text, jsonb, bigint, double precision, integer, text) TO wow_app;
GRANT EXECUTE ON FUNCTION wow_living_finish(text, uuid, text, text) TO wow_app;
GRANT EXECUTE ON FUNCTION wow_living_remember(uuid, text, text) TO wow_app;
GRANT SELECT ON entitlements, living_usage, living_missions, living_memory TO wow_app;
