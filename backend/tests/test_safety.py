"""What somebody hostile would try on either door (the list is in backend/SECURITY.md; each line there
names its test here or in test_front.py, test_identity.py, test_match.py, test_ledger.py)."""

from __future__ import annotations

import json
import pathlib
import re
import secrets

import pytest
from starlette.requests import Request

from backend.app.db import PsqlDatabase
from backend.app.front import LIMITS
from backend.app.signing import Signer
from backend.app.web import Address, Limits, parse_object

from .conftest import sql
from .test_api import SERVICE
from .test_front import WIDE, Doors, server, want

NASTY = ["'; DROP TABLE players; --", "' OR '1'='1", ":'hash'", "\\set x 1", "$(id)", "`id`", "%s%s%n", "\\'; SELECT 1; --", "a\nb", "\x1b[2J", "١٢٣",
         "\ud800", "x" * 5000, "../../etc/passwd", "{\"a\":1}", "-1", "NaN"]


@pytest.fixture()
def doors(app_url):
    return Doors(PsqlDatabase, app_url)


def say(client, path: str, body: object, headers: dict | None = None):
    # (json.dumps lets a lone surrogate through as \ud800, as a hostile client would.)
    return client.post(path, content=json.dumps(body).encode(), headers={**(headers or {}), "content-type": "application/json"})


def test_text_is_never_sql_nor_a_crash(doors, db_url):
    me, a, _ = doors.player()
    before = sql(db_url, "SELECT count(*) FROM players;")
    cid = a["characters"][0]["id"]
    for text in NASTY:
        for path, body in (("/v1/auth/device", {"secret": text, "platform": "mac"}), ("/v1/auth/device", {"secret": "a" * 43, "platform": text}),
                           ("/v1/auth/move", {"code": text, "secret": secrets.token_urlsafe(32), "platform": "mac"}),
                           ("/v1/auth/identity", {"provider": text, "token": text, "secret": secrets.token_urlsafe(32), "platform": "mac"}),
                           ("/v1/auth/identity", {"provider": "epic", "token": text, "secret": secrets.token_urlsafe(32), "platform": "mac"}),
                           ("/v1/account/age", {"band": text}), (f"/v1/account/characters/{cid}/name", {"name": text}),
                           ("/v1/match/search", want(city=text)), ("/v1/match/search", want(version=text)), ("/v1/match/search", want(squad=text)),
                           ("/v1/match/squads/AAAAAA/join", {"version": text, "control": text}), ("/v1/match/rooms", want(time=text))):
            r = say(doors.front, path, body, me)
            # (A few of them are fair names or versions: "-1".)
            assert 400 <= r.status_code < 500 or r.status_code in (200, 202), (path, text, r.status_code, r.text)
        for path, body in (("/v1/match/servers", {"server": text, "address": text}), ("/v1/match/tickets/redeem", {"server": text, "ticket": text}),
                           ("/v1/match/hosts", {"host": text}), ("/v1/players", {"external_id": text})):
            r = say(doors.service, path, body)
            assert 400 <= r.status_code < 500 or r.status_code == 201, (path, text, r.status_code)
    assert int(sql(db_url, "SELECT count(*) FROM players;")[0]) <= int(before[0]) + 2
    assert doors.front.get("/v1/account", headers=me).status_code == 200


def test_bodies_that_are_too_long_or_not_json(doors):
    me, _, _ = doors.player()
    for client, headers, most in ((doors.front, me, 8 * 1024), (doors.service, {}, 64 * 1024)):
        path = "/v1/match/search" if client is doors.front else "/v1/match/servers"
        assert client.post(path, content=b"x" * (most + 1), headers=headers).status_code == 413

        def pieces():
            for _ in range(1000):
                yield b"x" * 1024
        assert client.post(path, content=pieces(), headers=headers).status_code == 413, "no length said: stopped on the way"
        for junk in (b"", b"[]", b"5", b"\xff\xfe", b"{", b'{"a":NaN}', b'{"a":' + b"[" * 3000 + b"]" * 3000 + b"}"):
            assert client.post(path, content=junk, headers=headers).status_code in (400, 422), junk[:20]
    assert parse_object(b"[" * 100_000) is None


def test_a_flood_from_one_address_is_turned_away(app_url):
    doors = Doors(PsqlDatabase, app_url, {**WIDE, "address": (1.0, 30.0)})
    codes = [doors.front.get("/v1/match/options").status_code for _ in range(60)]
    assert codes.count(200) <= 32 and codes[-1] == 429


def test_accounts_are_not_made_by_the_thousand(app_url, db_url):
    doors = Doors(PsqlDatabase, app_url, {**WIDE, "new_account": LIMITS["new_account"]})
    first, _ = doors.device()
    codes = [doors.device()[1].status_code for _ in range(60)]
    assert codes.count(201) <= 41 and codes[-1] == 429
    assert int(sql(db_url, "SELECT count(*) FROM players;")[0]) <= 42
    # Whoever has an account there already still gets in: a whole town may share one address.
    assert doors.device(first)[1].status_code == 200


def test_move_codes_are_not_guessed(app_url):
    doors = Doors(PsqlDatabase, app_url, {**WIDE, "guess": LIMITS["guess"]})
    body = {"secret": secrets.token_urlsafe(32), "platform": "mac"}
    codes = [doors.front.post("/v1/auth/move", json={**body, "code": f"AAAAA-{i:05}"}).status_code for i in range(20)]
    assert codes[:10] == [404] * 10 and set(codes[11:]) == {429}


