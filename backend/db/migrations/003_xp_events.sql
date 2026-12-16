-- World of Warriors backend, schema 3: experience as idempotent events (PROJECT_NOTES.md rule 4, as money).
-- A match's (or a mission's) experience is one event with a unique id, applied by wow_add_xp():
-- the same id twice changes nothing, so a lost reply is simply sent again and nothing is lost or
-- doubled. Level-ups happen here, by the game's rules (Wow::Progression::AddXp in
-- unreal/Source/WorldOfWarriors/Rules/WowRules.cpp): XP to the next level = round(100 * level^1.5),
-- one attribute point per level, at most level 60 (then xp stays 0). The application role can no
-- longer write level or xp itself.

ALTER TABLE characters ADD COLUMN free_points integer NOT NULL DEFAULT 0 CHECK (free_points BETWEEN 0 AND 60);

CREATE TABLE xp_events (
    id            text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 64),
    character_id  uuid NOT NULL REFERENCES characters(id),
    amount        double precision NOT NULL CHECK (amount > 0 AND amount <= 100000),
    reason        text NOT NULL DEFAULT '',
    level_after   integer NOT NULL,
    applied_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX xp_events_character ON xp_events (character_id);

-- Results: applied, duplicate (the character as it is now), or a refusal: bad_event,
-- unknown_character. Every attempt goes in the audit log.
CREATE FUNCTION wow_add_xp(p_id text, p_character uuid, p_amount double precision, p_reason text, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    c       characters%ROWTYPE;
    need    double precision;
    gained  integer := 0;
    lvl     integer;
    total   double precision;
BEGIN
    IF p_id IS NULL OR char_length(p_id) NOT BETWEEN 1 AND 64 OR p_character IS NULL
       OR p_amount IS NULL OR p_amount = 'NaN'::double precision OR p_amount <= 0 OR p_amount > 100000 THEN
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:xp', left(coalesce(p_id, ''), 64), 'bad_event',
                    jsonb_build_object('character', p_character, 'amount', p_amount));
        RETURN jsonb_build_object('result', 'bad_event');
    END IF;
    -- Two requests with the same id at once: the second waits here for the first to finish.
    PERFORM pg_advisory_xact_lock(hashtextextended('xp:' || p_id, 0));
    IF EXISTS (SELECT 1 FROM xp_events WHERE id = p_id) THEN
        SELECT * INTO c FROM characters WHERE id = (SELECT character_id FROM xp_events WHERE id = p_id);
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:xp', p_id, 'duplicate', jsonb_build_object('character', p_character));
        RETURN jsonb_build_object('result', 'duplicate', 'level', c.level, 'xp', c.xp, 'free_points', c.free_points, 'version', c.version);
    END IF;
    SELECT * INTO c FROM characters WHERE id = p_character FOR UPDATE;
    IF NOT FOUND THEN
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:xp', p_id, 'unknown_character', jsonb_build_object('character', p_character));
        RETURN jsonb_build_object('result', 'unknown_character');
    END IF;
    lvl := c.level;
    total := c.xp;
    IF lvl < 60 THEN
        total := total + p_amount;
        LOOP
            need := round(100 * power(lvl::double precision, 1.5));
            EXIT WHEN lvl >= 60 OR total < need;
            total := total - need;
            lvl := lvl + 1;
            gained := gained + 1;
        END LOOP;
        IF lvl >= 60 THEN
            total := 0;
        END IF;
    END IF;
    UPDATE characters SET level = lvl, xp = total, free_points = least(60, free_points + gained),
           version = version + 1, updated_at = now()
     WHERE id = p_character RETURNING * INTO c;
    INSERT INTO xp_events (id, character_id, amount, reason, level_after)
        VALUES (p_id, p_character, p_amount, left(coalesce(p_reason, ''), 200), lvl);
    INSERT INTO audit_log (actor, action, transaction_id, result, detail)
        VALUES (p_actor, 'progression:xp', p_id, 'applied',
                jsonb_build_object('character', p_character, 'amount', p_amount, 'levels', gained));
    RETURN jsonb_build_object('result', 'applied', 'level', c.level, 'xp', c.xp, 'free_points', c.free_points,
                              'version', c.version, 'levels_gained', gained);
END
$$;

-- The application: experience only through the function; it may spend points (attributes and
-- free_points together, on a save), never set the level or the xp.
REVOKE UPDATE (level, xp) ON characters FROM wow_app;
GRANT UPDATE (free_points) ON characters TO wow_app;
ALTER FUNCTION wow_add_xp(text, uuid, double precision, text, text) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_add_xp(text, uuid, double precision, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_add_xp(text, uuid, double precision, text, text) TO wow_app;
