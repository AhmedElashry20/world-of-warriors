-- World of Warriors backend, schema 17: who a player is, with as little known about them as possible.
--
-- An account is made by a device without any form: the device shows a secret it made itself, and only
-- its SHA-256 is kept here. It can be tied to an Epic, Apple, Google, PlayStation or Xbox sign-in
-- (again only a hash of the provider's id for the player), moved to another device by a code used
-- once, copied out, and erased by the player. No name, address, birthday, phone number or place is
-- asked for or kept; the age is a band the player gives once, and none given counts as a child.
--
-- The clients' door (backend/app/front.py) connects as wow_front, which can read and write no table
-- at all: it may only run the functions below.

ALTER TABLE players ADD COLUMN erased_at timestamptz;
ALTER TABLE players ADD COLUMN age_band text CHECK (age_band IN ('child', 'teen', 'adult'));
ALTER TABLE players ADD COLUMN age_set_at timestamptz;
-- When the player last changed the soldier's name (none yet: the number it was made with).
ALTER TABLE characters ADD COLUMN named_at timestamptz;

CREATE TABLE device_keys (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    player_id   uuid NOT NULL REFERENCES players(id),
    key_hash    text NOT NULL UNIQUE CHECK (key_hash ~ '^[0-9a-f]{64}$'),
    platform    text NOT NULL CHECK (platform IN ('mac', 'windows', 'linux', 'ios', 'android', 'ps5', 'xbox')),
    created_at  timestamptz NOT NULL DEFAULT now(),
    -- The day it was last used, not the hour: enough to drop dead devices.
    last_day    date NOT NULL DEFAULT current_date
);
CREATE INDEX device_keys_player ON device_keys (player_id);

CREATE TABLE identity_links (
    subject_hash  text PRIMARY KEY CHECK (subject_hash ~ '^[0-9a-f]{64}$'),
    player_id     uuid NOT NULL REFERENCES players(id),
    provider      text NOT NULL CHECK (provider IN ('epic', 'apple', 'google', 'psn', 'xbox')),
    linked_at     timestamptz NOT NULL DEFAULT now(),
    UNIQUE (player_id, provider)
);

CREATE TABLE move_codes (
    player_id   uuid PRIMARY KEY REFERENCES players(id),
    code_hash   text NOT NULL UNIQUE CHECK (code_hash ~ '^[0-9a-f]{64}$'),
    expires_at  timestamptz NOT NULL
);

-- What may be shown once only (a match ticket, a provider's signed token, a nonce): its hash, kept
-- until it would have run out anyway.
CREATE TABLE used_tokens (
    token_hash  text PRIMARY KEY CHECK (token_hash ~ '^[0-9a-f]{64}$'),
    expires_at  timestamptz NOT NULL
);
CREATE INDEX used_tokens_expiry ON used_tokens (expires_at);

-- A banned player who erases the account does not come back clean by the same sign-in or device:
-- only the hash and the day are kept.
CREATE TABLE barred_keys (
    key_hash   text PRIMARY KEY CHECK (key_hash ~ '^[0-9a-f]{64}$'),
    barred_on  date NOT NULL DEFAULT current_date
);

-- True the first time a token is shown, false after (and for one that has run out).
CREATE FUNCTION wow_use_token(p_hash text, p_expires double precision) RETURNS jsonb
LANGUAGE plpgsql AS $$
BEGIN
    IF p_hash !~ '^[0-9a-f]{64}$' OR to_timestamp(p_expires) <= now() THEN
        RETURN to_jsonb(false);
    END IF;
    DELETE FROM used_tokens WHERE expires_at <= now();
    INSERT INTO used_tokens (token_hash, expires_at) VALUES (p_hash, to_timestamp(p_expires)) ON CONFLICT DO NOTHING;
    RETURN to_jsonb(FOUND);
END;
$$;

-- What the account's page shows.
CREATE FUNCTION wow_account(p_player uuid) RETURNS jsonb
LANGUAGE sql STABLE AS $$
    SELECT jsonb_build_object(
        'id', p.id,
        'created', extract(epoch FROM p.created_at)::bigint,
        'banned', p.banned,
        'age', p.age_band,
        'guest', NOT EXISTS (SELECT 1 FROM identity_links l WHERE l.player_id = p.id),
        'links', (SELECT coalesce(jsonb_agg(l.provider ORDER BY l.linked_at, l.provider), '[]') FROM identity_links l WHERE l.player_id = p.id),
        'devices', (SELECT coalesce(jsonb_agg(jsonb_build_object('platform', d.platform, 'last_day', d.last_day) ORDER BY d.created_at), '[]')
                      FROM device_keys d WHERE d.player_id = p.id),
        'characters', (SELECT coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'level', c.level, 'xp', c.xp,
                                                                    'free_points', c.free_points, 'attributes', c.attributes,
                                                                    'money', a.balance, 'named', c.named_at IS NOT NULL) ORDER BY c.created_at), '[]')
                         FROM characters c LEFT JOIN accounts a ON a.id = 'char:' || c.id WHERE c.player_id = p.id))
      FROM players p WHERE p.id = p_player AND p.erased_at IS NULL;
