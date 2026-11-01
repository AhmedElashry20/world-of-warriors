-- World of Warriors backend, schema 9: a Life character's state between servers.
--
-- What is not money or items (those are the ledger's): the body's health and needs, its gear, the
-- day's takes, its parcel and the day's counts, as the game server writes it (Wow::LifeSave,
-- text). Saved only by the server that holds the character's claim (schema 7), each save with the
-- version it read (a stale one is refused), so two servers never write over each other.

CREATE TABLE character_life (
    character_id  uuid PRIMARY KEY REFERENCES characters(id),
    state         text NOT NULL CHECK (octet_length(state) <= 16384),
    version       integer NOT NULL CHECK (version > 0),
    server        text NOT NULL,
    updated_at    timestamptz NOT NULL DEFAULT now()
);

-- Results: saved (the new version), stale (another version is there now), not_holder (this server
-- does not hold the claim), unknown_character, bad_state.
CREATE FUNCTION wow_save_life(p_character uuid, p_server text, p_version integer, p_state text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    now_version integer;
BEGIN
    IF p_character IS NULL OR p_server IS NULL OR p_version IS NULL OR p_version < 0 OR p_state IS NULL
       OR octet_length(p_state) > 16384 THEN
        RETURN jsonb_build_object('result', 'bad_state');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM characters WHERE id = p_character) THEN
        RETURN jsonb_build_object('result', 'unknown_character');
    END IF;
    PERFORM pg_advisory_xact_lock(hashtextextended('session:' || p_character::text, 0));
    IF NOT EXISTS (SELECT 1 FROM character_sessions WHERE character_id = p_character AND server = p_server AND expires_at > now()) THEN
        INSERT INTO audit_log (actor, action, result, detail)
            VALUES ('server:' || p_server, 'life:save', 'not_holder', jsonb_build_object('character', p_character));
        RETURN jsonb_build_object('result', 'not_holder');
    END IF;
    SELECT version INTO now_version FROM character_life WHERE character_id = p_character FOR UPDATE;
    IF coalesce(now_version, 0) <> p_version THEN
        INSERT INTO audit_log (actor, action, result, detail)
            VALUES ('server:' || p_server, 'life:save', 'stale', jsonb_build_object('character', p_character, 'version', p_version, 'now', now_version));
        RETURN jsonb_build_object('result', 'stale', 'version', coalesce(now_version, 0));
    END IF;
    INSERT INTO character_life AS l (character_id, state, version, server)
        VALUES (p_character, p_state, p_version + 1, p_server)
    ON CONFLICT (character_id) DO UPDATE SET state = EXCLUDED.state, version = EXCLUDED.version, server = EXCLUDED.server, updated_at = now();
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES ('server:' || p_server, 'life:save', 'saved', jsonb_build_object('character', p_character, 'version', p_version + 1));
    RETURN jsonb_build_object('result', 'saved', 'version', p_version + 1);
END;
$$;

ALTER FUNCTION wow_save_life(uuid, text, integer, text) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_save_life(uuid, text, integer, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_save_life(uuid, text, integer, text) TO wow_app;
GRANT SELECT ON character_life TO wow_app;
