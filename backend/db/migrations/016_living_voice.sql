-- World of Warriors backend, schema 16: the Living World's voices (docs/LIVING_WORLD.md).
--
-- A person's line, once said, is kept to be spoken: its text, voice and language are noted when it
-- is said (wow_living_voice_want), and its recording (IMA ADPCM, backend/app/adpcm.py) is stored
-- the first time it is asked for (wow_living_voice_put). A line said again in the same voice is the
-- same row (its id is a hash of the four): the text-to-speech service is paid once for it.

CREATE TABLE living_voice (
    id          text PRIMARY KEY CHECK (id ~ '^[0-9a-f]{40}$'),
    provider    text NOT NULL CHECK (provider ~ '^[a-z]{1,16}$'),
    voice       text NOT NULL CHECK (char_length(voice) BETWEEN 1 AND 128),
    lang        text NOT NULL CHECK (lang IN ('ar', 'en')),
    line        text NOT NULL CHECK (char_length(line) BETWEEN 1 AND 1000),
    audio       bytea CHECK (audio IS NULL OR octet_length(audio) <= 2000000),
    created_at  timestamptz NOT NULL DEFAULT now(),
    spoken_at   timestamptz
);

CREATE FUNCTION wow_living_voice_want(p_id text, p_provider text, p_voice text, p_lang text, p_line text) RETURNS void
LANGUAGE sql AS $$
    INSERT INTO living_voice (id, provider, voice, lang, line) VALUES (p_id, p_provider, p_voice, p_lang, p_line)
        ON CONFLICT (id) DO NOTHING;
$$;

-- Stored once (a second recording of the same line changes nothing).
CREATE FUNCTION wow_living_voice_put(p_id text, p_audio bytea) RETURNS boolean
LANGUAGE sql AS $$
    UPDATE living_voice SET audio = p_audio, spoken_at = now() WHERE id = p_id AND audio IS NULL RETURNING true;
$$;

ALTER FUNCTION wow_living_voice_want(text, text, text, text, text) SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION wow_living_voice_put(text, bytea) SECURITY DEFINER SET search_path = public, pg_temp;
REVOKE ALL ON FUNCTION wow_living_voice_want(text, text, text, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION wow_living_voice_put(text, bytea) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION wow_living_voice_want(text, text, text, text, text) TO wow_app;
GRANT EXECUTE ON FUNCTION wow_living_voice_put(text, bytea) TO wow_app;
GRANT SELECT ON living_voice TO wow_app;
