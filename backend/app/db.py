"""Database access for the API.

`PsqlDatabase` runs each statement through the psql client with psql variables (`:'name'`, which
psql quotes as a literal), so no value is ever pasted into SQL text. It needs no Python driver,
which is why it is the one tested in the cloud session (no package index reachable there). It
starts a process per call: fine for the first slice, too slow for load; `PsycopgDatabase` is the
production adapter (same interface, parameterized queries, a connection pool) and the tests run it
too wherever psycopg is installed.
"""

from __future__ import annotations

import json
import subprocess
from typing import Any, Protocol


class Conflict(Exception):
    """A save carried a stale version (someone else saved first)."""


class Database(Protocol):
    def ping(self) -> bool: ...
    def create_player(self, external_id: str) -> str: ...
    def set_banned(self, player_id: str, banned: bool, actor: str, reason: str = "") -> bool: ...
    def create_character(self, player_id: str, name: str, attributes: dict, skills: dict) -> str | None: ...
    def get_character(self, character_id: str) -> dict | None: ...
    def save_character(self, character_id: str, version: int, fields: dict) -> int: ...
    def add_xp(self, event_id: str, character_id: str, amount: float, reason: str, actor: str) -> dict: ...
    def add_skill(self, event_id: str, character_id: str, activity: str, intensity: float, day: int, gains: dict, actor: str) -> dict: ...
    def spend_point(self, event_id: str, character_id: str, attribute: str, actor: str) -> dict: ...
    def apply_transaction(self, payload: dict, actor: str) -> dict: ...
    def get_account(self, account_id: str) -> dict | None: ...
    def claim_session(self, character_id: str, server: str, ttl: int, actor: str) -> dict: ...
    def release_session(self, character_id: str, server: str) -> dict: ...
    def get_life(self, character_id: str) -> dict | None: ...
    def story_done(self, character_id: str, mission: str, actor: str) -> dict: ...
    def get_story(self, character_id: str) -> list: ...
    def save_life(self, character_id: str, server: str, version: int, state: str) -> dict: ...
    def audit(self, actor: str, action: str, result: str, detail: dict) -> None: ...
    def grant_entitlement(self, grant_id: str, player_id: str, feature: str, days: int, source: str, actor: str) -> dict: ...
    def living_spend(self, character_id: str, feature: str, limit: int) -> dict: ...
    def living_refund(self, character_id: str) -> None: ...
    def living_memory(self, character_id: str, npc: str) -> str: ...
    def living_remember(self, character_id: str, npc: str, summary: str) -> None: ...
    def living_offer(self, mission: dict, character_id: str, max_open: int, actor: str) -> dict: ...
    def living_finish(self, mission_id: str, character_id: str, state: str, actor: str) -> dict: ...
    def voice_want(self, line_id: str, provider: str, voice: str, lang: str, line: str) -> None: ...
    def living_history(self, character_id: str, npc: str) -> list: ...
    def voice_get(self, line_id: str) -> dict | None: ...
    def voice_put(self, line_id: str, audio: bytes) -> None: ...
    def ask(self, statement: str, **values: Any) -> Any: ...


