"""World of Warriors backend API, version 1 (PROJECT_NOTES.md section 5).

Who calls it: the dedicated game servers (a service token), and admins (an admin token) for the
few audited admin actions. Game clients never call it: they talk to a game server, which decides
everything and records it here (what they may reach is app/front.py, on a port of its own;
app/serve.py runs the two together). Money and items only ever change through
POST /v1/economy/transactions, which applies one ledger transaction (unique id, all-or-nothing).

Built on Starlette (FastAPI, the candidate in PROJECT_NOTES.md, could not be installed in the cloud
session: no package index there; Starlette is what FastAPI runs on, so moving over later is
mechanical). Secrets come from the environment only:
    WOW_DATABASE_URL     the database (connect as wow_app, see db/migrations/002_roles.sql)
    WOW_SERVICE_TOKEN    the game servers' token (32+ characters)
    WOW_ADMIN_TOKEN      the admins' token (32+ characters; optional: no admin routes without it)
    WOW_LLM_API_KEY      the language model's key for the Living World mode (optional: without it,
                         talking answers living.npc_busy); WOW_LLM_MODEL, WOW_LLM_TIMEOUT;
                         WOW_LIVING_DEV=1 without a key: a stand-in that never calls a model
                         (for trying the mode; never in production)
    WOW_TTS_PROVIDER     the Living World's voices: "google" or "elevenlabs" (optional: without
    WOW_TTS_KEY          them the people only write); WOW_TTS_TIMEOUT
Run: uvicorn backend.app.main:app --host 0.0.0.0 --port 8080 (behind HTTPS termination).
"""

from __future__ import annotations

import hmac
import json
import math
import os
import re
import time
from collections import defaultdict
from typing import Callable

from starlette.applications import Starlette
from starlette.concurrency import run_in_threadpool
from starlette.requests import Request
from starlette.responses import JSONResponse, Response, StreamingResponse
from starlette.routing import Route

from . import living, match, rules, voice
from .db import Conflict, Database, PsqlDatabase
from .match import Bad, Matchmaker
from .signing import digest
from .web import TooLarge, parse_object, read_body

MAX_BODY = 64 * 1024
MIN_TOKEN = 32
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
ACCOUNT = re.compile(r"^(char|container|shop):[A-Za-z0-9_.-]{1,60}$")
MISSION = re.compile(r"^[a-z0-9_]{1,64}$")
SERVER = re.compile(r"^[A-Za-z0-9_.:-]{1,64}$")
EXTERNAL = re.compile(r"^[A-Za-z0-9_.:@|-]{1,128}$")
KINDS = {"reward", "purchase", "sale", "trade", "loot", "drop", "death_penalty"}
# Refusals that are the request's own fault (422) versus the state of the world (409).
MALFORMED = {"bad_transaction", "unknown_item", "unknown_account"}


def _whole(v: object) -> int | None:
    """An integer, or a float with no fraction (Unreal's JSON writer sends 300 as 300.0); else None."""
    if isinstance(v, bool):
        return None
    if isinstance(v, int):
        return v
    if isinstance(v, float) and v.is_integer() and abs(v) <= 2 ** 53:
        return int(v)
    return None


def _error(status: int, code: str) -> JSONResponse:
    return JSONResponse({"error": code}, status_code=status)


class RateLimit:
    """A token bucket per caller: `rate` requests a second, bursts up to `burst`. Only callers with a
    good token reach it (our own servers), so it stays small; the clients' door has web.Limits."""

    def __init__(self, rate: float, burst: int, clock: Callable[[], float] = time.monotonic) -> None:
        self.rate, self.burst, self.clock = rate, burst, clock
        self.buckets: dict[str, list[float]] = defaultdict(lambda: [float(burst), clock()])

    def allow(self, key: str) -> bool:
        b = self.buckets[key]
        now = self.clock()
        b[0] = min(self.burst, b[0] + (now - b[1]) * self.rate)
        b[1] = now
        if b[0] >= 1.0:
            b[0] -= 1.0
            return True
        return False


