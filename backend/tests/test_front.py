"""The clients' door over a real database, as its own role (wow_front): accounts without a form, tied
to a sign-in, moved, copied out and erased; and a match found, up to the server taking the ticket."""

from __future__ import annotations

import secrets
import threading
import time

import pytest
from starlette.testclient import TestClient

from backend.app.db import PsqlDatabase
from backend.app.front import LIMITS, create_front
from backend.app.main import create_app
from backend.app.match import Config, Matchmaker
from backend.app.signing import Signer
from backend.app.web import Limits

from .conftest import sql
from .test_api import ADMIN, GOOD_ATTRS, SERVICE, adapters
from .test_identity import Provider

V = "1.0.0"
WIDE = {k: (1000.0, 1000.0) for k in LIMITS}


class Doors:
    """Both doors over one database, as serve.py runs them."""

    def __init__(self, adapter, app_url: str, limits: dict | None = None) -> None:
        self.provider = Provider()
        self.signer = Signer("k" * 40)
        self.m = Matchmaker(Config.load(), self.signer, every=0.0)
        front_db = adapter(app_url.replace("wow_app@", "wow_front@"))
        self.front = TestClient(create_front(front_db, self.signer, self.m, self.provider.identities(), Limits(limits or WIDE)),
                                raise_server_exceptions=False)
        self.service = TestClient(create_app(adapter(app_url), SERVICE, ADMIN, matchmaker=self.m), raise_server_exceptions=False)
        self.service.headers["authorization"] = f"Bearer {SERVICE}"

    def device(self, secret: str | None = None, **more):
        secret = secret or secrets.token_urlsafe(32)
        r = self.front.post("/v1/auth/device", json={"secret": secret, "platform": "mac", "lang": "ar", **more})
        return secret, r

    def player(self) -> tuple[dict, dict, str]:
        """(headers with the pass, the account, the device's secret) of a new player."""
        secret, r = self.device()
        assert r.status_code == 201, r.text
        return {"authorization": f"Bearer {r.json()['token']}"}, r.json()["account"], secret

    def admin(self, path: str, body: dict):
        return self.service.post(path, json=body, headers={"authorization": f"Bearer {ADMIN}"})


@pytest.fixture(params=adapters(), ids=lambda a: a.__name__)
def doors(request, app_url):
    return Doors(request.param, app_url)


def test_an_account_without_a_form(doors):
    secret, r = doors.device()
    assert r.status_code == 201
    a = r.json()["account"]
    assert a["guest"] is True and a["links"] == [] and a["age"] is None and len(a["devices"]) == 1
    soldier = a["characters"][0]
    assert soldier["name"].startswith("جندي ") and soldier["level"] == 1 and soldier["attributes"] == GOOD_ATTRS
    # The same device again (or a reply that was lost): the same account.
    _, again = doors.device(secret)
    assert again.status_code == 200 and again.json()["account"]["id"] == a["id"]
    # The game server finds the soldier ready, with the starter kit.
    c = doors.service.get(f"/v1/characters/{soldier['id']}").json()
    assert c["name"] == soldier["name"] and c["skills"]["melee"] == 50.0
    assert doors.service.get(f"/v1/accounts/char:{soldier['id']}").json()["items"] == {"item.dates": 3, "item.bread": 1}


def test_the_secret_is_not_kept(doors, db_url):
    secret, _ = doors.device()
    kept = sql(db_url, "SELECT row_to_json(d) FROM device_keys d; SELECT row_to_json(p) FROM players p; SELECT detail FROM audit_log;")
    assert kept and not any(secret in line for line in kept)


def test_what_a_device_sends_is_checked(doors):
    for bad in ({"secret": "short"}, {"secret": "x" * 44}, {"secret": None}, {"secret": "ي" * 43}, {"platform": "toaster"}, {"platform": ["mac"]}):
        body = {"secret": secrets.token_urlsafe(32), "platform": "mac", **bad}
        assert doors.front.post("/v1/auth/device", json=body).status_code == 422, bad
    assert doors.front.post("/v1/auth/device", json={"secret": secrets.token_urlsafe(32), "platform": "mac", "lang": {"a": 1}}).status_code == 201