def test_a_flood_of_searches_from_one_account(app_url):
    doors = Doors(PsqlDatabase, app_url, {**WIDE, "start": LIMITS["start"]})
    me, _, _ = doors.player()
    codes = [doors.front.post("/v1/match/search", headers=me, json=want()).status_code for _ in range(20)]
    assert codes[-1] == 429 and len(doors.m.searches) == 1, "and one search at a time, whatever is asked"


def test_the_limits_do_not_grow_without_end():
    limits = Limits({"a": (1.0, 5.0)}, clock=lambda: 0.0, most=1000)
    for i in range(50_000):
        limits.allow("a", f"10.0.{i // 256}.{i % 256}")
    assert len(limits.held) == 1000


def ask(peer: str, forwarded: str = "") -> Request:
    return Request({"type": "http", "client": (peer, 1), "headers": [(b"x-forwarded-for", forwarded.encode())] if forwarded else []})


def test_an_address_is_not_taken_from_whoever_says_it():
    open_ = Address()
    behind = Address("10.0.0.0/8, 127.0.0.1")
    assert open_.of(ask("5.5.5.5", "1.1.1.1")) == "5.5.5.5"
    assert behind.of(ask("5.5.5.5", "1.1.1.1")) == "5.5.5.5", "not our proxy"
    assert behind.of(ask("10.0.0.2", "1.1.1.1, 9.9.9.9")) == "9.9.9.9", "what our proxy saw, not what the client wrote before it"
    assert behind.of(ask("10.0.0.2", "nonsense")) == "10.0.0.2"
    assert behind.of(ask("2a00:1:2:3:aaaa::1")) == behind.of(ask("2a00:1:2:3:bbbb::9")) == "2a00:1:2:3::/64"


def test_a_ticket_cannot_be_made_or_changed(doors):
    me, a, _ = doors.player()
    server(doors)
    ticket = doors.front.post("/v1/match/search", headers=me, json=want()).json()["ticket"]
    kind, body, signature = ticket.split(".")
    redeem = lambda t: doors.service.post("/v1/match/tickets/redeem", json={"server": "s1", "ticket": t}).status_code  # noqa: E731
    other = Signer("k" * 40).make("ticket", {"p": "somebody"}, 60).split(".")
    for forged in (f"{kind}.{other[1]}.{signature}", f"{kind}.{body}.", f"{kind}.{body}.AAAA", f"pass.{body}.{signature}", f"{body}.{signature}",
                   Signer("x" * 40).make("ticket", {"p": a["id"], "c": a["characters"][0]["id"], "s": "s1"}, 60), "", ticket + "A", None, 5, ["a"]):
        assert redeem(forged) == 403, forged
    assert redeem(ticket) == 200


def test_a_ticket_used_is_used_even_after_a_restart(doors, app_url):
    me, _, _ = doors.player()
    server(doors)
    ticket = doors.front.post("/v1/match/search", headers=me, json=want()).json()["ticket"]
    assert doors.service.post("/v1/match/tickets/redeem", json={"server": "s1", "ticket": ticket}).status_code == 200
    fresh = Doors(PsqlDatabase, app_url)  # (the same key and database, nothing in memory)
    assert fresh.service.post("/v1/match/tickets/redeem", json={"server": "s1", "ticket": ticket}).status_code == 403


def test_a_result_cannot_be_forged_from_a_players_device(doors, db_url):
    """Nothing a player holds (a pass, a ticket) moves money, experience or a level."""
    me, a, _ = doors.player()
    cid = a["characters"][0]["id"]
    server(doors)
    ticket = doors.front.post("/v1/match/search", headers=me, json=want()).json()["ticket"]
    for token in (me["authorization"][7:], ticket, "", "null"):
        for client in (doors.front, doors.service):
            for path, body in ((f"/v1/characters/{cid}/xp", {"id": "cheat", "xp": 1e5}),
                               ("/v1/economy/transactions", {"id": "cheat", "kind": "reward", "entries": [{"account": f"char:{cid}", "money": 10 ** 9}]}),
                               (f"/v1/characters/{cid}", {"level": 60})):
                r = client.post(path, json=body, headers={"authorization": f"Bearer {token}"})
                assert r.status_code in (401, 404, 405)
    assert sql(db_url, f"SELECT level, xp FROM characters WHERE id = '{cid}';") == ["1|0"]
    assert sql(db_url, f"SELECT balance FROM accounts WHERE id = 'char:{cid}';") == ["0"]


def test_what_goes_wrong_inside_is_not_told(doors, monkeypatch):
    def broken(*_: object, **__: object) -> None:
        raise RuntimeError("password=hunter2 host=10.0.0.5")
    monkeypatch.setattr(PsqlDatabase, "ask", broken)
    r = doors.front.post("/v1/auth/device", json={"secret": "a" * 43, "platform": "mac"})
    assert r.status_code == 500 and r.json() == {"error": "online.err_busy"}


def test_the_keys_must_be_long():
    with pytest.raises(ValueError):
        Signer("short")
    with pytest.raises(ValueError):
        Signer("k" * 40, "short")
    assert len(SERVICE) >= 32


def test_the_example_has_every_setting_and_no_value():
    """The repository is public: the example names what is needed and never holds any of it."""
    root = pathlib.Path(__file__).resolve().parents[1]
    code = "".join(f.read_text(encoding="utf-8") for d in ("app", "ops") for f in (root / d).glob("*.py"))
    # (A stand-in for development, and what ops/local.py tells its own tools: neither is for a real server.)
    used = set(re.findall(r"WOW_[A-Z_]+[A-Z]", code)) - {"WOW_LIVING_DEV", "WOW_LOCAL_DATABASE"}
    named = dict(re.findall(r"^#?(WOW_[A-Z_]+)=(.*)$", (root / ".env.example").read_text(encoding="utf-8"), re.M))
    assert set(named) == used and not any(named.values())
