-- World of Warriors backend, schema 10: the story missions a character has done.
--
-- A game server records a mission won (once per character: a second time changes nothing), and
-- reads the list to pick the next mission. The mission's experience goes through wow_add_xp with
-- an id of the mission and the character, so it is given once too.

CREATE TABLE character_story (
    character_id  uuid NOT NULL REFERENCES characters(id),
    mission       text NOT NULL CHECK (mission ~ '^[a-z0-9_]{1,64}$'),
    done_at       timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (character_id, mission)
);

-- Results: done, already, unknown_character, bad_mission.
CREATE FUNCTION wow_story_done(p_character uuid, p_mission text, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
BEGIN
    IF p_character IS NULL OR p_mission IS NULL OR p_mission !~ '^[a-z0-9_]{1,64}$' THEN
        RETURN jsonb_build_object('result', 'bad_mission');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM characters WHERE id = p_character) THEN
        RETURN jsonb_build_object('result', 'unknown_character');
    END IF;
    INSERT INTO character_story (character_id, mission) VALUES (p_character, p_mission) ON CONFLICT DO NOTHING;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('result', 'already');
    END IF;
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES (p_actor, 'story:done', 'done', jsonb_build_object('character', p_character, 'mission', p_mission));
    RETURN jsonb_build_object('result', 'done');
END;
$$;

ALTER FUNCTION wow_story_done(uuid, text, text) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_story_done(uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_story_done(uuid, text, text) TO wow_app;
GRANT SELECT ON character_story TO wow_app;