$$;

-- A soldier for a new account: the plain spread, and "<word> <number>" for a name nobody has.
CREATE FUNCTION wow_first_character(p_player uuid, p_word text) RETURNS uuid
LANGUAGE plpgsql AS $$
DECLARE
    cid   uuid;
    word  text := CASE WHEN p_word IS NULL OR char_length(p_word) NOT BETWEEN 2 AND 8 THEN 'Soldier' ELSE p_word END;
BEGIN
    FOR i IN 1..50 LOOP
        BEGIN
            INSERT INTO characters (player_id, name, attributes, skills)
                VALUES (p_player, word || ' ' || (100000 + floor(random() * 900000))::integer,
                        '{"strength": 6, "endurance": 6, "agility": 6, "reflexes": 6, "stamina": 6, "tactical": 6}',
                        '{"melee": 50, "marksmanship": 50, "tactics": 50, "fitness": 50}')
                RETURNING id INTO cid;
            INSERT INTO accounts (id, character_id) VALUES ('char:' || cid, cid);
            RETURN cid;
        EXCEPTION WHEN unique_violation THEN
            -- (The number is taken: another.)
        END;
    END LOOP;
    RAISE EXCEPTION 'no free name';
END;
$$;

-- The account a device opens, made with a soldier of its own when it has none and `p_make`.
-- Results: found, created, unknown (not made), barred.
CREATE FUNCTION wow_device_account(p_hash text, p_platform text, p_word text, p_make boolean) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    pid  uuid;
BEGIN
    -- The same device twice at once: the second waits, then finds the first's account.
    PERFORM pg_advisory_xact_lock(hashtextextended('device:' || p_hash, 0));
    UPDATE device_keys SET last_day = current_date WHERE key_hash = p_hash RETURNING player_id INTO pid;
    IF FOUND THEN
        RETURN jsonb_build_object('result', 'found', 'account', wow_account(pid));
    END IF;
    IF EXISTS (SELECT 1 FROM barred_keys WHERE key_hash = p_hash) THEN
        RETURN jsonb_build_object('result', 'barred');
    END IF;
    IF NOT p_make THEN
        RETURN jsonb_build_object('result', 'unknown');
    END IF;
    INSERT INTO players (external_id) VALUES ('device:' || gen_random_uuid()) RETURNING id INTO pid;
    INSERT INTO device_keys (player_id, key_hash, platform) VALUES (pid, p_hash, p_platform);
    PERFORM wow_first_character(pid, p_word);
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES ('front', 'account:create', 'created', jsonb_build_object('player', pid, 'platform', p_platform));
    RETURN jsonb_build_object('result', 'created', 'account', wow_account(pid));
