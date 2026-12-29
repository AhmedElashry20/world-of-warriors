"""The clients' door (version 1): the only part of the backend a player's device may reach.

It does two things: it says who a player is (accounts without a form: README.md, "Accounts") and it
finds them a match (app/match.py). It changes no money, item, level or result: those come from the
game servers, by the other door. It connects to the database as wow_front, which can touch no table,
only run the functions of schema 17.

Settings, from the environment only:
    WOW_FRONT_DATABASE_URL   the database as wow_front
    WOW_SIGNING_KEY          32+ characters: signs the passes and the match tickets
    WOW_SIGNING_KEY_OLD      the one before it, for an hour after a change (optional)
    WOW_APPLE_AUD, WOW_GOOGLE_AUD, WOW_EOS_AUD   the sign-ins that are on (app/identity.py)
    WOW_TRUSTED_PROXIES      our own HTTPS proxy's addresses, whose X-Forwarded-For is believed
"""

from __future__ import annotations

import functools
import re

from starlette.applications import Starlette
from starlette.concurrency import run_in_threadpool
from starlette.requests import Request
from starlette.responses import JSONResponse
from starlette.routing import Route

from . import match, rules
from .db import Database
from .identity import PROVIDERS, Identities, Refused
from .match import Bad, Matchmaker, clean_code
from .signing import Signer, digest
from .web import Address, Limits, TooLarge, error, parse_object, read_body

MAX_BODY = 8 * 1024
PASS_SECONDS = 3600
NONCE_SECONDS = 600
CODE_SECONDS = 600
CODE_LENGTH = 10
SECRET = re.compile(r"^[A-Za-z0-9_-]{43}$")
UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
SEARCH = re.compile(r"^[0-9a-f]{32}$")
PLATFORMS = {"mac", "windows", "linux", "ios", "android", "ps5", "xbox"}
# The word before a new soldier's number, by the game's language.
WORDS = {"ar": "جندي", "en": "Soldier"}

# (tokens a second, most at once). A phone network puts thousands of players behind one address, so
# an address's share is wide and the account's is narrow; what costs us most is held tightest.
LIMITS = {
    "address": (30.0, 300.0),     # every request
    "sign_in": (5.0, 60.0),       # by address
    "new_account": (0.05, 40.0),  # by address: 40 at once, then three a minute
    "guess": (0.02, 10.0),        # by address: move codes tried: ten, then about one a minute
    "account": (4.0, 40.0),       # by account, every request
    "start": (0.2, 12.0),         # by account: searches, rooms, squads begun
    "copy": (0.002, 3.0),         # by account: the copy of everything
}