def test_two_first_calls_at_once_make_one_account(doors, db_url):
    secret = secrets.token_urlsafe(32)
    ids: list[str] = []
    threads = [threading.Thread(target=lambda: ids.append(doors.device(secret)[1].json()["account"]["id"])) for _ in range(6)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert len(ids) == 6 and len(set(ids)) == 1
    assert sql(db_url, "SELECT count(*) FROM players;") == ["1"]


def test_a_pass_is_needed_and_only_ours(doors):
    me, _, _ = doors.player()
    assert doors.front.get("/v1/account").status_code == 401
    assert doors.front.get("/v1/account", headers={"authorization": "Bearer " + "x" * 50}).status_code == 401
    assert doors.front.get("/v1/account", headers=me).status_code == 200
    # A ticket, a nonce, or a pass signed by someone else opens nothing.
    for token in (doors.signer.make("ticket", {"p": "x"}, 60), doors.signer.make("nonce", {}, 60), Signer("z" * 40).make("pass", {"p": "x"}, 60)):
        assert doors.front.get("/v1/account", headers={"authorization": f"Bearer {token}"}).status_code == 401
    # A pass that has run out.
    old = Signer("k" * 40, clock=lambda: time.time() - 7200).make("pass", {"p": "x"}, 3600)
    assert doors.front.get("/v1/account", headers={"authorization": f"Bearer {old}"}).status_code == 401


def test_the_signing_key_can_be_changed(doors):
    old = Signer("o" * 40).make("pass", {"p": "x"}, 60)
    assert Signer("n" * 40, "o" * 40).read("pass", old)["p"] == "x"
    assert Signer("n" * 40).read("pass", old) is None


@pytest.mark.parametrize("provider", ["epic", "apple", "google", "psn", "xbox"])
def test_tied_to_a_sign_in_and_found_again_on_a_new_device(doors, provider):
    me, a, _ = doors.player()
    r = doors.front.post("/v1/account/links", headers=me, json=doors.provider.sign_in(doors.front, provider, "someone"))
    assert r.status_code == 200, r.text
    assert r.json()["links"] == [provider] and r.json()["guest"] is False
    # Another device, the same sign-in: the same account, and the device opens it by itself from then on.
    secret = secrets.token_urlsafe(32)
    r = doors.front.post("/v1/auth/identity", json={**doors.provider.sign_in(doors.front, provider, "someone"), "secret": secret, "platform": "ps5"})
    assert r.status_code == 200 and r.json()["account"]["id"] == a["id"] and len(r.json()["account"]["devices"]) == 2
    assert doors.device(secret)[1].json()["account"]["id"] == a["id"]


def test_a_sign_in_belongs_to_one_account(doors):
    me, _, _ = doors.player()
    other, _, _ = doors.player()
    assert doors.front.post("/v1/account/links", headers=me, json=doors.provider.sign_in(doors.front, "google", "one")).status_code == 200
    r = doors.front.post("/v1/account/links", headers=other, json=doors.provider.sign_in(doors.front, "google", "one"))
    assert r.status_code == 409 and r.json()["error"] == "online.err_link_taken"
    r = doors.front.post("/v1/account/links", headers=me, json=doors.provider.sign_in(doors.front, "google", "two"))
    assert r.status_code == 409 and r.json()["error"] == "online.err_link_other"
    r = doors.front.post("/v1/auth/identity", json={**doors.provider.sign_in(doors.front, "apple", "stranger"),
                                                    "secret": secrets.token_urlsafe(32), "platform": "ios"})
    assert r.status_code == 404 and r.json()["error"] == "online.err_not_linked"


def test_a_providers_token_is_taken_once(doors):
    me, _, _ = doors.player()
    body = doors.provider.sign_in(doors.front, "apple", "someone")
    assert doors.front.post("/v1/account/links", headers=me, json=body).status_code == 200
    r = doors.front.post("/v1/auth/identity", json={**body, "secret": secrets.token_urlsafe(32), "platform": "ios"})
    assert r.status_code == 403, "a token seen on its way is of no use a second time"


def test_untied(doors):
    me, _, _ = doors.player()
    doors.front.post("/v1/account/links", headers=me, json=doors.provider.sign_in(doors.front, "epic", "e"))
    assert doors.front.post("/v1/account/links/epic/remove", headers=me, json={}).json()["links"] == []
    assert doors.front.post("/v1/account/links/nothing/remove", headers=me, json={}).status_code == 404


def test_moved_to_another_device_by_a_code_used_once(doors, db_url):
    me, a, _ = doors.player()
    r = doors.front.post("/v1/account/move-code", headers=me, json={}).json()
    assert len(r["code"]) == 11 and r["expires_in"] == 600
    assert not any(r["code"].replace("-", "") in line for line in sql(db_url, "SELECT row_to_json(m) FROM move_codes m;"))
    new = secrets.token_urlsafe(32)
    typed = r["code"].lower().replace("-", " ")
    moved = doors.front.post("/v1/auth/move", json={"code": typed, "secret": new, "platform": "android"})
    assert moved.status_code == 200 and moved.json()["account"]["id"] == a["id"]
    assert doors.device(new)[1].json()["account"]["id"] == a["id"]
    r = doors.front.post("/v1/auth/move", json={"code": typed, "secret": secrets.token_urlsafe(32), "platform": "android"})
    assert r.status_code == 404 and r.json()["error"] == "online.err_code"


def test_a_code_runs_out_and_a_new_one_ends_the_last(doors, db_url):
    me, _, _ = doors.player()
    first = doors.front.post("/v1/account/move-code", headers=me, json={}).json()["code"]
    second = doors.front.post("/v1/account/move-code", headers=me, json={}).json()["code"]
    body = {"secret": secrets.token_urlsafe(32), "platform": "mac"}
    assert doors.front.post("/v1/auth/move", json={**body, "code": first}).status_code == 404
    sql(db_url, "UPDATE move_codes SET expires_at = now() - interval '1 second';")
    assert doors.front.post("/v1/auth/move", json={**body, "code": second}).status_code == 404


def test_a_device_with_an_account_asks_before_it_is_replaced(doors, db_url):
    me, a, _ = doors.player()
    _, b, there = doors.player()
    code = doors.front.post("/v1/account/move-code", headers=me, json={}).json()["code"]
    body = {"code": code, "secret": there, "platform": "mac"}
    r = doors.front.post("/v1/auth/move", json=body)
    assert r.status_code == 409 and r.json()["error"] == "online.err_device_in_use"
    # Said yes: the code still holds, and the account nobody can open any more is erased.
    r = doors.front.post("/v1/auth/move", json={**body, "replace": True})
    assert r.status_code == 200 and r.json()["account"]["id"] == a["id"]
    assert sql(db_url, f"SELECT erased_at IS NOT NULL FROM players WHERE id = '{b['id']}';") == ["t"]


def test_the_age_is_a_band_and_only_grows_with_time(doors, db_url):
    me, a, _ = doors.player()
    age = lambda band: doors.front.post("/v1/account/age", headers=me, json={"band": band})  # noqa: E731
    assert age("teen").status_code == 200
    r = age("adult")
    assert r.status_code == 409 and r.json()["error"] == "online.err_age_locked"
    assert age("child").status_code == 200, "towards the careful side, always"
    assert age("17").status_code == 422 and age(None).status_code == 422
    sql(db_url, "UPDATE players SET age_set_at = now() - interval '400 days';")
    assert age("adult").status_code == 200
    assert doors.front.get("/v1/account", headers=me).json()["age"] == "adult"


def test_a_soldiers_name(doors, db_url):
    me, a, _ = doors.player()
    other, b, _ = doors.player()
    path = f"/v1/account/characters/{a['characters'][0]['id']}/name"
    assert doors.front.post(path, headers=me, json={"name": "صقر الشمال"}).json() == {"name": "صقر الشمال"}
    assert doors.front.post(path, headers=me, json={"name": "غيره"}).json()["error"] == "online.err_name_soon"
    assert doors.front.post(path, headers=me, json={"name": "<b>"}).json()["error"] == "create.err_name_chars"
    assert doors.front.post(path, headers=other, json={"name": "سارق"}).status_code == 404, "not one's own"
    mine = f"/v1/account/characters/{b['characters'][0]['id']}/name"
    assert doors.front.post(mine, headers=other, json={"name": "صقر الشمال"}).json()["error"] == "create.err_name_taken"


def test_a_copy_of_everything(doors):
    me, a, _ = doors.player()
    cid = a["characters"][0]["id"]
    doors.service.post(f"/v1/characters/{cid}/xp", json={"id": "xp:1", "xp": 40, "reason": "match"})
    doors.service.post("/v1/economy/transactions", json={"id": "pay:1", "kind": "reward", "entries": [{"account": f"char:{cid}", "money": 40}]})
    data = doors.front.get("/v1/account/data", headers=me).json()
    s = data["soldiers"][0]
    assert s["experience"][0]["xp"] == 40 and any(m["money"] == 40 for m in s["money"]) and data["devices"][0]["platform"] == "mac"


def test_erased_by_the_player(doors, db_url):
    me, a, secret = doors.player()
    cid = a["characters"][0]["id"]
    doors.front.post("/v1/account/links", headers=me, json=doors.provider.sign_in(doors.front, "google", "gone"))
    doors.front.post(f"/v1/account/characters/{cid}/name", headers=me, json={"name": "سالم"})
    doors.service.post(f"/v1/characters/{cid}/xp", json={"id": "xp:1", "xp": 400})
    doors.service.post("/v1/economy/transactions", json={"id": "pay:1", "kind": "reward", "entries": [{"account": f"char:{cid}", "money": 40}]})
    assert doors.front.post("/v1/account/delete", headers=me, json={"confirm": "yes"}).status_code == 422
    assert doors.front.post("/v1/account/delete", headers=me, json={"confirm": "delete"}).json() == {"deleted": True}
    # The pass still runs for its hour, and opens nothing.
    assert doors.front.get("/v1/account", headers=me).status_code == 401
    assert doors.front.get("/v1/account/data", headers=me).status_code == 401
    assert doors.front.post("/v1/match/search", headers=me, json=want()).status_code == 401
    left = "\n".join(sql(db_url, "SELECT row_to_json(p) FROM players p; SELECT row_to_json(c) FROM characters c; SELECT row_to_json(d) FROM device_keys d;"
                                 "SELECT row_to_json(l) FROM identity_links l; SELECT detail FROM audit_log;"))
    assert "سالم" not in left and "device_keys" not in left and '"level":1' in left
    # The ledger still balances: the row is there, about nobody.
    assert sql(db_url, "SELECT count(*) FROM transactions WHERE id = 'pay:1';") == ["1"]
    # The device starts afresh; the name is free.
    _, fresh = doors.device(secret)
    assert fresh.status_code == 201 and fresh.json()["account"]["id"] != a["id"]


def test_a_banned_player_does_not_come_back_clean(doors):
    me, a, secret = doors.player()
    doors.front.post("/v1/account/links", headers=me, json=doors.provider.sign_in(doors.front, "epic", "cheat"))
    assert doors.admin(f"/v1/admin/players/{a['id']}/ban", {"banned": True, "reason": "aim"}).json()["done"] is True
    assert doors.device(secret)[1].json()["error"] == "online.err_banned"
    assert doors.front.post("/v1/match/search", headers=me, json=want()).json()["error"] == "online.err_banned"
    assert doors.front.post("/v1/account/delete", headers=me, json={"confirm": "delete"}).status_code == 200, "their data is still theirs to erase"
    assert doors.device(secret)[1].json()["error"] == "online.err_banned"
    other, _, _ = doors.player()
    r = doors.front.post("/v1/account/links", headers=other, json=doors.provider.sign_in(doors.front, "epic", "cheat"))
    assert r.status_code == 403 and r.json()["error"] == "online.err_banned"


def test_erased_for_a_player_who_wrote_in(doors):
    _, a, _ = doors.player()
    assert doors.admin(f"/v1/admin/players/{a['id']}/erase", {}).json() == {"result": "erased"}
    assert doors.admin(f"/v1/admin/players/{a['id']}/erase", {}).status_code == 404


# --- A match, both doors ---

def want(**more) -> dict:
    return {"mode": "tdm", "city": "riyadh", "version": V, "control": "mouse", "pings": {"local": 5}, **more}


def server(doors, name="s1", **more):
    body = {"server": name, "address": "127.0.0.1", "port": 7777, "region": "local", "version": V, "map": "Riyadh", "mode": "tdm",
            "state": "open", "players": 0, "bots": 8, "size": 16, "match": "", "tick_ms": 3.5, **more}
    return doors.service.post("/v1/match/servers", json=body)


def test_a_match_found_and_the_ticket_taken_once(doors, db_url):
    me, a, _ = doors.player()
    assert server(doors).json() == {"ttl": 15, "drain": False}
    r = doors.front.post("/v1/match/search", headers=me, json=want())
    assert r.status_code == 202 and r.json()["state"] == "ready", r.text
    v = doors.front.get(f"/v1/match/search/{r.json()['search']}", headers=me).json()
    assert v["address"] == "127.0.0.1" and v["port"] == 7777
    redeem = lambda **m: doors.service.post("/v1/match/tickets/redeem", json={"server": "s1", "ticket": v["ticket"], **m})  # noqa: E731
    assert redeem(server="s2").status_code == 403
    ok = redeem()
    assert ok.status_code == 200, ok.text
    assert ok.json() == {"player": a["id"], "character": a["characters"][0]["id"], "name": a["characters"][0]["name"], "age": "child",
                         "squad": "", "room": "", "control": "mouse"}
    again = redeem()
    assert again.status_code == 403 and again.json()["error"] == "online.err_ticket"


def test_a_ticket_after_a_ban_is_refused(doors):
    me, a, _ = doors.player()
    server(doors)
    ticket = doors.front.post("/v1/match/search", headers=me, json=want()).json()["ticket"]
    doors.admin(f"/v1/admin/players/{a['id']}/ban", {"banned": True, "reason": "x"})
    r = doors.service.post("/v1/match/tickets/redeem", json={"server": "s1", "ticket": ticket})
    assert r.status_code == 403 and r.json()["error"] == "online.err_banned"


def test_the_game_servers_part_is_not_on_the_clients_door(doors):
    me, a, _ = doors.player()
    for path in ("/v1/match/servers", "/v1/match/hosts", "/v1/match/tickets/redeem", "/v1/players", "/v1/economy/transactions",
                 f"/v1/characters/{a['characters'][0]['id']}/xp", f"/v1/admin/players/{a['id']}/ban"):
        assert doors.front.post(path, headers=me, json={}).status_code in (404, 405), path
        assert doors.service.post(path, headers=me, json={}).status_code == 401, "a player's pass is nothing to the service"


def test_a_squad_and_a_room_over_http(doors):
    a, _, _ = doors.player()
    b, _, _ = doors.player()
    ways = {"version": V, "control": "pad", "pings": {"local": 5}}
    q = doors.front.post("/v1/match/squads", headers=a, json=ways)
    assert q.status_code == 201
    code = q.json()["code"]
    assert doors.front.get(f"/v1/match/squads/{code}", headers=b).status_code == 404, "a squad is seen from inside"
    assert len(doors.front.post(f"/v1/match/squads/{code.lower()}/join", headers=b, json=ways).json()["members"]) == 2
    server(doors)
    first = doors.front.post("/v1/match/search", headers=a, json=want(squad=code)).json()
    theirs = doors.front.get(f"/v1/match/squads/{code}", headers=b).json()["search"]
    second = doors.front.get(f"/v1/match/search/{theirs}", headers=b).json()
    assert second["server"] == first["server"] and second["ticket"] != first["ticket"]
    # A room: its own machine is asked for one, a friend comes by the code.
    host = {"host": "h1", "address": "127.0.0.1", "region": "local", "versions": [V], "slots": 2, "free": 2}
    doors.service.post("/v1/match/hosts", json=host)
    room = doors.front.post("/v1/match/rooms", headers=a, json=want(time="night", size=8)).json()
    assert room["state"] == "starting" and len(room["room"]) == 6
    order = doors.service.post("/v1/match/hosts", json=host).json()["start"][0]
    assert order["options"] == {"time": "night", "bots": True} and order["size"] == 8
    server(doors, "room1", match=order["match"], size=8)
    joined = doors.front.post(f"/v1/match/rooms/{room['room']}/join", headers=b, json=ways).json()
    assert joined["state"] == "ready" and joined["server"] == "room1"


def test_the_numbers_and_draining_are_the_admins(doors):
    server(doors, players=3)
    assert doors.service.get("/v1/admin/match").status_code == 401
    n = doors.service.get("/v1/admin/match", headers={"authorization": f"Bearer {ADMIN}"}).json()
    assert n["servers"] == 1 and n["players"] == 3 and n["bots"] == 8
    assert doors.admin("/v1/admin/match/drain", {"name": V, "on": True}).json() == {"draining": [V]}
    assert server(doors).json()["drain"] is True


def test_the_front_role_can_touch_no_table(app_url, doors):
    doors.player()
    front = app_url.replace("wow_app@", "wow_front@")
    for statement in ("SELECT * FROM players", "SELECT * FROM device_keys", "SELECT * FROM accounts", "UPDATE players SET banned = false",
                      "INSERT INTO accounts (id) VALUES ('shop:x')", "DELETE FROM audit_log", "SELECT wow_first_character(gen_random_uuid(), 'x')",
                      "SELECT wow_apply_transaction('{}', 'x')", "SELECT wow_add_xp('a', gen_random_uuid(), 5, '', '')",
                      "SELECT wow_ticket_player(gen_random_uuid(), gen_random_uuid())"):
        with pytest.raises(RuntimeError, match="permission denied"):
            sql(front, statement + ";")
    assert PsqlDatabase(front).ping()