FACT_KEY = re.compile(r"^[a-z_]{1,32}$")
FEATURE = re.compile(r"^[a-z_]{1,32}$")
LIVING_STATES = {"accepted", "done", "failed"}
LIVING_MISSION = re.compile(r"^living:[0-9a-f-]{36}$")


def _facts(v: object) -> dict | None:
    """What the game server tells the people about the world now: up to 12 short scalar facts."""
    if v is None:
        return {}
    if not isinstance(v, dict) or len(v) > 12:
        return None
    out = {}
    for k, x in v.items():
        if not isinstance(k, str) or not FACT_KEY.match(k):
            return None
        if isinstance(x, str):
            out[k] = living.clean_text(x, 120)
        elif isinstance(x, bool) or (isinstance(x, (int, float)) and math.isfinite(x)):
            out[k] = x
        else:
            return None
    return out


def create_app(db: Database, service_token: str, admin_token: str = "",
               limit: RateLimit | None = None, talker: "living.Talker | None" = None,
               world: "living.World | None" = None, speaker: "voice.Speaker | None" = None,
               matchmaker: Matchmaker | None = None) -> Starlette:
    if len(service_token) < MIN_TOKEN or (admin_token and len(admin_token) < MIN_TOKEN):
        raise ValueError("tokens must be at least 32 characters")
    limiter = limit or RateLimit(rate=200.0, burst=400)
    living_world = world or living.load()

    def caller(request: Request) -> str:
        """'service', 'admin' or '' (refused), by the bearer token, compared in constant time."""
        auth = request.headers.get("authorization", "")
        token = auth[7:] if auth.startswith("Bearer ") else ""
        if token and hmac.compare_digest(token.encode(), service_token.encode()):
            return "service"
        if token and admin_token and hmac.compare_digest(token.encode(), admin_token.encode()):
            return "admin"
        return ""

    def guarded(role: str):
        def wrap(handler):
            async def endpoint(request: Request):
                who = caller(request)
                if who != role:
                    return _error(401, "unauthorized")
                if not limiter.allow(f"{who}:{request.client.host if request.client else '?'}"):
                    return _error(429, "rate_limited")
                body = None
                if request.method in ("POST", "PUT"):
                    try:
                        body = parse_object(await read_body(request, MAX_BODY))
                    except TooLarge:
                        return _error(413, "too_large")
                    if body is None:
                        return _error(400, "bad_json")
                # The database calls block: off the event loop.
                return await run_in_threadpool(handler, request, body)
            return endpoint
        return wrap

    async def health(_: Request) -> JSONResponse:
        try:
            ok = await run_in_threadpool(db.ping)
        except Exception:  # noqa: BLE001 (the database being down is the answer here)
            ok = False
        return JSONResponse({"ok": ok, "version": 1}, status_code=200 if ok else 503)

    @guarded("service")
    def create_player(_: Request, body: dict) -> JSONResponse:
        external = body.get("external_id")
        if not isinstance(external, str) or not EXTERNAL.match(external):
            return _error(422, "bad_external_id")
        return JSONResponse({"id": db.create_player(external)}, status_code=201)

    @guarded("service")
    def create_character(_: Request, body: dict) -> JSONResponse:
        player = body.get("player_id")
        name = body.get("name")
        attrs = body.get("attributes")
        if not isinstance(player, str) or not UUID.match(player):
            return _error(422, "bad_player_id")
        if not isinstance(name, str):
            return _error(422, "create.err_name_chars")
        problem = rules.validate_name(name) or rules.validate_attributes(attrs)
        if problem:
            return _error(422, problem)
        attributes = {k: int(attrs[k]) for k in rules.ATTRIBUTES}
        skills = {k: rules.SKILL_START for k in rules.SKILLS}
        cid = db.create_character(player, rules.normalize_name(name), attributes, skills)
        if cid is None:
            return _error(409, "create.err_name_taken")
        # Its starter supplies, once (the id is the character's: never given twice).
        _give_starter(cid)
        return JSONResponse({"id": cid, "account": f"char:{cid}"}, status_code=201)

    def _give_starter(cid: str) -> None:
        # Applied, or a duplicate (given before): either way the character has had it. Anything else
        # (the database briefly away) is tried again at the character's next read.
        try:
            db.apply_transaction({"id": f"starter:{cid}", "kind": "reward", "reason": "starter", "entries": [
                {"account": f"char:{cid}", "money": 0, "item": item, "count": n} for item, n in rules.STARTER_SUPPLIES.items()]},
                actor="service:starter")
        except Exception:  # noqa: BLE001 (made good at the next read)
            pass

    @guarded("service")
    def get_character(request: Request, _: None) -> JSONResponse:
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        c = db.get_character(cid)
        if not c:
            return _error(404, "not_found")
        # A character whose creation lost its starter kit gets it now (a duplicate otherwise).
        _give_starter(cid)
        return JSONResponse(c)

    @guarded("service")
    def save_character(request: Request, body: dict) -> JSONResponse:
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        # Level and xp are not saved here: they only change through experience events (add_xp); nor
        # skills, which only grow by training events (add_skill). A `skills` field is ignored.
        version, free_points = _whole(body.get("version")), _whole(body.get("free_points"))
        attrs = body.get("attributes")
        if (version is None or free_points is None or not 0 <= free_points <= 60
                or not isinstance(attrs, dict) or set(attrs) != set(rules.ATTRIBUTES)
                or not all(isinstance(v, (int, float)) and not isinstance(v, bool) and 1 <= v <= 20 for v in attrs.values())):
            return _error(422, "bad_character")
        try:
            new = db.save_character(cid, version, {"attributes": attrs, "free_points": free_points})
        except Conflict:
            # Someone saved first, or the attributes do not add up to the points spent.
            now = db.get_character(cid)
            if now is None:
                return _error(404, "not_found")
            return _error(409, "stale_version") if now["version"] != version else _error(422, "bad_points")
        return JSONResponse({"version": new})

    @guarded("service")
    def claim_session(request: Request, body: dict) -> JSONResponse:
        # One game server at a time per character (schema 7): claimed / renewed, or held elsewhere.
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        server, ttl = body.get("server"), body.get("ttl", 60)
        if not isinstance(server, str) or not SERVER.match(server) or isinstance(ttl, bool) or not isinstance(ttl, int) or not 5 <= ttl <= 600:
            return _error(422, "bad_claim")
        out = db.claim_session(cid, server, ttl, actor=f"service:{request.client.host if request.client else '?'}")
        result = out["result"]
        status = {"claimed": 200, "held": 409, "unknown_character": 404}.get(result, 422)
        return JSONResponse({k: (str(v) if k == "expires_at" else v) for k, v in out.items()}, status_code=status)

    @guarded("service")
    def release_session(request: Request, body: dict) -> JSONResponse:
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        server = body.get("server")
        if not isinstance(server, str) or not SERVER.match(server):
            return _error(422, "bad_claim")
        return JSONResponse(db.release_session(cid, server))

    @guarded("service")
    def get_story(request: Request, _: None) -> JSONResponse:
        # The story missions a character has done (schema 10).
        cid = request.path_params["cid"]
        if not UUID.match(cid) or db.get_character(cid) is None:
            return _error(404, "not_found")
        return JSONResponse({"done": db.get_story(cid)})

    @guarded("service")
    def story_done(request: Request, body: dict) -> JSONResponse:
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        mission = body.get("mission")
        if not isinstance(mission, str) or not MISSION.match(mission):
            return _error(422, "bad_mission")
        out = db.story_done(cid, mission, actor=f"service:{request.client.host if request.client else '?'}")
        status = {"done": 200, "already": 200, "unknown_character": 404}.get(out["result"], 422)
        return JSONResponse(out, status_code=status)

    @guarded("service")
    def get_life(request: Request, _: None) -> JSONResponse:
        # A Life character's state between servers (schema 9); none yet: version 0, no state.
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        if db.get_character(cid) is None:
            return _error(404, "not_found")
        return JSONResponse(db.get_life(cid) or {"state": None, "version": 0})

    @guarded("service")
    def save_life(request: Request, body: dict) -> JSONResponse:
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        server, version, state = body.get("server"), body.get("version"), body.get("state")
        if (not isinstance(server, str) or not SERVER.match(server) or isinstance(version, bool) or not isinstance(version, int)
                or not 0 <= version < 2**31 - 1 or not isinstance(state, str) or "\x00" in state):
            return _error(422, "bad_state")
        try:
            if len(state.encode("utf-8")) > 16384:
                return _error(422, "bad_state")
        except UnicodeEncodeError:  # (a lone surrogate)
            return _error(422, "bad_state")
        out = db.save_life(cid, server, version, state)
        result = out["result"]
        status = {"saved": 200, "stale": 409, "not_holder": 409, "unknown_character": 404}.get(result, 422)
        return JSONResponse(out, status_code=status)

    @guarded("service")
    def add_xp(request: Request, body: dict) -> JSONResponse:
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        eid, amount = body.get("id"), body.get("xp")
        if (not isinstance(eid, str) or not 1 <= len(eid) <= 64 or isinstance(amount, bool) or not isinstance(amount, (int, float))
                or not math.isfinite(amount) or not 0 < amount <= 100000):
            return _error(422, "bad_event")
        out = db.add_xp(eid, cid, float(amount), str(body.get("reason", ""))[:200],
                        actor=f"service:{request.client.host if request.client else '?'}")
        result = out["result"]
        status = 200 if result in ("applied", "duplicate") else (404 if result == "unknown_character" else 422)
        return JSONResponse(out, status_code=status)

    @guarded("service")
    def add_skill(request: Request, body: dict) -> JSONResponse:
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        eid, activity, intensity, day, gains = body.get("id"), body.get("activity"), body.get("intensity"), _whole(body.get("day")), body.get("gains")
        if (not isinstance(eid, str) or not 1 <= len(eid) <= 64
                or not isinstance(activity, str) or not re.fullmatch(r"[a-z_]{1,32}", activity)
                or isinstance(intensity, bool) or not isinstance(intensity, (int, float)) or not math.isfinite(intensity) or not 0 < intensity <= 10
                or day is None or not 0 <= day <= 10_000_000
                or not isinstance(gains, dict) or not gains or not set(gains) <= set(rules.SKILLS)
                or not all(isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) and 0 <= v <= 5 for v in gains.values())):
            return _error(422, "bad_event")
        out = db.add_skill(eid, cid, activity, float(intensity), day, {k: float(v) for k, v in gains.items()},
                           actor=f"service:{request.client.host if request.client else '?'}")
        result = out["result"]
        status = 200 if result in ("applied", "duplicate") else (404 if result == "unknown_character" else 422)
        return JSONResponse(out, status_code=status)

    @guarded("service")
    def spend_point(request: Request, body: dict) -> JSONResponse:
        cid = request.path_params["cid"]
        if not UUID.match(cid):
            return _error(404, "not_found")
        eid, attribute = body.get("id"), body.get("attribute")
        if not isinstance(eid, str) or not 1 <= len(eid) <= 64 or attribute not in rules.ATTRIBUTES:
            return _error(422, "bad_event")
        out = db.spend_point(eid, cid, attribute, actor=f"service:{request.client.host if request.client else '?'}")
        result = out["result"]
        status = {"applied": 200, "duplicate": 200, "no_points": 409, "at_cap": 409, "unknown_character": 404}.get(result, 422)
        return JSONResponse(out, status_code=status)

    @guarded("service")
    def apply_transaction(request: Request, body: dict) -> JSONResponse:
        tid, kind = body.get("id"), body.get("kind")
        if not isinstance(tid, str) or not 1 <= len(tid) <= 64 or kind not in KINDS:
            return _error(422, "bad_transaction")
        entries = body.get("entries", [])
        if not isinstance(entries, list) or len(entries) > 64:
            return _error(422, "bad_transaction")
        clean = []
        for e in entries:
            if not isinstance(e, dict) or not isinstance(e.get("account"), str) or not ACCOUNT.match(e["account"]):
                return _error(422, "bad_transaction")
            money, count, item = _whole(e.get("money", 0)), _whole(e.get("count", 0)), e.get("item")
            if money is None or count is None or (item is not None and not isinstance(item, str)):
                return _error(422, "bad_transaction")
            clean.append({"account": e["account"], "money": money, "item": item, "count": count})
        payload = {"id": tid, "kind": kind, "reason": str(body.get("reason", ""))[:200], "entries": clean}
        if kind == "death_penalty":
            pct, acc = _whole(body.get("penalty_percent")), body.get("penalty_account")
            if pct is None or not isinstance(acc, str) or not ACCOUNT.match(acc):
                return _error(422, "bad_transaction")
            payload.update(penalty_percent=pct, penalty_account=acc)
        out = db.apply_transaction(payload, actor=f"service:{request.client.host if request.client else '?'}")
        result = out["result"]
        status = 200 if result in ("applied", "duplicate") else (422 if result in MALFORMED else 409)
        return JSONResponse(out, status_code=status)

    @guarded("service")
    def get_account(request: Request, _: None) -> JSONResponse:
        aid = request.path_params["aid"]
        if not ACCOUNT.match(aid):
            return _error(404, "not_found")
        a = db.get_account(aid)
        return JSONResponse(a) if a else _error(404, "not_found")

    @guarded("admin")
    def ban(request: Request, body: dict) -> JSONResponse:
        pid = request.path_params["pid"]
        banned = body.get("banned")
        reason = body.get("reason")
        if not UUID.match(pid) or not isinstance(banned, bool) or not isinstance(reason, str) or not reason.strip():
            return _error(422, "bad_request")
        done = db.set_banned(pid, banned, actor=f"admin:{request.client.host if request.client else '?'}", reason=reason.strip()[:200])
        return JSONResponse({"done": done}, status_code=200 if done else 404)

    @guarded("service")
    def living_talk(request: Request, body: dict) -> JSONResponse:
        # One line said to a person (docs/LIVING_WORLD.md). Paid: counted against the day's limit
        # before the model is called, given back if the call fails.
        cid, npc_id, text, lang = body.get("character_id"), body.get("npc"), body.get("text"), body.get("lang", "en")
        facts = _facts(body.get("facts"))
        can = body.get("can")  # the step kinds this game server can run (none given: all)
        if can is not None and (not isinstance(can, list) or not can or not all(k in living.STEPS for k in can)):
            return _error(422, "bad_talk")
        t = living_world.tuning
        if (not isinstance(cid, str) or not UUID.match(cid) or not isinstance(npc_id, str) or npc_id not in living_world.npcs
                or not isinstance(text, str) or lang not in living.LANGS or facts is None):
            return _error(422, "bad_talk")
        text = living.clean_text(text, int(t["max_input_chars"]))
        if not text:
            return _error(422, "bad_talk")
        character = db.get_character(cid)
        if character is None:
            return _error(404, "not_found")
        if talker is None:
            return _error(503, "living.npc_busy")
        spent = db.living_spend(cid, t["feature"], int(t["daily_messages"]))
        if spent["result"] != "ok":
            return _error({"locked": 403, "limit": 429}.get(spent["result"], 404),
                          {"locked": "living.err_locked", "limit": "living.err_limit"}.get(spent["result"], "not_found"))
        actor = f"service:{request.client.host if request.client else '?'}"
        npc = living_world.npcs[npc_id]
        args = (living_world, talker, npc, character, text, facts, db.living_memory(cid, npc_id), lang,
                db.living_history(cid, npc_id), can)

        def settle(turn: living.Turn) -> dict:
            # The checked answer: the offer kept, the memory, the line to be spoken, the audit.
            mission = None
            if turn.mission is not None:
                off = db.living_offer(turn.mission, cid, int(t["max_open_offers"]), actor)
                if off["result"] == "offered":
                    mission = turn.mission
            if turn.memory:
                db.living_remember(cid, npc_id, turn.memory)
            # The person's words, to be spoken (the recording is made when the game server asks for it).
            line = None
            voice_name = voice.voice_for(npc, speaker.name, lang) if speaker and not turn.canned else ""
            if voice_name:
                line = voice.line_id(speaker.name, voice_name, lang, turn.say)
                db.voice_want(line, speaker.name, voice_name, lang, turn.say)
            # (The player's own words are not kept: only the person's short memory.)
            db.audit(actor, "living:talk", turn.note or "ok", {"character": cid, "npc": npc_id, "mission": mission["id"] if mission else None})
            return {"say": turn.say, "canned": turn.canned, "mission": mission, "used": spent["used"], "limit": spent["limit"],
                    "voice": line}

        def failed(e: living.TalkerError) -> None:
            db.living_refund(cid)
            db.audit(actor, "living:talk", "model_failed", {"character": cid, "npc": npc_id, "error": str(e)[:80]})

        if body.get("stream") is True:
            # The person's words as the model writes them, one JSON object a line (NDJSON):
            # {"say": words so far} ..., then {"done": the same answer as without streaming}, or
            # {"error": "living.npc_busy"} (the count given back). Only "done" counts.
            def lines():
                try:
                    for kind, value in living.talk_stream(*args):
                        if kind == "say":
                            yield json.dumps({"say": value}, ensure_ascii=False).encode() + b"\n"
                        else:
                            yield json.dumps({"done": settle(value)}, ensure_ascii=False).encode() + b"\n"
                except living.TalkerError as e:
                    failed(e)
                    yield json.dumps({"error": "living.npc_busy"}).encode() + b"\n"
            return StreamingResponse(lines(), media_type="application/x-ndjson", headers={"cache-control": "no-store"})
        try:
            turn = living.talk(*args)
        except living.TalkerError as e:
            failed(e)
            return _error(503, "living.npc_busy")
        return JSONResponse(settle(turn))

    @guarded("service")
    def living_voice(request: Request, _: None) -> Response:
        # A line's recording (IMA ADPCM, "WVA1"): made by the text-to-speech service the first time,
        # then kept. Only lines the backend itself noted when they were said can be asked for.
        lid = request.path_params["vid"]
        if not re.fullmatch(r"[0-9a-f]{40}", lid):
            return _error(404, "not_found")
        row = db.voice_get(lid)
        if row is None:
            return _error(404, "not_found")
        if row.get("audio"):
            data = bytes.fromhex(row["audio"])
        else:
            if speaker is None or speaker.name != row["provider"]:
                return _error(503, "living.voice_off")
            try:
                data = voice.pack(speaker.speak(row["line"], row["voice"], row["lang"]))
            except voice.VoiceError as e:
                db.audit("service", "living:voice", "failed", {"id": lid, "error": str(e)[:80]})
                return _error(503, "living.voice_off")
            if len(data) > 2_000_000:
                return _error(503, "living.voice_off")
            db.voice_put(lid, data)
        return Response(data, media_type="application/octet-stream", headers={"x-wow-codec": "ima-adpcm-wva1"})

    @guarded("service")
    def living_mission(request: Request, body: dict) -> JSONResponse:
        mid, cid, state = request.path_params["mid"], body.get("character_id"), body.get("state")
        if not LIVING_MISSION.match(mid) or not isinstance(cid, str) or not UUID.match(cid) or state not in LIVING_STATES:
            return _error(422, "bad_state")
        out = db.living_finish(mid, cid, state, actor=f"service:{request.client.host if request.client else '?'}")
        status = {"accepted": 200, "done": 200, "failed": 200, "already": 200, "unknown_mission": 404}.get(out["result"], 409)
        return JSONResponse(out, status_code=status)

    # --- The game servers' and machines' side of finding a match (app/match.py) ---

    def matched(do):
        """`do` under the matchmaker's lock; what it refuses becomes the answer."""
        def endpoint(request: Request, body: dict | None) -> JSONResponse:
            try:
                return JSONResponse(do(request, body))
            except Bad as e:
                return _error(e.status, e.code)
        return endpoint

    @guarded("service")
    @matched
    def match_server(_: Request, body: dict) -> dict:
        said = match.read_server(body, matchmaker.config)
        with matchmaker.lock:
            return matchmaker.server_says(said)

    @guarded("service")
    @matched
    def match_server_gone(request: Request, _: dict) -> dict:
        with matchmaker.lock:
            matchmaker.server_gone(request.path_params["server"])
        return {"gone": True}

    @guarded("service")
    @matched
    def match_host(_: Request, body: dict) -> dict:
        said = match.read_host(body, matchmaker.config)
        with matchmaker.lock:
            return matchmaker.host_says(said)

    @guarded("service")
    @matched
    def match_redeem(_: Request, body: dict) -> dict:
        server = body.get("server")
        if not isinstance(server, str):
            raise Bad("bad_request")
        with matchmaker.lock:
            claims = matchmaker.redeem(server, body.get("ticket"))
        # Once, whatever restarts in between: the database remembers, not this process.
        if not db.ask("use_token", hash=digest("ticket", claims["jti"]), expires=repr(float(claims["exp"]))):
            raise Bad("online.err_ticket", 403)
        player = db.ask("ticket_player", player=claims["p"], character=claims["c"])
        if player["result"] != "ok":
            raise Bad("online.err_banned" if player["result"] == "banned" else "online.err_ticket", 403)
        with matchmaker.lock:
            matchmaker.redeemed(server, claims["jti"])
        return {"player": claims["p"], "character": claims["c"], "name": player["name"], "age": player["age"], "squad": claims["q"],
                "room": claims["r"], "control": claims["k"]}

    @guarded("admin")
    @matched
    def match_numbers(_: Request, __: None) -> dict:
        with matchmaker.lock:
            return matchmaker.numbers()

    @guarded("admin")
    @matched
    def match_drain(request: Request, body: dict) -> dict:
        # A version, a machine, a server or a region told to finish what it plays and take nobody new.
        name, on = body.get("name"), body.get("on")
        if not isinstance(name, str) or not match.NAME.fullmatch(name) or not isinstance(on, bool):
            raise Bad("bad_request")
        with matchmaker.lock:
            (matchmaker.draining.add if on else matchmaker.draining.discard)(name)
            names = sorted(matchmaker.draining)
        db.audit(f"admin:{request.client.host if request.client else '?'}", "match:drain", "on" if on else "off", {"name": name})
        return {"draining": names}

    @guarded("admin")
    def erase_player(request: Request, _: dict) -> JSONResponse:
        # A player who wrote to ask for it (one who can no longer open the account).
        pid = request.path_params["pid"]
        if not UUID.match(pid):
            return _error(404, "not_found")
        out = db.ask("erase_player", player=pid, actor=f"admin:{request.client.host if request.client else '?'}")
        return JSONResponse(out, status_code=200 if out["result"] == "erased" else 404)

    @guarded("admin")
    def grant_entitlement(request: Request, body: dict) -> JSONResponse:
        pid = request.path_params["pid"]
        gid, feature, days, reason = body.get("id"), body.get("feature"), _whole(body.get("days")), body.get("reason")
        if (not UUID.match(pid) or not isinstance(gid, str) or not EXTERNAL.match(gid) or not isinstance(feature, str)
                or not FEATURE.match(feature) or days is None or not 1 <= days <= 3660
                or not isinstance(reason, str) or not reason.strip()):
            return _error(422, "bad_request")
        out = db.grant_entitlement(gid, pid, feature, days, reason.strip()[:200],
                                   actor=f"admin:{request.client.host if request.client else '?'}")
        status = {"granted": 200, "duplicate": 200, "unknown_player": 404}.get(out["result"], 422)
        return JSONResponse({k: (str(v) if k == "expires_at" and v is not None else v) for k, v in out.items()}, status_code=status)

    routes = [
        Route("/v1/health", health, methods=["GET"]),
        Route("/v1/players", create_player, methods=["POST"]),
        Route("/v1/characters", create_character, methods=["POST"]),
        Route("/v1/characters/{cid}", get_character, methods=["GET"]),
        Route("/v1/characters/{cid}", save_character, methods=["PUT"]),
        Route("/v1/characters/{cid}/xp", add_xp, methods=["POST"]),
        Route("/v1/characters/{cid}/skill", add_skill, methods=["POST"]),
        Route("/v1/characters/{cid}/points", spend_point, methods=["POST"]),
        Route("/v1/characters/{cid}/session", claim_session, methods=["POST"]),
        Route("/v1/characters/{cid}/session/release", release_session, methods=["POST"]),
        Route("/v1/characters/{cid}/story", get_story, methods=["GET"]),
        Route("/v1/characters/{cid}/story", story_done, methods=["POST"]),
        Route("/v1/characters/{cid}/life", get_life, methods=["GET"]),
        Route("/v1/characters/{cid}/life", save_life, methods=["PUT"]),
        Route("/v1/economy/transactions", apply_transaction, methods=["POST"]),
        Route("/v1/accounts/{aid}", get_account, methods=["GET"]),
        Route("/v1/living/talk", living_talk, methods=["POST"]),
        Route("/v1/living/missions/{mid}", living_mission, methods=["POST"]),
        Route("/v1/living/voice/{vid}", living_voice, methods=["GET"]),
    ]
    if matchmaker is not None:
        routes += [
            Route("/v1/match/servers", match_server, methods=["POST"]),
            Route("/v1/match/servers/{server}/gone", match_server_gone, methods=["POST"]),
            Route("/v1/match/hosts", match_host, methods=["POST"]),
            Route("/v1/match/tickets/redeem", match_redeem, methods=["POST"]),
        ]
        if admin_token:
            routes += [Route("/v1/admin/match", match_numbers, methods=["GET"]), Route("/v1/admin/match/drain", match_drain, methods=["POST"])]
    if admin_token:
        routes.append(Route("/v1/admin/players/{pid}/erase", erase_player, methods=["POST"]))
        routes.append(Route("/v1/admin/players/{pid}/ban", ban, methods=["POST"]))
        routes.append(Route("/v1/admin/players/{pid}/entitlements", grant_entitlement, methods=["POST"]))
    return Starlette(routes=routes)


def database(url: str) -> Database:
    try:
        from .db import PsycopgDatabase

        return PsycopgDatabase(url)
    except ImportError:
        return PsqlDatabase(url)


def from_environment(matchmaker: Matchmaker | None = None) -> Starlette:
    url = os.environ.get("WOW_DATABASE_URL", "")
    if not url:
        raise RuntimeError("WOW_DATABASE_URL is not set")
    return from_database(database(url), matchmaker)


def from_database(db: Database, matchmaker: Matchmaker | None = None) -> Starlette:
    talker: living.Talker | None = living.AnthropicTalker.from_environment()
    world = living.load()
    if talker is None and os.environ.get("WOW_LIVING_DEV") == "1":
        # Trying the Living World without a model (never in production: see living.DevTalker).
        talker = living.DevTalker(world)
    return create_app(db, os.environ.get("WOW_SERVICE_TOKEN", ""), os.environ.get("WOW_ADMIN_TOKEN", ""),
                      talker=talker, world=world, speaker=voice.from_environment(), matchmaker=matchmaker)


def __getattr__(name: str):
    # `uvicorn backend.app.main:app` builds the app from the environment on first use (importing
    # this module for tests needs no environment).
    if name == "app":
        return from_environment()
    raise AttributeError(name)