END;
$$;

-- Erases a player: what opens the account, what they did and said, and the soldier's name go. What
-- stays is the ledger, whose rows say only "soldier <random id> was paid 40" (it has to balance),
-- on rows that no longer lead to anybody. Results: erased, unknown_player.
CREATE FUNCTION wow_erase_player(p_player uuid, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    was_banned  boolean;
BEGIN
    SELECT banned INTO was_banned FROM players WHERE id = p_player AND erased_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('result', 'unknown_player');
    END IF;
    IF was_banned THEN
        INSERT INTO barred_keys (key_hash)
            SELECT key_hash FROM device_keys WHERE player_id = p_player
            UNION SELECT subject_hash FROM identity_links WHERE player_id = p_player
        ON CONFLICT DO NOTHING;
    END IF;
    DELETE FROM device_keys WHERE player_id = p_player;
    DELETE FROM identity_links WHERE player_id = p_player;
    DELETE FROM move_codes WHERE player_id = p_player;
    DELETE FROM entitlements WHERE player_id = p_player;
    DELETE FROM living_usage WHERE character_id IN (SELECT id FROM characters WHERE player_id = p_player);
    DELETE FROM living_missions WHERE character_id IN (SELECT id FROM characters WHERE player_id = p_player);
    DELETE FROM living_memory WHERE character_id IN (SELECT id FROM characters WHERE player_id = p_player);
    DELETE FROM character_life WHERE character_id IN (SELECT id FROM characters WHERE player_id = p_player);
    DELETE FROM character_story WHERE character_id IN (SELECT id FROM characters WHERE player_id = p_player);
    DELETE FROM character_practice WHERE character_id IN (SELECT id FROM characters WHERE player_id = p_player);
    DELETE FROM character_sessions WHERE character_id IN (SELECT id FROM characters WHERE player_id = p_player);
    UPDATE characters SET name = 'x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 15), level = 1, xp = 0, free_points = 0,
           attributes = '{}', skills = '{}', version = version + 1, updated_at = now(), named_at = NULL
     WHERE player_id = p_player;
    UPDATE players SET external_id = 'erased:' || gen_random_uuid(), erased_at = now(), age_band = NULL, age_set_at = NULL
     WHERE id = p_player;
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES (p_actor, 'account:erase', 'erased', jsonb_build_object('player', p_player));
    RETURN jsonb_build_object('result', 'erased');
END;
$$;

-- Opens an account with a sign-in already tied to it, and adds this device to it.
-- Results: found, not_linked, barred, device_in_use (the device opens another account).
CREATE FUNCTION wow_identity_account(p_subject text, p_hash text, p_platform text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    pid    uuid;
    other  uuid;
BEGIN
    SELECT player_id INTO pid FROM identity_links WHERE subject_hash = p_subject;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('result', CASE WHEN EXISTS (SELECT 1 FROM barred_keys WHERE key_hash = p_subject)
                                                 THEN 'barred' ELSE 'not_linked' END);
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended('device:' || p_hash, 0));
    SELECT player_id INTO other FROM device_keys WHERE key_hash = p_hash;
    IF FOUND AND other <> pid THEN
        RETURN jsonb_build_object('result', 'device_in_use');
    END IF;
    INSERT INTO device_keys (player_id, key_hash, platform) VALUES (pid, p_hash, p_platform)
        ON CONFLICT (key_hash) DO UPDATE SET last_day = current_date;
    RETURN jsonb_build_object('result', 'found', 'account', wow_account(pid));
END;
$$;

-- Results: linked (or already this player's), taken (another account's), provider_in_use (this
-- account already has another sign-in of that kind), barred, unknown_player.
CREATE FUNCTION wow_link_identity(p_player uuid, p_provider text, p_subject text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    owner  uuid;
BEGIN
    PERFORM 1 FROM players WHERE id = p_player AND erased_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('result', 'unknown_player');
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended('subject:' || p_subject, 0));
    IF EXISTS (SELECT 1 FROM barred_keys WHERE key_hash = p_subject) THEN
        RETURN jsonb_build_object('result', 'barred');
    END IF;
    SELECT player_id INTO owner FROM identity_links WHERE subject_hash = p_subject;
    IF FOUND THEN
        RETURN jsonb_build_object('result', CASE WHEN owner = p_player THEN 'linked' ELSE 'taken' END);
    END IF;
    IF EXISTS (SELECT 1 FROM identity_links WHERE player_id = p_player AND provider = p_provider) THEN
        RETURN jsonb_build_object('result', 'provider_in_use');
    END IF;
    INSERT INTO identity_links (subject_hash, player_id, provider) VALUES (p_subject, p_player, p_provider);
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES ('front', 'account:link', 'linked', jsonb_build_object('player', p_player, 'provider', p_provider));
    RETURN jsonb_build_object('result', 'linked');
END;
$$;

-- Results: unlinked, not_linked, last_key (nothing else would open the account).
CREATE FUNCTION wow_unlink_identity(p_player uuid, p_provider text) RETURNS jsonb
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM 1 FROM players WHERE id = p_player FOR UPDATE;
    IF NOT EXISTS (SELECT 1 FROM identity_links WHERE player_id = p_player AND provider = p_provider) THEN
        RETURN jsonb_build_object('result', 'not_linked');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM device_keys WHERE player_id = p_player)
       AND NOT EXISTS (SELECT 1 FROM identity_links WHERE player_id = p_player AND provider <> p_provider) THEN
        RETURN jsonb_build_object('result', 'last_key');
    END IF;
    DELETE FROM identity_links WHERE player_id = p_player AND provider = p_provider;
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES ('front', 'account:unlink', 'unlinked', jsonb_build_object('player', p_player, 'provider', p_provider));
    RETURN jsonb_build_object('result', 'unlinked');
