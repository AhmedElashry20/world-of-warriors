-- World of Warriors backend, schema 12: a free attribute point spent as an idempotent event.
--
-- A level gives one attribute point (schema 3). The game server spends one when the player asks
-- (Wow::Progression::SpendPoint: an attribute up by one, at most 20) and sends it as an event with
-- a unique id; wow_spend_point applies it once, never below zero points and never past 20. Unlike
-- a character save it carries no version, so the training events that change the version all the
-- time cannot make it stale.

CREATE TABLE point_events (
    id            text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 64),
    character_id  uuid NOT NULL REFERENCES characters(id),
    attribute     text NOT NULL,
    applied_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX point_events_character ON point_events (character_id);

-- Results: applied, duplicate (the character as it is now), or a refusal: no_points, at_cap,
-- bad_event, unknown_character. Every attempt goes in the audit log.
CREATE FUNCTION wow_spend_point(p_id text, p_character uuid, p_attribute text, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    c  characters%ROWTYPE;
    v  numeric;
BEGIN
    IF p_id IS NULL OR char_length(p_id) NOT BETWEEN 1 AND 64 OR p_character IS NULL
       OR p_attribute IS NULL OR p_attribute NOT IN ('strength', 'endurance', 'agility', 'reflexes', 'stamina', 'tactical') THEN
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:point', left(coalesce(p_id, ''), 64), 'bad_event',
                    jsonb_build_object('character', p_character, 'attribute', left(coalesce(p_attribute, ''), 32)));
        RETURN jsonb_build_object('result', 'bad_event');
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended('point:' || p_id, 0));
    IF EXISTS (SELECT 1 FROM point_events WHERE id = p_id) THEN
        IF (SELECT character_id FROM point_events WHERE id = p_id) <> p_character THEN
            INSERT INTO audit_log (actor, action, transaction_id, result, detail)
                VALUES (p_actor, 'progression:point', p_id, 'bad_event', jsonb_build_object('character', p_character, 'reused', true));
            RETURN jsonb_build_object('result', 'bad_event');
        END IF;
        SELECT * INTO c FROM characters WHERE id = p_character;
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:point', p_id, 'duplicate', jsonb_build_object('character', p_character));
        RETURN jsonb_build_object('result', 'duplicate', 'attributes', c.attributes, 'free_points', c.free_points, 'version', c.version);
    END IF;
    SELECT * INTO c FROM characters WHERE id = p_character FOR UPDATE;
    IF NOT FOUND THEN
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:point', p_id, 'unknown_character', jsonb_build_object('character', p_character));
        RETURN jsonb_build_object('result', 'unknown_character');
    END IF;
    v := coalesce((c.attributes->>p_attribute)::numeric, 0);
    -- (20: the rules' Balance::AttributeCap, PROJECT_NOTES.md section 4.)
    IF c.free_points < 1 OR v + 1 > 20 THEN
        INSERT INTO audit_log (actor, action, transaction_id, result, detail)
            VALUES (p_actor, 'progression:point', p_id, CASE WHEN c.free_points < 1 THEN 'no_points' ELSE 'at_cap' END,
                    jsonb_build_object('character', p_character, 'attribute', p_attribute));
        RETURN jsonb_build_object('result', CASE WHEN c.free_points < 1 THEN 'no_points' ELSE 'at_cap' END,
                                  'attributes', c.attributes, 'free_points', c.free_points);
    END IF;
    UPDATE characters SET attributes = jsonb_set(attributes, ARRAY[p_attribute], to_jsonb(v + 1)),
           free_points = free_points - 1, version = version + 1, updated_at = now()
     WHERE id = p_character RETURNING * INTO c;
    INSERT INTO point_events (id, character_id, attribute) VALUES (p_id, p_character, p_attribute);
    INSERT INTO audit_log (actor, action, transaction_id, result, detail)
        VALUES (p_actor, 'progression:point', p_id, 'applied', jsonb_build_object('character', p_character, 'attribute', p_attribute));
    RETURN jsonb_build_object('result', 'applied', 'attributes', c.attributes, 'free_points', c.free_points, 'version', c.version);
END
$$;

ALTER FUNCTION wow_spend_point(text, uuid, text, text) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_spend_point(text, uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_spend_point(text, uuid, text, text) TO wow_app;