# Each statement is a psql script; values arrive as psql variables only.
_SQL = {
    "ping": "SELECT 1;",
    # (Insert-or-find without UPDATE rights: a no-op upsert would need them.)
    "create_player": "WITH n AS (INSERT INTO players (external_id) VALUES (:'external_id') "
                     "ON CONFLICT (external_id) DO NOTHING RETURNING id) "
                     "SELECT id FROM n UNION ALL SELECT id FROM players WHERE external_id = :'external_id' LIMIT 1;",
    "set_banned": "UPDATE players SET banned = (:'banned')::boolean WHERE id = (:'player_id')::uuid RETURNING id;",
    # A character and its account, together.
    "create_character": """
        WITH c AS (
            INSERT INTO characters (player_id, name, attributes, skills)
            SELECT (:'player_id')::uuid, :'name', (:'attributes')::jsonb, (:'skills')::jsonb
            WHERE NOT EXISTS (SELECT 1 FROM characters WHERE lower(name) = lower(:'name'))
            RETURNING id)
        INSERT INTO accounts (id, character_id) SELECT 'char:' || id, id FROM c RETURNING character_id;""",
    "get_character": "SELECT row_to_json(c) FROM (SELECT id, player_id, name, attributes, skills, level, xp, free_points, version, "
                     "extract(epoch FROM created_at)::double precision AS created, "
                     "(SELECT coalesce(json_object_agg(p.activity, json_build_object('day', p.day, 'amount', p.amount)), '{}') "
                     "FROM character_practice p WHERE p.character_id = ch.id) AS practice "
                     "FROM characters ch WHERE ch.id = (:'id')::uuid) c;",
    # Optimistic lock: only the version read can be saved over. Level and xp only change through
    # experience events (wow_add_xp), skills through training events (wow_add_skill); attributes
    # only go up, by the free points spent.
    "save_character": """
        UPDATE characters c SET attributes = n.a,
               free_points = (:'free_points')::integer, version = c.version + 1, updated_at = now()
          FROM (SELECT (:'attributes')::jsonb AS a) n
         WHERE c.id = (:'id')::uuid AND c.version = (:'version')::integer
           AND (:'free_points')::integer BETWEEN 0 AND c.free_points
           AND NOT EXISTS (SELECT 1 FROM jsonb_each_text(c.attributes) o
                            WHERE coalesce((n.a->>o.key)::numeric, -1) < o.value::numeric)
           AND (SELECT sum(value::numeric) FROM jsonb_each_text(n.a))
             - (SELECT sum(value::numeric) FROM jsonb_each_text(c.attributes)) = c.free_points - (:'free_points')::integer
        RETURNING c.version;""",
    "add_xp": "SELECT wow_add_xp(:'id', (:'character')::uuid, (:'amount')::double precision, :'reason', :'actor');",
    "spend_point": "SELECT wow_spend_point(:'id', (:'character')::uuid, :'attribute', :'actor');",
    "add_skill": "SELECT wow_add_skill(:'id', (:'character')::uuid, :'activity', (:'intensity')::double precision, "
                 "(:'day')::integer, (:'gains')::jsonb, :'actor');",
    "apply_transaction": "SELECT wow_apply_transaction((:'payload')::jsonb, :'actor');",
    "get_account": """
        SELECT json_build_object('id', a.id, 'balance', a.balance,
               'items', coalesce((SELECT json_object_agg(item_id, count) FROM account_items WHERE account_id = a.id), '{}'))
          FROM accounts a WHERE a.id = :'id';""",
    "claim_session": "SELECT wow_claim_session((:'character')::uuid, :'server', (:'ttl')::integer, :'actor');",
    "release_session": "SELECT wow_release_session((:'character')::uuid, :'server');",
    "get_life": "SELECT json_build_object('state', state, 'version', version) FROM character_life WHERE character_id = (:'character')::uuid;",
    "save_life": "SELECT wow_save_life((:'character')::uuid, :'server', (:'version')::integer, :'state');",
    "story_done": "SELECT wow_story_done((:'character')::uuid, :'mission', :'actor');",
    "get_story": "SELECT coalesce(json_agg(mission ORDER BY done_at, mission), '[]') FROM character_story WHERE character_id = (:'character')::uuid;",
    # The Living World mode (schema 15).
    "grant_entitlement": "SELECT wow_grant_entitlement(:'id', (:'player')::uuid, :'feature', (:'days')::integer, :'source', :'actor');",
    "living_spend": "SELECT wow_living_spend((:'character')::uuid, :'feature', (:'limit')::integer);",
    "living_refund": "SELECT wow_living_refund((:'character')::uuid);",
    "living_memory": "SELECT summary FROM living_memory WHERE character_id = (:'character')::uuid AND npc = :'npc';",
    "living_remember": "SELECT wow_living_remember((:'character')::uuid, :'npc', :'summary');",
    "living_offer": "SELECT wow_living_offer(:'id', (:'character')::uuid, :'npc', (:'spec')::jsonb, (:'money')::bigint, "
                    "(:'xp')::double precision, (:'max_open')::integer, :'actor');",
    "living_finish": "SELECT wow_living_finish(:'id', (:'character')::uuid, :'state', :'actor');",
    # The last missions a person gave a character (not the ones only offered), newest first.
    "living_history": "SELECT coalesce(json_agg(t), '[]') FROM (SELECT spec->>'title' AS title, state, "
                      "(SELECT count(*) FROM jsonb_array_elements(CASE WHEN jsonb_typeof(spec->'steps') = 'array' "
                      "THEN spec->'steps' ELSE '[]'::jsonb END)) AS steps FROM living_missions "
                      "WHERE character_id = (:'character')::uuid AND npc = :'npc' AND state IN ('accepted', 'done', 'failed') "
                      "ORDER BY updated_at DESC, id LIMIT 3) t;",
    "voice_want": "SELECT wow_living_voice_want(:'id', :'provider', :'voice', :'lang', :'line');",
    "voice_get": "SELECT json_build_object('provider', provider, 'voice', voice, 'lang', lang, 'line', line, "
                 "'audio', encode(audio, 'hex')) FROM living_voice WHERE id = :'id';",
    "voice_put": "SELECT wow_living_voice_put(:'id', decode(:'audio', 'hex'));",
    # Accounts and tickets (schema 17); the clients' door runs these as wow_front, functions only.
    "use_token": "SELECT wow_use_token(:'hash', (:'expires')::double precision);",
    "account": "SELECT wow_account((:'player')::uuid);",
    "account_data": "SELECT wow_account_data((:'player')::uuid);",
    "device_account": "SELECT wow_device_account(:'hash', :'platform', :'word', (:'make')::boolean);",
    "identity_account": "SELECT wow_identity_account(:'subject', :'hash', :'platform');",
    "link_identity": "SELECT wow_link_identity((:'player')::uuid, :'provider', :'subject');",
    "unlink_identity": "SELECT wow_unlink_identity((:'player')::uuid, :'provider');",
    "new_move_code": "SELECT wow_new_move_code((:'player')::uuid, :'code', (:'ttl')::integer);",
    "move_device": "SELECT wow_move_device(:'code', :'hash', :'platform', (:'replace')::boolean);",
    "set_age": "SELECT wow_set_age((:'player')::uuid, :'band');",
    "rename_character": "SELECT wow_rename_character((:'player')::uuid, (:'character')::uuid, :'name');",
    "erase_player": "SELECT wow_erase_player((:'player')::uuid, :'actor');",
    "ticket_player": "SELECT wow_ticket_player((:'player')::uuid, (:'character')::uuid);",
    "audit": "INSERT INTO audit_log (actor, action, result, detail) VALUES (:'actor', :'action', :'result', (:'detail')::jsonb);",
}