END;
$$;

-- One code at a time per account: a new one ends the last.
CREATE FUNCTION wow_new_move_code(p_player uuid, p_code text, p_ttl integer) RETURNS jsonb
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM players WHERE id = p_player AND erased_at IS NULL) THEN
        RETURN jsonb_build_object('result', 'unknown_player');
    END IF;
    DELETE FROM move_codes WHERE expires_at <= now() AND player_id <> p_player;
    INSERT INTO move_codes (player_id, code_hash, expires_at) VALUES (p_player, p_code, now() + make_interval(secs => p_ttl))
        ON CONFLICT (player_id) DO UPDATE SET code_hash = EXCLUDED.code_hash, expires_at = EXCLUDED.expires_at;
    RETURN jsonb_build_object('result', 'made');
END;
$$;

-- A code from another device: this device now opens that account. The code is spent only when the
-- move is made. Results: moved, bad_code, device_in_use (this device opens another account, and
-- `p_replace` was not said), same (it opens that account already).
CREATE FUNCTION wow_move_device(p_code text, p_hash text, p_platform text, p_replace boolean) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    pid    uuid;
    other  uuid;
BEGIN
    SELECT player_id INTO pid FROM move_codes WHERE code_hash = p_code AND expires_at > now() FOR UPDATE;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('result', 'bad_code');
    END IF;
    IF EXISTS (SELECT 1 FROM barred_keys WHERE key_hash = p_hash) THEN
        RETURN jsonb_build_object('result', 'bad_code');
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended('device:' || p_hash, 0));
    SELECT player_id INTO other FROM device_keys WHERE key_hash = p_hash;
    IF FOUND AND other <> pid THEN
        IF NOT p_replace THEN
            RETURN jsonb_build_object('result', 'device_in_use');
        END IF;
        DELETE FROM device_keys WHERE key_hash = p_hash;
        -- The account this device had: nothing else opens it, so nobody could ever read or erase it.
        IF NOT EXISTS (SELECT 1 FROM device_keys WHERE player_id = other)
           AND NOT EXISTS (SELECT 1 FROM identity_links WHERE player_id = other) THEN
            PERFORM wow_erase_player(other, 'front:replaced');
        END IF;
    END IF;
    DELETE FROM move_codes WHERE player_id = pid;
    INSERT INTO device_keys (player_id, key_hash, platform) VALUES (pid, p_hash, p_platform)
        ON CONFLICT (key_hash) DO UPDATE SET last_day = current_date;
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES ('front', 'account:move', 'moved', jsonb_build_object('player', pid, 'platform', p_platform));
    RETURN jsonb_build_object('result', CASE WHEN other = pid THEN 'same' ELSE 'moved' END, 'account', wow_account(pid));
