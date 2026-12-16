-- World of Warriors backend, schema 11: skills trained as idempotent events (PROJECT_NOTES.md rule 4).
--
-- Skills grow only from their own activity (PROJECT_NOTES.md section 4): the game server works out each
-- gain by the rules (Wow::Progression::Train: diminishing returns, the day's practice) and sends it
-- as one event with a unique id. wow_add_skill applies it once (the same id again changes
-- nothing), holds every skill to 100 and each gain to 5, and keeps the character's practice per
-- activity for its latest day, which the game reads back with the character (the daily soft limit
-- holds across servers and sessions). The training's experience is a separate wow_add_xp event.
-- Each activity trains only its own skills (training_activities, as Wow::Balance::Activities), and
-- skills are no longer written by a character save (the application role loses UPDATE on them).
-- An event id is one character's: the same id for another character is refused (wow_add_xp too).

CREATE TABLE training_activities (
    activity  text NOT NULL CHECK (activity ~ '^[a-z_]{1,32}$'),
    skill     text NOT NULL CHECK (skill IN ('melee', 'marksmanship', 'tactics', 'fitness')),
    PRIMARY KEY (activity, skill)
);
INSERT INTO training_activities (activity, skill) VALUES
    ('sprint', 'fitness'), ('jump', 'fitness'), ('march', 'fitness'), ('strike', 'melee'), ('aimed_hit', 'marksmanship');

CREATE TABLE skill_events (
    id            text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 64),
    character_id  uuid NOT NULL REFERENCES characters(id),
    activity      text NOT NULL,
    intensity     double precision NOT NULL,
    day           integer NOT NULL,
    gains         jsonb NOT NULL,
    applied_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX skill_events_character ON skill_events (character_id);

CREATE TABLE character_practice (
    character_id  uuid NOT NULL REFERENCES characters(id),
    activity      text NOT NULL CHECK (activity ~ '^[a-z_]{1,32}$'),
    day           integer NOT NULL CHECK (day >= 0),
    amount        double precision NOT NULL CHECK (amount >= 0),
    PRIMARY KEY (character_id, activity)
);

-- Results: applied, duplicate (the character as it is now), or a refusal: bad_event,
-- unknown_character. Every attempt goes in the audit log.
CREATE FUNCTION wow_add_skill(p_id text, p_character uuid, p_activity text, p_intensity double precision, p_day integer,
                              p_gains jsonb, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    c       characters%ROWTYPE;
    g       record;
    v_skills jsonb;
    ok      boolean;
BEGIN
    ok := p_id IS NOT NULL AND char_length(p_id) BETWEEN 1 AND 64 AND p_character IS NOT NULL
          AND p_activity IS NOT NULL AND p_activity ~ '^[a-z_]{1,32}$'
          AND p_intensity IS NOT NULL AND p_intensity <> 'NaN'::double precision AND p_intensity > 0 AND p_intensity <= 10
          AND p_day IS NOT NULL AND p_day BETWEEN 0 AND 10000000
          AND p_gains IS NOT NULL AND jsonb_typeof(p_gains) = 'object' AND p_gains <> '{}'::jsonb;
    IF ok THEN
        -- Numbers 0 .. 5 (none so small a float would not hold it), each for a skill this activity trains.
        ok := NOT EXISTS (SELECT 1 FROM jsonb_each(p_gains) e
                           WHERE jsonb_typeof(e.value) <> 'number'
                              OR NOT EXISTS (SELECT 1 FROM training_activities t WHERE t.activity = p_activity AND t.skill = e.key)
                              OR (e.value)::text::numeric < 0 OR (e.value)::text::numeric > 5
                              OR ((e.value)::text::numeric > 0 AND (e.value)::text::numeric < 1e-9));
    END IF;
    IF NOT ok THEN
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:skill', left(coalesce(p_id, ''), 64), 'bad_event',
                    jsonb_build_object('character', p_character, 'activity', left(coalesce(p_activity, ''), 64)));
        RETURN jsonb_build_object('result', 'bad_event');
    END IF;
    -- Two requests with the same id at once: the second waits here for the first to finish.
    PERFORM pg_advisory_xact_lock(hashtextextended('skill:' || p_id, 0));
    IF EXISTS (SELECT 1 FROM skill_events WHERE id = p_id) THEN
        IF (SELECT character_id FROM skill_events WHERE id = p_id) <> p_character THEN
            INSERT INTO audit_log (actor, action, transaction_id, result, detail)
                VALUES (p_actor, 'progression:skill', p_id, 'bad_event', jsonb_build_object('character', p_character, 'reused', true));
            RETURN jsonb_build_object('result', 'bad_event');
        END IF;
        SELECT * INTO c FROM characters WHERE id = p_character;
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:skill', p_id, 'duplicate', jsonb_build_object('character', p_character));
        RETURN jsonb_build_object('result', 'duplicate', 'skills', c.skills, 'version', c.version);
    END IF;
    SELECT * INTO c FROM characters WHERE id = p_character FOR UPDATE;
    IF NOT FOUND THEN
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:skill', p_id, 'unknown_character', jsonb_build_object('character', p_character));
        RETURN jsonb_build_object('result', 'unknown_character');
    END IF;
    v_skills := c.skills;
    FOR g IN SELECT e.key, (e.value)::text::double precision AS amount FROM jsonb_each(p_gains) e LOOP
        v_skills := jsonb_set(v_skills, ARRAY[g.key],
                              to_jsonb(least(100.0, coalesce((v_skills->>g.key)::double precision, 0) + g.amount)));
    END LOOP;
    UPDATE characters SET skills = v_skills, version = version + 1, updated_at = now()
     WHERE id = p_character RETURNING * INTO c;
    -- The practice of the latest day (an older day's event leaves it as it is).
    INSERT INTO character_practice AS cp (character_id, activity, day, amount)
        VALUES (p_character, p_activity, p_day, p_intensity)
        ON CONFLICT (character_id, activity) DO UPDATE
           SET amount = CASE WHEN EXCLUDED.day = cp.day THEN cp.amount + EXCLUDED.amount
                             WHEN EXCLUDED.day > cp.day THEN EXCLUDED.amount ELSE cp.amount END,
               day = greatest(cp.day, EXCLUDED.day);
    INSERT INTO skill_events (id, character_id, activity, intensity, day, gains)
        VALUES (p_id, p_character, p_activity, p_intensity, p_day, p_gains);
    INSERT INTO audit_log (actor, action, transaction_id, result, detail)
        VALUES (p_actor, 'progression:skill', p_id, 'applied',
                jsonb_build_object('character', p_character, 'activity', p_activity, 'gains', p_gains));
    RETURN jsonb_build_object('result', 'applied', 'skills', c.skills, 'version', c.version);
END
$$;

ALTER FUNCTION wow_add_skill(text, uuid, text, double precision, integer, jsonb, text) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_add_skill(text, uuid, text, double precision, integer, jsonb, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_add_skill(text, uuid, text, double precision, integer, jsonb, text) TO wow_app;
GRANT SELECT ON character_practice TO wow_app;

-- Skills change only through the events above.
REVOKE UPDATE (skills) ON characters FROM wow_app;
GRANT SELECT ON training_activities TO wow_app;

-- wow_add_xp (schema 3) with the same check on a reused id.
CREATE OR REPLACE FUNCTION wow_add_xp(p_id text, p_character uuid, p_amount double precision, p_reason text, p_actor text) RETURNS jsonb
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
        -- Another character's id: refused (its outbox must not take it for delivered).
        IF (SELECT character_id FROM xp_events WHERE id = p_id) <> p_character THEN
            INSERT INTO audit_log (actor, action, transaction_id, result, detail)
                VALUES (p_actor, 'progression:xp', p_id, 'bad_event', jsonb_build_object('character', p_character, 'reused', true));
            RETURN jsonb_build_object('result', 'bad_event');
        END IF;
        SELECT * INTO c FROM characters WHERE id = p_character;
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
ALTER FUNCTION wow_add_xp(text, uuid, double precision, text, text) SECURITY DEFINER SET search_path = public, pg_temp;