class PsqlDatabase:
    def __init__(self, url: str, psql: str = "psql") -> None:
        self.url = url
        self.psql = psql

    def _run(self, statement: str, /, **values: Any) -> list[str]:
        args = [self.psql, self.url, "-X", "-q", "-At", "-v", "ON_ERROR_STOP=1"]
        for key, value in values.items():
            text = value if isinstance(value, str) else json.dumps(value)
            if "\x00" in text:
                raise ValueError("NUL in a value")
            args += ["-v", f"{key}={text}"]
        out = subprocess.run(args, input=_SQL[statement], capture_output=True, text=True, check=False)
        if out.returncode != 0:
            raise RuntimeError(out.stderr.strip())
        return [line for line in out.stdout.splitlines() if line]

    def ping(self) -> bool:
        return self._run("ping") == ["1"]

    def ask(self, statement: str, **values: Any) -> Any:
        """One of the statements that answer with one JSON value (None: no row, or null)."""
        rows = self._run(statement, **values)
        return json.loads(rows[0]) if rows else None

    def create_player(self, external_id: str) -> str:
        return self._run("create_player", external_id=external_id)[0]

    def set_banned(self, player_id: str, banned: bool, actor: str, reason: str = "") -> bool:
        done = bool(self._run("set_banned", player_id=player_id, banned="true" if banned else "false"))
        self.audit(actor, "admin:ban" if banned else "admin:unban", "done" if done else "not_found", {"player": player_id, "reason": reason})
        return done

    def create_character(self, player_id: str, name: str, attributes: dict, skills: dict) -> str | None:
        try:
            rows = self._run("create_character", player_id=player_id, name=name, attributes=attributes, skills=skills)
        except RuntimeError as e:
            # Two creations of one name at the same moment: the unique index stops the second.
            if "characters_name_unique" in str(e):
                return None
            raise
        return rows[0] if rows else None

    def get_character(self, character_id: str) -> dict | None:
        rows = self._run("get_character", id=character_id)
        return json.loads(rows[0]) if rows else None

    def save_character(self, character_id: str, version: int, fields: dict) -> int:
        rows = self._run("save_character", id=character_id, version=str(version), attributes=fields["attributes"],
                         free_points=str(fields["free_points"]))
        if not rows:
            raise Conflict(character_id)
        return int(rows[0])

    def add_xp(self, event_id: str, character_id: str, amount: float, reason: str, actor: str) -> dict:
        return json.loads(self._run("add_xp", id=event_id, character=character_id, amount=repr(float(amount)), reason=reason, actor=actor)[0])

    def spend_point(self, event_id: str, character_id: str, attribute: str, actor: str) -> dict:
        return json.loads(self._run("spend_point", id=event_id, character=character_id, attribute=attribute, actor=actor)[0])

    def add_skill(self, event_id: str, character_id: str, activity: str, intensity: float, day: int, gains: dict, actor: str) -> dict:
        return json.loads(self._run("add_skill", id=event_id, character=character_id, activity=activity, intensity=repr(float(intensity)),
                                    day=str(int(day)), gains=gains, actor=actor)[0])

    def apply_transaction(self, payload: dict, actor: str) -> dict:
        return json.loads(self._run("apply_transaction", payload=payload, actor=actor)[0])

    def get_account(self, account_id: str) -> dict | None:
        rows = self._run("get_account", id=account_id)
        return json.loads(rows[0]) if rows else None

    def claim_session(self, character_id: str, server: str, ttl: int, actor: str) -> dict:
        return json.loads(self._run("claim_session", character=character_id, server=server, ttl=str(int(ttl)), actor=actor)[0])

    def release_session(self, character_id: str, server: str) -> dict:
        return json.loads(self._run("release_session", character=character_id, server=server)[0])

    def get_life(self, character_id: str) -> dict | None:
        rows = self._run("get_life", character=character_id)
        return json.loads(rows[0]) if rows else None

    def story_done(self, character_id: str, mission: str, actor: str) -> dict:
        return json.loads(self._run("story_done", character=character_id, mission=mission, actor=actor)[0])

    def get_story(self, character_id: str) -> list:
        rows = self._run("get_story", character=character_id)
        return json.loads(rows[0]) if rows else []

    def save_life(self, character_id: str, server: str, version: int, state: str) -> dict:
        return json.loads(self._run("save_life", character=character_id, server=server, version=str(int(version)), state=state)[0])

    def audit(self, actor: str, action: str, result: str, detail: dict) -> None:
        self._run("audit", actor=actor, action=action, result=result, detail=detail)

    def grant_entitlement(self, grant_id: str, player_id: str, feature: str, days: int, source: str, actor: str) -> dict:
        return json.loads(self._run("grant_entitlement", id=grant_id, player=player_id, feature=feature, days=str(int(days)),
                                    source=source, actor=actor)[0])

    def living_spend(self, character_id: str, feature: str, limit: int) -> dict:
        return json.loads(self._run("living_spend", character=character_id, feature=feature, limit=str(int(limit)))[0])

    def living_refund(self, character_id: str) -> None:
        self._run("living_refund", character=character_id)

    def living_memory(self, character_id: str, npc: str) -> str:
        # (psql prints one line per row; a summary has no newlines: clean_text folds them.)
        rows = self._run("living_memory", character=character_id, npc=npc)
        return rows[0] if rows else ""

    def living_remember(self, character_id: str, npc: str, summary: str) -> None:
        self._run("living_remember", character=character_id, npc=npc, summary=summary)

    def living_offer(self, mission: dict, character_id: str, max_open: int, actor: str) -> dict:
        return json.loads(self._run("living_offer", id=mission["id"], character=character_id, npc=mission["npc"], spec=mission["spec"],
                                    money=str(int(mission["money"])), xp=repr(float(mission["xp"])), max_open=str(int(max_open)),
                                    actor=actor)[0])

    def living_finish(self, mission_id: str, character_id: str, state: str, actor: str) -> dict:
        return json.loads(self._run("living_finish", id=mission_id, character=character_id, state=state, actor=actor)[0])

    def voice_want(self, line_id: str, provider: str, voice: str, lang: str, line: str) -> None:
        self._run("voice_want", id=line_id, provider=provider, voice=voice, lang=lang, line=line)

    def living_history(self, character_id: str, npc: str) -> list:
        rows = self._run("living_history", character=character_id, npc=npc)
        return json.loads(rows[0]) if rows else []

    def voice_get(self, line_id: str) -> dict | None:
        rows = self._run("voice_get", id=line_id)
        return json.loads(rows[0]) if rows else None

    def voice_put(self, line_id: str, audio: bytes) -> None:
        # A recording runs to hundreds of KB as hex, past what one command-line argument may hold
        # (128 KB on Linux): it goes in the script as a psql \set instead. Hex digits only, so
        # nothing in it can be read as anything but the value.
        text = audio.hex()
        args = [self.psql, self.url, "-X", "-q", "-At", "-v", "ON_ERROR_STOP=1", "-v", f"id={line_id}"]
        script = "\\set audio " + text + "\n" + _SQL["voice_put"]
        out = subprocess.run(args, input=script, capture_output=True, text=True, check=False)
        if out.returncode != 0:
            raise RuntimeError(out.stderr.strip())