END;
$$;

-- The age band, once. Growing older is a year at a time; nobody grows younger... but a mistake
-- towards the more careful side is always taken. Results: set, locked, bad_band, unknown_player.
CREATE FUNCTION wow_set_age(p_player uuid, p_band text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    p      players%ROWTYPE;
    ranks  text[] := ARRAY['child', 'teen', 'adult'];
BEGIN
    IF p_band IS NULL OR NOT p_band = ANY (ranks) THEN
        RETURN jsonb_build_object('result', 'bad_band');
    END IF;
    SELECT * INTO p FROM players WHERE id = p_player AND erased_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('result', 'unknown_player');
    END IF;
    IF p.age_band IS NOT NULL AND array_position(ranks, p_band) > array_position(ranks, p.age_band)
       AND p.age_set_at > now() - interval '365 days' THEN
        RETURN jsonb_build_object('result', 'locked');
    END IF;
    UPDATE players SET age_band = p_band, age_set_at = CASE WHEN age_band = p_band THEN age_set_at ELSE now() END WHERE id = p_player;
    RETURN jsonb_build_object('result', 'set');
END;
$$;

-- The first change of name is free, then one in 30 days. Results: renamed, taken, too_soon,
-- not_yours. (The API checks the name's rules before.)
CREATE FUNCTION wow_rename_character(p_player uuid, p_character uuid, p_name text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    c  characters%ROWTYPE;
BEGIN
    SELECT * INTO c FROM characters WHERE id = p_character AND player_id = p_player FOR UPDATE;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('result', 'not_yours');
    END IF;
    IF c.name = p_name THEN
        RETURN jsonb_build_object('result', 'renamed');
    END IF;
    IF c.named_at > now() - interval '30 days' THEN
        RETURN jsonb_build_object('result', 'too_soon');
    END IF;
    BEGIN
        UPDATE characters SET name = p_name, named_at = now(), version = version + 1, updated_at = now() WHERE id = p_character;
    EXCEPTION WHEN unique_violation THEN
        RETURN jsonb_build_object('result', 'taken');
    END;
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES ('front', 'character:rename', 'renamed', jsonb_build_object('character', p_character));
    RETURN jsonb_build_object('result', 'renamed');
END;
$$;

-- Everything kept about a player (their right to a copy).
CREATE FUNCTION wow_account_data(p_player uuid) RETURNS jsonb
LANGUAGE sql STABLE AS $$
    SELECT wow_account(p_player) || jsonb_build_object(
        'linked_at', (SELECT coalesce(jsonb_object_agg(provider, linked_at), '{}') FROM identity_links WHERE player_id = p_player),
        'purchases', (SELECT coalesce(jsonb_agg(jsonb_build_object('feature', feature, 'days', days, 'at', granted_at) ORDER BY granted_at), '[]')
                        FROM entitlement_grants WHERE player_id = p_player),
        'soldiers', (SELECT coalesce(jsonb_agg(jsonb_build_object(
            'id', c.id, 'name', c.name, 'skills', c.skills, 'created', c.created_at,
            'items', (SELECT coalesce(jsonb_object_agg(item_id, count), '{}') FROM account_items WHERE account_id = 'char:' || c.id),
            'missions', (SELECT coalesce(jsonb_agg(mission ORDER BY done_at), '[]') FROM character_story WHERE character_id = c.id),
            'people_remember', (SELECT coalesce(jsonb_object_agg(npc, summary), '{}') FROM living_memory WHERE character_id = c.id),
            'experience', (SELECT coalesce(jsonb_agg(jsonb_build_object('xp', x.amount, 'why', x.reason, 'at', x.applied_at) ORDER BY x.applied_at), '[]')
                             FROM (SELECT * FROM xp_events WHERE character_id = c.id ORDER BY applied_at DESC LIMIT 1000) x),
            'money', (SELECT coalesce(jsonb_agg(jsonb_build_object('money', m.money_delta, 'item', m.item_id, 'count', m.item_delta,
                                                                   'kind', m.kind, 'why', m.reason, 'at', m.applied_at) ORDER BY m.applied_at), '[]')
                        FROM (SELECT e.*, t.kind, t.reason, t.applied_at FROM transaction_entries e JOIN transactions t ON t.id = e.transaction_id
                               WHERE e.account_id = 'char:' || c.id ORDER BY t.applied_at DESC LIMIT 1000) m)
            )), '[]') FROM characters c WHERE c.player_id = p_player))
      FROM players p WHERE p.id = p_player AND p.erased_at IS NULL;
$$;

-- What a game server is told when a ticket is shown to it. Results: ok, banned, unknown_player.
CREATE FUNCTION wow_ticket_player(p_player uuid, p_character uuid) RETURNS jsonb
LANGUAGE sql STABLE AS $$
    SELECT coalesce((SELECT CASE WHEN p.banned THEN jsonb_build_object('result', 'banned')
                                 ELSE jsonb_build_object('result', 'ok', 'name', c.name, 'age', coalesce(p.age_band, 'child')) END
                       FROM players p JOIN characters c ON c.player_id = p.id
                      WHERE p.id = p_player AND c.id = p_character AND p.erased_at IS NULL),
                    jsonb_build_object('result', 'unknown_player'));
$$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'wow_front') THEN
        -- No password here: it is set from the secret manager when the database is provisioned.
        CREATE ROLE wow_front LOGIN;
    END IF;
END
$$;
GRANT USAGE ON SCHEMA public TO wow_front;

DO $$
DECLARE
    f     text;
    door  text;
BEGIN
    FOR f, door IN SELECT * FROM (VALUES
        ('wow_use_token(text, double precision)', 'wow_front, wow_app'),
        ('wow_account(uuid)', 'wow_front'),
        ('wow_account_data(uuid)', 'wow_front'),
        ('wow_first_character(uuid, text)', NULL),
        ('wow_device_account(text, text, text, boolean)', 'wow_front'),
        ('wow_identity_account(text, text, text)', 'wow_front'),
        ('wow_link_identity(uuid, text, text)', 'wow_front'),
        ('wow_unlink_identity(uuid, text)', 'wow_front'),
        ('wow_new_move_code(uuid, text, integer)', 'wow_front'),
        ('wow_move_device(text, text, text, boolean)', 'wow_front'),
        ('wow_set_age(uuid, text)', 'wow_front'),
        ('wow_rename_character(uuid, uuid, text)', 'wow_front'),
        ('wow_erase_player(uuid, text)', 'wow_front, wow_app'),
        ('wow_ticket_player(uuid, uuid)', 'wow_app')) AS v(f, door)
    LOOP
        EXECUTE format('ALTER FUNCTION %s SECURITY DEFINER SET search_path = public, pg_temp', f);
        EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC', f);
        IF door IS NOT NULL THEN
            EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO %s', f, door);
        END IF;
    END LOOP;
END
$$;
-- (Reads of the new tables for support, as every other table; the hashes lead nowhere by themselves.)
GRANT SELECT ON device_keys, identity_links TO wow_app;