def create_front(db: Database, signer: Signer, matchmaker: Matchmaker, identities: Identities | None = None,
                 limits: Limits | None = None, address: Address | None = None) -> Starlette:
    who_signs = identities or Identities()
    limiter = limits or Limits(LIMITS)
    where = address or Address()

    def door(signed: bool = True):
        """Reads the body, holds the limits, and (signed) checks the pass; then runs the handler off the
        event loop: `handler(request, body, account)`; `account` is '' on the way in."""
        def wrap(handler):
            @functools.wraps(handler)
            async def endpoint(request: Request) -> JSONResponse:
                ip = where.of(request)
                if not limiter.allow("address", ip):
                    return error(429, "online.err_slow_down", retry=1)
                account = ""
                if signed:
                    auth = request.headers.get("authorization", "")
                    claims = signer.read("pass", auth[7:]) if auth.startswith("Bearer ") else None
                    if claims is None:
                        return error(401, "online.err_signed_out")
                    account = claims["p"]
                    if not limiter.allow("account", account):
                        return error(429, "online.err_slow_down", retry=1)
                body: dict | None = {}
                if request.method == "POST":
                    try:
                        body = parse_object(await read_body(request, MAX_BODY))
                    except TooLarge:
                        return error(413, "too_large")
                    if body is None:
                        return error(400, "bad_json")
                request.state.ip = ip
                try:
                    return await run_in_threadpool(handler, request, body, account)
                except Bad as e:
                    return error(e.status, e.code)
                except Refused as e:
                    return error(503 if e.code in ("online.err_provider_off", "online.err_provider_away") else 403, e.code)
            return endpoint
        return wrap

    # --- Who a player is ---

    def hold(name: str, who: str) -> None:
        if not limiter.allow(name, who):
            raise Bad("online.err_slow_down", 429)

    def device(body: dict) -> tuple[str, str]:
        secret, platform = body.get("secret"), body.get("platform")
        if not isinstance(secret, str) or not SECRET.match(secret) or not isinstance(platform, str) or platform not in PLATFORMS:
            raise Bad("bad_request")
        return digest("device", secret), platform

    def opened(answer: dict, status: int = 200) -> JSONResponse:
        """A pass for the account just opened."""
        account = answer["account"]
        if account["banned"]:
            raise Bad("online.err_banned", 403)
        return JSONResponse({"token": signer.make("pass", {"p": account["id"]}, PASS_SECONDS), "expires_in": PASS_SECONDS,
                             "account": account}, status_code=status, headers={"cache-control": "no-store"})

    @door(signed=False)
    def auth_device(request: Request, body: dict, _: str) -> JSONResponse:
        key, platform = device(body)
        hold("sign_in", request.state.ip)
        word = WORDS.get(body.get("lang", "ar"), WORDS["en"]) if isinstance(body.get("lang", "ar"), str) else WORDS["en"]
        found = db.ask("device_account", hash=key, platform=platform, word=word, make="false")
        if found["result"] == "found":
            return opened(found)
        if found["result"] == "barred":
            raise Bad("online.err_banned", 403)
        hold("new_account", request.state.ip)
        made = db.ask("device_account", hash=key, platform=platform, word=word, make="true")
        return opened(made, 201 if made["result"] == "created" else 200)

    @door(signed=False)
    def auth_nonce(request: Request, _: dict, __: str) -> JSONResponse:
        hold("sign_in", request.state.ip)
        return JSONResponse({"nonce": signer.make("nonce", {}, NONCE_SECONDS), "expires_in": NONCE_SECONDS})

    def signed_in(body: dict) -> tuple[str, str]:
        """(provider, the player's hash there), from a good token shown for the first time."""
        provider, token, nonce = body.get("provider"), body.get("token"), body.get("nonce", "")
        if provider not in PROVIDERS or not isinstance(nonce, str):
            raise Bad("bad_request")
        if provider in ("apple", "google") and signer.read("nonce", nonce) is None:
            raise Refused("online.err_sign_in_old")
        subject, until = who_signs.check(provider, token, nonce)
        if not db.ask("use_token", hash=digest("identity", token), expires=repr(until + 60.0)):
            raise Refused()
        return provider, subject

    @door(signed=False)
    def auth_identity(request: Request, body: dict, _: str) -> JSONResponse:
        key, platform = device(body)
        hold("sign_in", request.state.ip)
        _provider, subject = signed_in(body)
        out = db.ask("identity_account", subject=subject, hash=key, platform=platform)
        if out["result"] == "found":
            return opened(out)
        raise {"not_linked": Bad("online.err_not_linked", 404), "device_in_use": Bad("online.err_device_in_use", 409)}.get(
            out["result"], Bad("online.err_banned", 403))

    @door(signed=False)
    def auth_move(request: Request, body: dict, _: str) -> JSONResponse:
        key, platform = device(body)
        raw, replace = body.get("code"), body.get("replace", False)
        if not isinstance(raw, str) or not isinstance(replace, bool):
            raise Bad("bad_request")
        # Every try is counted, right or wrong: ten characters are not guessed at one a minute.
        hold("sign_in", request.state.ip)
        hold("guess", request.state.ip)
        code = re.sub(r"[\s-]", "", raw).upper()[:64]
        out = db.ask("move_device", code=digest("move", code), hash=key, platform=platform, replace="true" if replace else "false")
        if out["result"] in ("moved", "same"):
            return opened(out)
        raise Bad("online.err_device_in_use", 409) if out["result"] == "device_in_use" else Bad("online.err_code", 404)

    @door()
    def account(_: Request, __: dict, who: str) -> JSONResponse:
        out = db.ask("account", player=who)
        if out is None:
            raise Bad("online.err_signed_out", 401)
        return JSONResponse(out, headers={"cache-control": "no-store"})

    @door()
    def account_data(_: Request, __: dict, who: str) -> JSONResponse:
        hold("copy", who)
        out = db.ask("account_data", player=who)
        if out is None:
            raise Bad("online.err_signed_out", 401)
        return JSONResponse(out, headers={"cache-control": "no-store"})

    @door()
    def link(_: Request, body: dict, who: str) -> JSONResponse:
        hold("start", who)
        provider, subject = signed_in(body)
        out = db.ask("link_identity", player=who, provider=provider, subject=subject)
        if out["result"] == "linked":
            return JSONResponse(db.ask("account", player=who))
        raise {"taken": Bad("online.err_link_taken", 409), "provider_in_use": Bad("online.err_link_other", 409),
               "barred": Bad("online.err_banned", 403)}.get(out["result"], Bad("online.err_signed_out", 401))

    @door()
    def unlink(request: Request, _: dict, who: str) -> JSONResponse:
        provider = request.path_params["provider"]
        if provider not in PROVIDERS:
            raise Bad("bad_request", 404)
        out = db.ask("unlink_identity", player=who, provider=provider)
        if out["result"] == "last_key":
            raise Bad("online.err_last_key", 409)
        found = db.ask("account", player=who)
        if found is None:
            raise Bad("online.err_signed_out", 401)
        return JSONResponse(found)

    @door()
    def move_code(_: Request, __: dict, who: str) -> JSONResponse:
        hold("start", who)
        code = match.new_code(CODE_LENGTH)
        if db.ask("new_move_code", player=who, code=digest("move", code), ttl=str(CODE_SECONDS))["result"] != "made":
            raise Bad("online.err_signed_out", 401)
        return JSONResponse({"code": f"{code[:5]}-{code[5:]}", "expires_in": CODE_SECONDS}, headers={"cache-control": "no-store"})

    @door()
    def age(_: Request, body: dict, who: str) -> JSONResponse:
        band = body.get("band")
        if not isinstance(band, str):
            raise Bad("bad_request")
        out = db.ask("set_age", player=who, band=band[:16])["result"]
        if out == "set":
            return JSONResponse({"age": band})
        raise {"locked": Bad("online.err_age_locked", 409), "bad_band": Bad("bad_request")}.get(out, Bad("online.err_signed_out", 401))

    @door()
    def rename(request: Request, body: dict, who: str) -> JSONResponse:
        cid, name = request.path_params["cid"], body.get("name")
        if not UUID.match(cid) or not isinstance(name, str) or len(name) > 64:
            raise Bad("bad_request")
        problem = rules.validate_name(name)
        if problem:
            raise Bad(problem)
        hold("start", who)
        out = db.ask("rename_character", player=who, character=cid, name=rules.normalize_name(name))["result"]
        if out == "renamed":
            return JSONResponse({"name": rules.normalize_name(name)})
        raise {"taken": Bad("create.err_name_taken", 409), "too_soon": Bad("online.err_name_soon", 409)}.get(out, Bad("not_found", 404))

    @door()
    def delete(_: Request, body: dict, who: str) -> JSONResponse:
        if body.get("confirm") != "delete":
            raise Bad("bad_request")
        with matchmaker.lock:
            matchmaker.squad_leave(who)
            matchmaker.leave(who)
        db.ask("erase_player", player=who, actor="front:player")
        return JSONResponse({"deleted": True})

    # --- Finding a match ---

    def soldier(who: str) -> str:
        """The player's soldier (their first): what the ticket is for. A pass outlives a ban or an
        erased account by up to an hour, so this asks the database, not the pass."""
        a = db.ask("account", player=who)
        if a is None:
            raise Bad("online.err_signed_out", 401)
        if a["banned"]:
            raise Bad("online.err_banned", 403)
        if not a["characters"]:
            raise Bad("online.err_no_soldier", 409)
        return a["characters"][0]["id"]

    def answer(s: "match.Search", who: str, status: int = 200) -> JSONResponse:
        return JSONResponse(matchmaker.view(s, who), status_code=status, headers={"cache-control": "no-store"})

    @door(signed=False)
    def options(request: Request, _: dict, __: str) -> JSONResponse:
        c = matchmaker.config
        version = request.query_params.get("version", "")
        return JSONResponse({"version_ok": not c.versions or version in c.versions, "regions": match.region_list(c),
                             "modes": [{"id": k, "size": m["size"]} for k, m in c.modes.items()], "cities": sorted(c.cities)})

    @door()
    def search(_: Request, body: dict, who: str) -> JSONResponse:
        want = match.read_want(body, matchmaker.config)
        hold("start", who)
        cid = soldier(who)
        with matchmaker.lock:
            return answer(matchmaker.search(who, cid, want), who, 202)

    @door()
    def search_state(request: Request, _: dict, who: str) -> JSONResponse:
        sid = request.path_params["search"]
        if not SEARCH.match(sid):
            raise Bad("online.err_search_gone", 404)
        with matchmaker.lock:
            return answer(matchmaker.get(who, sid), who)

    @door()
    def search_cancel(request: Request, _: dict, who: str) -> JSONResponse:
        with matchmaker.lock:
            if matchmaker.of_account.get(who) == request.path_params["search"]:
                matchmaker.leave(who)
        return JSONResponse({"left": True})

    def ways(body: dict) -> dict:
        """What joining a squad or a room needs of a client: its version, its controls, its pings."""
        if body.get("control") not in match.CONTROLS or not isinstance(body.get("version"), str) or not match.VERSION.fullmatch(body["version"]):
            raise Bad("bad_request")
        return {"version": body["version"], "control": body["control"], "pings": match.read_pings(body.get("pings"), matchmaker.config)}

    @door()
    def squad_new(_: Request, body: dict, who: str) -> JSONResponse:
        w = ways(body)
        hold("start", who)
        cid = soldier(who)
        with matchmaker.lock:
            q = matchmaker.squad_new(who, cid, **w)
            return JSONResponse(matchmaker.squad_view(q.code, who), status_code=201)

    @door()
    def squad_join(request: Request, body: dict, who: str) -> JSONResponse:
        w, code = ways(body), clean_code(request.path_params["code"])
        hold("start", who)
        cid = soldier(who)
        with matchmaker.lock:
            matchmaker.squad_join(code, who, cid, **w)
            return JSONResponse(matchmaker.squad_view(code, who))

    @door()
    def squad_leave(request: Request, _: dict, who: str) -> JSONResponse:
        with matchmaker.lock:
            if matchmaker.squad_of.get(who) == clean_code(request.path_params["code"]):
                matchmaker.squad_leave(who)
        return JSONResponse({"left": True})

    @door()
    def squad_state(request: Request, _: dict, who: str) -> JSONResponse:
        with matchmaker.lock:
            return JSONResponse(matchmaker.squad_view(clean_code(request.path_params["code"]), who))

    @door()
    def room_new(_: Request, body: dict, who: str) -> JSONResponse:
        want = match.read_want(body, matchmaker.config, room=True)
        hold("start", who)
        cid = soldier(who)
        with matchmaker.lock:
            return answer(matchmaker.room_new(who, cid, want), who, 201)

    @door()
    def room_join(request: Request, body: dict, who: str) -> JSONResponse:
        w, code = ways(body), clean_code(request.path_params["code"])
        hold("start", who)
        cid = soldier(who)
        with matchmaker.lock:
            return answer(matchmaker.room_join(code, who, cid, **w), who, 202)

    async def health(_: Request) -> JSONResponse:
        return JSONResponse({"ok": True, "version": 1})

    async def fallback(_: Request, exc: Exception) -> JSONResponse:
        # Nothing of what went wrong inside is told to a client.
        return error(500, "online.err_busy")

    return Starlette(exception_handlers={Exception: fallback}, routes=[
        Route("/v1/health", health, methods=["GET"]),
        Route("/v1/auth/device", auth_device, methods=["POST"]),
        Route("/v1/auth/nonce", auth_nonce, methods=["POST"]),
        Route("/v1/auth/identity", auth_identity, methods=["POST"]),
        Route("/v1/auth/move", auth_move, methods=["POST"]),
        Route("/v1/account", account, methods=["GET"]),
        Route("/v1/account/data", account_data, methods=["GET"]),
        Route("/v1/account/links", link, methods=["POST"]),
        Route("/v1/account/links/{provider}/remove", unlink, methods=["POST"]),
        Route("/v1/account/move-code", move_code, methods=["POST"]),
        Route("/v1/account/age", age, methods=["POST"]),
        Route("/v1/account/characters/{cid}/name", rename, methods=["POST"]),
        Route("/v1/account/delete", delete, methods=["POST"]),
        Route("/v1/match/options", options, methods=["GET"]),
        Route("/v1/match/search", search, methods=["POST"]),
        Route("/v1/match/search/{search}", search_state, methods=["GET"]),
        Route("/v1/match/search/{search}/cancel", search_cancel, methods=["POST"]),
        Route("/v1/match/squads", squad_new, methods=["POST"]),
        Route("/v1/match/squads/{code}", squad_state, methods=["GET"]),
        Route("/v1/match/squads/{code}/join", squad_join, methods=["POST"]),
        Route("/v1/match/squads/{code}/leave", squad_leave, methods=["POST"]),
        Route("/v1/match/rooms", room_new, methods=["POST"]),
        Route("/v1/match/rooms/{code}/join", room_join, methods=["POST"]),
    ])