class PsycopgDatabase:
    """The production adapter: psycopg 3 with a connection pool and parameterized queries."""

    def __init__(self, url: str) -> None:
        import psycopg_pool  # noqa: PLC0415 (only where installed)

        self.pool = psycopg_pool.ConnectionPool(url, min_size=1, max_size=10, open=True)

    def close(self) -> None:
        self.pool.close()

    def _one(self, sql: str, params: dict) -> Any:
        import re

        # The same statements: psql's :'name' becomes psycopg's %(name)s.
        query = re.sub(r":'([a-z_]+)'", r"%(\1)s", sql)
        with self.pool.connection() as conn, conn.cursor() as cur:
            cur.execute(query, params)
            row = cur.fetchone() if cur.description else None
            return row[0] if row else None

    @staticmethod
    def _p(**values: Any) -> dict:
        return {k: v if isinstance(v, str) else json.dumps(v) for k, v in values.items()}

    def ping(self) -> bool:
        return self._one(_SQL["ping"], {}) == 1

    def ask(self, statement: str, **values: Any) -> Any:
        """One of the statements that answer with one JSON value (None: no row, or null)."""
        return self._one(_SQL[statement], self._p(**values))

    def create_player(self, external_id: str) -> str:
        return str(self._one(_SQL["create_player"], self._p(external_id=external_id)))

    def set_banned(self, player_id: str, banned: bool, actor: str, reason: str = "") -> bool:
        done = self._one(_SQL["set_banned"], self._p(player_id=player_id, banned="true" if banned else "false")) is not None
        self.audit(actor, "admin:ban" if banned else "admin:unban", "done" if done else "not_found", {"player": player_id, "reason": reason})
        return done

    def create_character(self, player_id: str, name: str, attributes: dict, skills: dict) -> str | None:
        row = self._one(_SQL["create_character"], self._p(player_id=player_id, name=name, attributes=attributes, skills=skills))
        return str(row) if row else None

    def get_character(self, character_id: str) -> dict | None:
        row = self._one(_SQL["get_character"], self._p(id=character_id))
        return row if isinstance(row, dict) or row is None else json.loads(row)

    def save_character(self, character_id: str, version: int, fields: dict) -> int:
        row = self._one(_SQL["save_character"], self._p(id=character_id, version=str(version), attributes=fields["attributes"],
                                                        free_points=str(fields["free_points"])))
        if row is None:
            raise Conflict(character_id)
        return int(row)

    def add_xp(self, event_id: str, character_id: str, amount: float, reason: str, actor: str) -> dict:
        row = self._one(_SQL["add_xp"], self._p(id=event_id, character=character_id, amount=repr(float(amount)), reason=reason, actor=actor))
        return row if isinstance(row, dict) else json.loads(row)

    def spend_point(self, event_id: str, character_id: str, attribute: str, actor: str) -> dict:
        row = self._one(_SQL["spend_point"], self._p(id=event_id, character=character_id, attribute=attribute, actor=actor))
        return row if isinstance(row, dict) else json.loads(row)

    def add_skill(self, event_id: str, character_id: str, activity: str, intensity: float, day: int, gains: dict, actor: str) -> dict:
        row = self._one(_SQL["add_skill"], self._p(id=event_id, character=character_id, activity=activity, intensity=repr(float(intensity)),
                                                   day=str(int(day)), gains=gains, actor=actor))
        return row if isinstance(row, dict) else json.loads(row)

    def apply_transaction(self, payload: dict, actor: str) -> dict:
        row = self._one(_SQL["apply_transaction"], self._p(payload=payload, actor=actor))
        return row if isinstance(row, dict) else json.loads(row)

    def get_account(self, account_id: str) -> dict | None:
        row = self._one(_SQL["get_account"], self._p(id=account_id))
        return row if isinstance(row, dict) or row is None else json.loads(row)

    def claim_session(self, character_id: str, server: str, ttl: int, actor: str) -> dict:
        row = self._one(_SQL["claim_session"], self._p(character=character_id, server=server, ttl=str(int(ttl)), actor=actor))
        return row if isinstance(row, dict) else json.loads(row)

    def release_session(self, character_id: str, server: str) -> dict:
        row = self._one(_SQL["release_session"], self._p(character=character_id, server=server))
        return row if isinstance(row, dict) else json.loads(row)

    def get_life(self, character_id: str) -> dict | None:
        row = self._one(_SQL["get_life"], self._p(character=character_id))
        return row if isinstance(row, dict) or row is None else json.loads(row)

    def story_done(self, character_id: str, mission: str, actor: str) -> dict:
        row = self._one(_SQL["story_done"], self._p(character=character_id, mission=mission, actor=actor))
        return row if isinstance(row, dict) else json.loads(row)

    def get_story(self, character_id: str) -> list:
        row = self._one(_SQL["get_story"], {"character": character_id})
        return row if isinstance(row, list) else json.loads(row or "[]")

    def save_life(self, character_id: str, server: str, version: int, state: str) -> dict:
        row = self._one(_SQL["save_life"], self._p(character=character_id, server=server, version=str(int(version)), state=state))
        return row if isinstance(row, dict) else json.loads(row)

    def audit(self, actor: str, action: str, result: str, detail: dict) -> None:
        self._one(_SQL["audit"], self._p(actor=actor, action=action, result=result, detail=detail))

    def _json(self, statement: str, **values: Any) -> dict:
        row = self._one(_SQL[statement], self._p(**values))
        return row if isinstance(row, dict) else json.loads(row)

    def grant_entitlement(self, grant_id: str, player_id: str, feature: str, days: int, source: str, actor: str) -> dict:
        return self._json("grant_entitlement", id=grant_id, player=player_id, feature=feature, days=str(int(days)), source=source, actor=actor)

    def living_spend(self, character_id: str, feature: str, limit: int) -> dict:
        return self._json("living_spend", character=character_id, feature=feature, limit=str(int(limit)))

    def living_refund(self, character_id: str) -> None:
        self._one(_SQL["living_refund"], self._p(character=character_id))

    def living_memory(self, character_id: str, npc: str) -> str:
        return self._one(_SQL["living_memory"], self._p(character=character_id, npc=npc)) or ""

    def living_remember(self, character_id: str, npc: str, summary: str) -> None:
        self._one(_SQL["living_remember"], self._p(character=character_id, npc=npc, summary=summary))

    def living_offer(self, mission: dict, character_id: str, max_open: int, actor: str) -> dict:
        return self._json("living_offer", id=mission["id"], character=character_id, npc=mission["npc"], spec=mission["spec"],
                          money=str(int(mission["money"])), xp=repr(float(mission["xp"])), max_open=str(int(max_open)), actor=actor)

    def living_finish(self, mission_id: str, character_id: str, state: str, actor: str) -> dict:
        return self._json("living_finish", id=mission_id, character=character_id, state=state, actor=actor)

    def voice_want(self, line_id: str, provider: str, voice: str, lang: str, line: str) -> None:
        self._one(_SQL["voice_want"], self._p(id=line_id, provider=provider, voice=voice, lang=lang, line=line))

    def living_history(self, character_id: str, npc: str) -> list:
        row = self._one(_SQL["living_history"], self._p(character=character_id, npc=npc))
        return row if isinstance(row, list) else json.loads(row or "[]")

    def voice_get(self, line_id: str) -> dict | None:
        row = self._one(_SQL["voice_get"], self._p(id=line_id))
        return row if isinstance(row, dict) or row is None else json.loads(row)

    def voice_put(self, line_id: str, audio: bytes) -> None:
        self._one(_SQL["voice_put"], self._p(id=line_id, audio=audio.hex()))
