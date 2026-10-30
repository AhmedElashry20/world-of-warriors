-- World of Warriors backend, schema 7: one game server at a time per character.
--
-- A game server claims a character when its player joins and renews the claim while the
-- character is there (its player, or the body a logout leaves for a while); it releases it when
-- the character is gone. A claim lapses on its own at expires_at, so a server that crashed does
-- not hold anyone. Another server's claim is refused while it holds: the same character cannot be
-- played on two servers at once (two bodies, two day counts, two sets of supplies).

CREATE TABLE character_sessions (
    character_id  uuid PRIMARY KEY REFERENCES characters(id),
    server        text NOT NULL CHECK (server ~ '^[A-Za-z0-9_.:-]{1,64}$'),
    expires_at    timestamptz NOT NULL
);

-- Results: claimed (with expires_at, and `previous`: the server that held it last, NULL for the
-- first claim ever: a server that was not the last one knows its own copy of the character is
-- old), held (another server: its name), unknown_character, bad_claim. A claim by the server that
-- holds it renews it. A released claim stays as a lapsed row, so the last holder is known.
CREATE FUNCTION wow_claim_session(p_character uuid, p_server text, p_ttl integer, p_actor text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    s     character_sessions%ROWTYPE;
    prev  text;
BEGIN
    IF p_character IS NULL OR p_server IS NULL OR p_server !~ '^[A-Za-z0-9_.:-]{1,64}$' OR p_ttl IS NULL OR p_ttl NOT BETWEEN 5 AND 600 THEN
        RETURN jsonb_build_object('result', 'bad_claim');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM characters WHERE id = p_character) THEN
        RETURN jsonb_build_object('result', 'unknown_character');
    END IF;
    -- One character at a time (two servers claiming at once: the second waits, then sees the first).
    PERFORM pg_advisory_xact_lock(hashtextextended('session:' || p_character::text, 0));
    SELECT server INTO prev FROM character_sessions WHERE character_id = p_character;
    INSERT INTO character_sessions AS cs (character_id, server, expires_at)
        VALUES (p_character, p_server, now() + make_interval(secs => p_ttl))
    ON CONFLICT (character_id) DO UPDATE SET server = EXCLUDED.server, expires_at = EXCLUDED.expires_at
        WHERE cs.server = EXCLUDED.server OR cs.expires_at <= now()
    RETURNING * INTO s;
    IF FOUND THEN
        RETURN jsonb_build_object('result', 'claimed', 'expires_at', s.expires_at, 'previous', prev);
    END IF;
    SELECT * INTO s FROM character_sessions WHERE character_id = p_character;
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES (p_actor, 'session:claim', 'held', jsonb_build_object('character', p_character, 'server', p_server, 'held_by', s.server));
    RETURN jsonb_build_object('result', 'held', 'server', s.server, 'expires_at', s.expires_at);
END;
$$;

-- Releases the claim if this server holds it (released, or not_held): it lapses now, the row
-- kept as the last holder. Audited.
CREATE FUNCTION wow_release_session(p_character uuid, p_server text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
    done boolean;
BEGIN
    UPDATE character_sessions SET expires_at = now()
     WHERE character_id = p_character AND server = p_server AND expires_at > now();
    done := FOUND;
    INSERT INTO audit_log (actor, action, result, detail)
        VALUES ('server:' || coalesce(p_server, '?'), 'session:release', CASE WHEN done THEN 'released' ELSE 'not_held' END,
                jsonb_build_object('character', p_character));
    RETURN jsonb_build_object('result', CASE WHEN done THEN 'released' ELSE 'not_held' END);
END;
$$;

ALTER FUNCTION wow_claim_session(uuid, text, integer, text) SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION wow_release_session(uuid, text) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_claim_session(uuid, text, integer, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION wow_release_session(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_claim_session(uuid, text, integer, text) TO wow_app;
GRANT EXECUTE ON FUNCTION wow_release_session(uuid, text) TO wow_app;
GRANT SELECT ON character_sessions TO wow_app;
