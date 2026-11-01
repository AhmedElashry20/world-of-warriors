"""The HTTP API over a real database, as the application role (wow_app)."""

from __future__ import annotations

import time

import pytest
from starlette.testclient import TestClient

from backend.app import rules
from backend.app.db import PsqlDatabase
from backend.app.main import RateLimit, create_app

from .conftest import sql

SERVICE = "s" * 40
ADMIN = "a" * 40
GOOD_ATTRS = {"strength": 6, "endurance": 6, "agility": 6, "reflexes": 6, "stamina": 6, "tactical": 6}


def adapters():
    out = [PsqlDatabase]
    try:
        from backend.app.db import PsycopgDatabase
        import psycopg_pool  # noqa: F401

        out.append(PsycopgDatabase)
    except ImportError:
        pass
    return out


@pytest.fixture(params=adapters(), ids=lambda a: a.__name__)
def client(request, db_url, app_url):
    sql(db_url, "INSERT INTO items (id) VALUES ('item.bread'), ('item.vest') ON CONFLICT (id) DO NOTHING;"
                "INSERT INTO accounts (id) VALUES ('shop:souq'), ('container:1');")
    app = create_app(request.param(app_url), SERVICE, ADMIN)
    with TestClient(app) as c:
        c.headers["authorization"] = f"Bearer {SERVICE}"
        yield c


def test_rules_match_the_game():
    assert rules.validate_name("Saif") == ""
    assert rules.validate_name("سيف الدين") == ""
    assert rules.validate_name("  Omar_7  ") == ""
    assert rules.validate_name("a") == "create.err_name_short"
    assert rules.validate_name("a" * 17) == "create.err_name_long"
    assert rules.validate_name("Sa  if") == "create.err_name_chars"
    assert rules.validate_name("<script>") == "create.err_name_chars"
    assert rules.validate_name("1234") == "create.err_name_chars"
    assert rules.validate_name("سـيف") == "create.err_name_chars"
    assert rules.validate_attributes(GOOD_ATTRS) == ""
    assert rules.validate_attributes(dict(GOOD_ATTRS, tactical=5)) == "create.err_points_left"
    assert rules.validate_attributes(dict(GOOD_ATTRS, strength=10, agility=5, tactical=5)) == "create.err_attributes"
    assert rules.validate_attributes(dict(GOOD_ATTRS, strength=True)) == "create.err_attributes"
    assert rules.validate_attributes({"strength": 36}) == "create.err_attributes"


def test_health(client):
    r = client.get("/v1/health")
    assert r.status_code == 200 and r.json()["ok"] is True


def test_external_id_checked(client):
    assert client.post("/v1/players", json={"external_id": "eos|<b>"}).status_code == 422
    first = client.post("/v1/players", json={"external_id": "eos|abc"}).json()["id"]
    assert client.post("/v1/players", json={"external_id": "eos|abc"}).json()["id"] == first, "the same identity, the same player"


def test_tokens_required(client):
    assert client.post("/v1/players", json={"external_id": "x"}, headers={"authorization": ""}).status_code == 401
    assert client.post("/v1/players", json={"external_id": "x"}, headers={"authorization": "Bearer nope"}).status_code == 401
    # The admin token does not open the service routes, nor the other way round.
    assert client.post("/v1/players", json={"external_id": "x"}, headers={"authorization": f"Bearer {ADMIN}"}).status_code == 401
    assert client.post(f"/v1/admin/players/{'0' * 8}-0000-0000-0000-{'0' * 12}/ban", json={"banned": True, "reason": "x"}).status_code == 401
    with pytest.raises(ValueError):
        create_app(None, "short")


def create_character(client, name="Saif", attrs=GOOD_ATTRS):
    # (An identity-service id, not the character's name.)
    pid = client.post("/v1/players", json={"external_id": "eos|" + name.encode().hex()}).json()["id"]
    return pid, client.post("/v1/characters", json={"player_id": pid, "name": name, "attributes": attrs})


def test_character_lifecycle(client):
    pid, r = create_character(client)
    assert r.status_code == 201
    cid = r.json()["id"]
    assert r.json()["account"] == f"char:{cid}"
    c = client.get(f"/v1/characters/{cid}").json()
    assert c["name"] == "Saif" and c["level"] == 1 and c["version"] == 1
    assert c["skills"] == {k: 50.0 for k in rules.SKILLS}
    # Its starter supplies, given at creation (3 dates, a bread), once.
    assert client.get(f"/v1/accounts/char:{cid}").json() == {"id": f"char:{cid}", "balance": 0, "items": rules.STARTER_SUPPLIES}
    # The same name (any case) cannot be taken twice.
    r2 = client.post("/v1/characters", json={"player_id": pid, "name": "SAIF", "attributes": GOOD_ATTRS})
    assert r2.status_code == 409 and r2.json()["error"] == "create.err_name_taken"
    # Saves carry the version they read; they spend free points, nothing else (skills only grow by
    # training events: a save's skills are ignored).
    save = {"version": 1, "free_points": 0, "attributes": GOOD_ATTRS, "skills": {k: 51.0 for k in rules.SKILLS}}
    assert client.put(f"/v1/characters/{cid}", json=save).json() == {"version": 2}
    stale = client.put(f"/v1/characters/{cid}", json=save)
    assert stale.status_code == 409 and stale.json()["error"] == "stale_version"
    # A save cannot raise an attribute without points to spend, nor set the level.
    cheat = client.put(f"/v1/characters/{cid}", json=dict(save, version=2, attributes=dict(GOOD_ATTRS, strength=9)))
    assert cheat.status_code == 422 and cheat.json()["error"] == "bad_points"
    client.put(f"/v1/characters/{cid}", json=dict(save, version=2, level=60, xp=1e9))
    c = client.get(f"/v1/characters/{cid}").json()
    assert c["level"] == 1 and c["xp"] == 0 and c["attributes"] == GOOD_ATTRS and c["skills"]["melee"] == 50.0


def test_xp_events_once_and_level_up(client, db_url):
    _, r = create_character(client, name="Fahad")
    cid = r.json()["id"]
    # Level 1 needs 100, level 2 needs round(100 * 2^1.5) = 283: 400 xp is two levels, 17 over.
    first = client.post(f"/v1/characters/{cid}/xp", json={"id": "xp:match:a1:1:" + cid[:8], "xp": 400.0, "reason": "match"})
    assert first.status_code == 200
    body = first.json()
    assert body["result"] == "applied" and body["level"] == 3 and body["xp"] == 17 and body["free_points"] == 2
    assert body["levels_gained"] == 2 and body["version"] == 2
    # The same event again (a lost reply, a replayed match end): nothing more.
    again = client.post(f"/v1/characters/{cid}/xp", json={"id": "xp:match:a1:1:" + cid[:8], "xp": 400.0})
    assert again.status_code == 200 and again.json()["result"] == "duplicate" and again.json()["level"] == 3
    c = client.get(f"/v1/characters/{cid}").json()
    assert (c["level"], c["xp"], c["free_points"], c["version"]) == (3, 17, 2, 2)
    # The two points spent on a save: attributes up by exactly what was spent.
    spend = {"version": 2, "free_points": 0, "attributes": dict(GOOD_ATTRS, strength=7, agility=7),
             "skills": {k: 50.0 for k in rules.SKILLS}}
    assert client.put(f"/v1/characters/{cid}", json=spend).status_code == 200
    over = dict(spend, version=3, free_points=0, attributes=dict(GOOD_ATTRS, strength=8, agility=7))
    assert client.put(f"/v1/characters/{cid}", json=over).json()["error"] == "bad_points"
    lower = dict(spend, version=3, free_points=0, attributes=dict(GOOD_ATTRS, strength=8, agility=6))
    assert client.put(f"/v1/characters/{cid}", json=lower).json()["error"] == "bad_points"
    # Refusals.
    for bad in ({"id": "x1", "xp": 0}, {"id": "x2", "xp": -5}, {"id": "x3", "xp": True}, {"id": "", "xp": 5},
                {"id": "x4", "xp": 1e9}, {"xp": 5}):
        assert client.post(f"/v1/characters/{cid}/xp", json=bad).status_code == 422
    assert client.post("/v1/characters/00000000-0000-0000-0000-000000000000/xp", json={"id": "x5", "xp": 5}).status_code == 404
    assert client.post("/v1/characters/not-a-uuid/xp", json={"id": "x6", "xp": 5}).status_code == 404
    # Audited: one applied, one duplicate.
    rows = sql(db_url, "SELECT result FROM audit_log WHERE action = 'progression:xp' AND transaction_id LIKE 'xp:match:%' ORDER BY seq;")
    assert rows == ["applied", "duplicate"]


def test_skill_events_once_and_practice(client, db_url):
    _, r = create_character(client, name="Sultan")
    cid = r.json()["id"]
    fresh = client.get(f"/v1/characters/{cid}").json()
    assert fresh["practice"] == {}
    # When it was made (unix seconds): the game counts its age from that day.
    assert abs(fresh["created"] - time.time()) < 120
    ev = {"id": "train:a1", "activity": "sprint", "intensity": 1.0, "day": 300, "gains": {"fitness": 0.12}}
    first = client.post(f"/v1/characters/{cid}/skill", json=ev)
    assert first.status_code == 200 and first.json()["result"] == "applied"
    assert abs(first.json()["skills"]["fitness"] - 50.12) < 1e-9 and first.json()["version"] == 2
    # The same event again: nothing more.
    again = client.post(f"/v1/characters/{cid}/skill", json=ev)
    assert again.status_code == 200 and again.json()["result"] == "duplicate" and abs(again.json()["skills"]["fitness"] - 50.12) < 1e-9
    # The same day's practice adds up; a later day starts again; an older day's leaves it.
    client.post(f"/v1/characters/{cid}/skill", json=dict(ev, id="train:a2"))
    c = client.get(f"/v1/characters/{cid}").json()
    assert c["practice"] == {"sprint": {"day": 300, "amount": 2.0}} and c["version"] == 3
    client.post(f"/v1/characters/{cid}/skill", json=dict(ev, id="train:a3", day=301, intensity=0.5))
    client.post(f"/v1/characters/{cid}/skill", json=dict(ev, id="train:a4", day=299))
    client.post(f"/v1/characters/{cid}/skill", json={"id": "train:a5", "activity": "strike", "intensity": 1, "day": 301, "gains": {"melee": 1.2}})
    c = client.get(f"/v1/characters/{cid}").json()
    assert c["practice"] == {"sprint": {"day": 301, "amount": 0.5}, "strike": {"day": 301, "amount": 1.0}}
    assert abs(c["skills"]["fitness"] - 50.48) < 1e-9 and abs(c["skills"]["melee"] - 51.2) < 1e-9
    assert c["skills"]["marksmanship"] == 50 and c["skills"]["tactics"] == 50
    # Held to 100.
    for i in range(12):
        client.post(f"/v1/characters/{cid}/skill", json={"id": f"train:big{i}", "activity": "strike", "intensity": 10, "day": 302, "gains": {"melee": 5}})
    assert client.get(f"/v1/characters/{cid}").json()["skills"]["melee"] == 100
    # Refusals.
    for bad in (dict(ev, id="b1", gains={}), dict(ev, id="b2", gains={"luck": 1}), dict(ev, id="b3", gains={"fitness": 6}),
                dict(ev, id="b4", gains={"fitness": -1}), dict(ev, id="b5", gains={"fitness": True}), dict(ev, id="b6", intensity=0),
                dict(ev, id="b7", intensity=11), dict(ev, id="b8", day=-1), dict(ev, id="b9", activity="Sprint!"), dict(ev, id=""),
                dict(ev, id="b10", day=1.5), dict(ev, id="b11", gains=[1])):
        assert client.post(f"/v1/characters/{cid}/skill", json=bad).status_code == 422, bad
    assert client.post("/v1/characters/00000000-0000-0000-0000-000000000000/skill", json=dict(ev, id="b12")).status_code == 404
    # Only the activity's own skills; a zero gain (a skill at 100) still counts the practice.
    assert client.post(f"/v1/characters/{cid}/skill", json=dict(ev, id="b13", activity="jump", gains={"marksmanship": 1})).status_code == 422
    assert client.post(f"/v1/characters/{cid}/skill", json=dict(ev, id="b14", activity="dance", gains={"fitness": 1})).status_code == 422
    assert client.post(f"/v1/characters/{cid}/skill", json=dict(ev, id="op1", activity="operation", gains={"tactics": 1.4})).status_code == 200
    zero = client.post(f"/v1/characters/{cid}/skill", json={"id": "train:z1", "activity": "strike", "intensity": 1, "day": 302, "gains": {"melee": 0}})
    assert zero.status_code == 200 and zero.json()["result"] == "applied"
    assert client.get(f"/v1/characters/{cid}").json()["practice"]["strike"] == {"day": 302, "amount": 121.0}
    # Another character's event id: refused, and its own outbox does not take it for delivered.
    _, other = create_character(client, name="Nasser")
    oid = other.json()["id"]
    assert client.post(f"/v1/characters/{oid}/skill", json=ev).status_code == 422
    assert client.post(f"/v1/characters/{oid}/xp", json={"id": "xp:same", "xp": 5}).status_code == 200
    assert client.post(f"/v1/characters/{cid}/xp", json={"id": "xp:same", "xp": 5}).status_code == 422
    rows = sql(db_url, "SELECT result FROM audit_log WHERE action = 'progression:skill' AND transaction_id LIKE 'train:a%' ORDER BY seq;")
    assert rows == ["applied", "duplicate", "applied", "applied", "applied", "applied", "bad_event"]


def test_skill_events_refused_by_the_database(client, db_url, app_url):
    # The function's own checks, past the API (another service, a bug).
    _, r = create_character(client, name="Rashid")
    cid = r.json()["id"]
    for gains in ("'{}'", "'{\"luck\": 1}'", "'{\"melee\": 9}'", "'{\"melee\": \"1\"}'", "'[1]'", "'{\"melee\": 1e-400}'"):
        out = sql(db_url, f"SELECT wow_add_skill('db:{len(gains)}', '{cid}', 'strike', 1, 3, {gains}::jsonb, 'test');")
        assert '"bad_event"' in out[0], gains
    assert '"bad_event"' in sql(db_url, f"SELECT wow_add_skill('db:nan', '{cid}', 'strike', 'NaN', 3, '{{\"melee\": 1}}', 'test');")[0]
    # The application role cannot write skills itself (only through the events).
    with pytest.raises(RuntimeError, match="permission denied"):
        sql(app_url, f"UPDATE characters SET skills = '{{}}' WHERE id = '{cid}';")


def test_points_spent_once(client, db_url):
    _, r = create_character(client, name="Hilal")
    cid = r.json()["id"]
    one = {"id": "points:p1", "attribute": "strength"}
    assert client.post(f"/v1/characters/{cid}/points", json=one).json()["result"] == "no_points"
    client.post(f"/v1/characters/{cid}/xp", json={"id": "xp:p", "xp": 400.0})  # two levels: two points
    first = client.post(f"/v1/characters/{cid}/points", json=dict(one, id="points:p2"))
    assert first.status_code == 200 and first.json()["result"] == "applied" and first.json()["free_points"] == 1
    assert first.json()["attributes"]["strength"] == GOOD_ATTRS["strength"] + 1
    again = client.post(f"/v1/characters/{cid}/points", json=dict(one, id="points:p2"))
    assert again.status_code == 200 and again.json()["result"] == "duplicate" and again.json()["free_points"] == 1
    client.post(f"/v1/characters/{cid}/points", json={"id": "points:p3", "attribute": "agility"})
    none = client.post(f"/v1/characters/{cid}/points", json={"id": "points:p4", "attribute": "agility"})
    assert none.status_code == 409 and none.json()["result"] == "no_points"
    c = client.get(f"/v1/characters/{cid}").json()
    assert c["free_points"] == 0 and c["attributes"]["agility"] == GOOD_ATTRS["agility"] + 1
    # Never past 20.
    sql(db_url, f"UPDATE characters SET free_points = 5, attributes = jsonb_set(attributes, '{{tactical}}', '20') WHERE id = '{cid}';")
    cap = client.post(f"/v1/characters/{cid}/points", json={"id": "points:p5", "attribute": "tactical"})
    assert cap.status_code == 409 and cap.json()["result"] == "at_cap"
    for bad in ({"id": "points:b1", "attribute": "luck"}, {"id": "", "attribute": "strength"}, {"attribute": "strength"}):
        assert client.post(f"/v1/characters/{cid}/points", json=bad).status_code == 422
    _, other = create_character(client, name="Majid")
    assert client.post(f"/v1/characters/{other.json()['id']}/points", json=dict(one, id="points:p2")).status_code == 422
    rows = sql(db_url, "SELECT result FROM audit_log WHERE action = 'progression:point' ORDER BY seq;")
    assert rows == ["no_points", "applied", "duplicate", "applied", "no_points", "at_cap", "bad_event"]  # (the malformed never reach it)


def test_xp_max_level(client):
    _, r = create_character(client, name="Badr")
    cid = r.json()["id"]
    total = 0
    for i in range(80):
        out = client.post(f"/v1/characters/{cid}/xp", json={"id": f"big{i}", "xp": 100000})
        assert out.status_code == 200
        total = out.json()
        if total["level"] == 60:
            break
    assert total["level"] == 60 and total["xp"] == 0 and total["free_points"] == 59
    capped = client.post(f"/v1/characters/{cid}/xp", json={"id": "after", "xp": 500})
    assert capped.json()["level"] == 60 and capped.json()["xp"] == 0


def test_character_rules_enforced(client):
    _, r = create_character(client, name="<b>")
    assert r.status_code == 422 and r.json()["error"] == "create.err_name_chars"
    _, r = create_character(client, name="Omar", attrs=dict(GOOD_ATTRS, strength=9))
    assert r.status_code == 422 and r.json()["error"] == "create.err_points_left"
    assert client.post("/v1/characters", json={"player_id": "not-a-uuid", "name": "Ali", "attributes": GOOD_ATTRS}).status_code == 422


def test_economy_over_http(client):
    _, r = create_character(client, name="Hamad")
    acc = r.json()["account"]
    reward = {"id": "match:1:" + acc, "kind": "reward", "reason": "match:1", "entries": [{"account": acc, "money": 300}]}
    first = client.post("/v1/economy/transactions", json=reward)
    assert first.status_code == 200 and first.json()["result"] == "applied"
    again = client.post("/v1/economy/transactions", json=reward)
    assert again.status_code == 200 and again.json()["result"] == "duplicate"
    assert client.get(f"/v1/accounts/{acc}").json()["balance"] == 300
    # The shop gets stock through the ledger too.
    client.post("/v1/economy/transactions", json={"id": "stock-1", "kind": "reward", "entries": [
        {"account": "shop:souq", "item": "item.bread", "count": 50}]})
    buy = {"id": "buy-1", "kind": "purchase", "entries": [
        {"account": acc, "money": -400}, {"account": "shop:souq", "money": 400},
        {"account": "shop:souq", "item": "item.bread", "count": -1}, {"account": acc, "item": "item.bread", "count": 1}]}
    r = client.post("/v1/economy/transactions", json=buy)
    assert r.status_code == 409 and r.json()["result"] == "insufficient_money"
    bad = client.post("/v1/economy/transactions", json={"id": "x", "kind": "mint", "entries": []})
    assert bad.status_code == 422
    sneaky = client.post("/v1/economy/transactions", json={"id": "y", "kind": "reward", "entries": [
        {"account": "shop:souq'; DROP TABLE accounts; --", "money": 5}]})
    assert sneaky.status_code == 422
    # (Only its starter supplies: the refused purchase moved nothing.)
    assert client.get(f"/v1/accounts/{acc}").json() == {"id": acc, "balance": 300, "items": rules.STARTER_SUPPLIES}


def test_numbers_as_unreal_sends_them(client):
    # Unreal's JSON writer sends whole numbers as 300.0: taken as whole numbers; a real fraction is not.
    _, r = create_character(client, name="Nasser")
    acc = r.json()["account"]
    ok = client.post("/v1/economy/transactions", json={"id": "f1", "kind": "reward", "entries": [{"account": acc, "money": 300.0}]})
    assert ok.status_code == 200 and client.get(f"/v1/accounts/{acc}").json()["balance"] == 300
    half = client.post("/v1/economy/transactions", json={"id": "f2", "kind": "reward", "entries": [{"account": acc, "money": 0.5}]})
    assert half.status_code == 422
    flag = client.post("/v1/economy/transactions", json={"id": "f3", "kind": "reward", "entries": [{"account": acc, "money": True}]})
    assert flag.status_code == 422


def test_request_limits(client):
    assert client.post("/v1/players", content=b"{" + b" " * (70 * 1024) + b"}",
                       headers={"content-type": "application/json"}).status_code == 413
    assert client.post("/v1/players", content=b"not json", headers={"content-type": "application/json"}).status_code == 400
    assert client.post("/v1/players", json=[1, 2]).status_code == 400


def test_admin_ban_is_audited(client, db_url):
    pid, _ = create_character(client, name="Turki")
    r = client.post(f"/v1/admin/players/{pid}/ban", json={"banned": True, "reason": "cheating report 112"},
                    headers={"authorization": f"Bearer {ADMIN}"})
    assert r.status_code == 200 and r.json() == {"done": True}
    assert sql(db_url, "SELECT banned FROM players WHERE id = :'p';", p=pid) == ["t"]
    rows = sql(db_url, "SELECT action || '|' || result || '|' || (detail->>'reason') FROM audit_log WHERE action LIKE 'admin:%';")
    assert rows == ["admin:ban|done|cheating report 112"]
    no_reason = client.post(f"/v1/admin/players/{pid}/ban", json={"banned": False, "reason": " "},
                            headers={"authorization": f"Bearer {ADMIN}"})
    assert no_reason.status_code == 422


def test_rate_limit():
    t = [0.0]
    limit = RateLimit(rate=2.0, burst=3, clock=lambda: t[0])
    assert [limit.allow("k") for _ in range(4)] == [True, True, True, False]
    t[0] += 1.0
    assert [limit.allow("k") for _ in range(3)] == [True, True, False]
    assert limit.allow("other")


def test_starter_kit_made_good_once(client, db_url):
    _, r = create_character(client, name="Majed")
    cid = r.json()["id"]
    # As if its creation had lost the kit: taken out by hand, the transaction forgotten.
    sql(db_url, "DELETE FROM account_items WHERE account_id = :'a';", a=f"char:{cid}")
    sql(db_url, "DELETE FROM transaction_entries WHERE transaction_id = :'t';", t=f"starter:{cid}")
    sql(db_url, "DELETE FROM transactions WHERE id = :'t';", t=f"starter:{cid}")
    assert client.get(f"/v1/accounts/char:{cid}").json()["items"] == {}
    client.get(f"/v1/characters/{cid}")
    assert client.get(f"/v1/accounts/char:{cid}").json()["items"] == rules.STARTER_SUPPLIES
    client.get(f"/v1/characters/{cid}")
    assert client.get(f"/v1/accounts/char:{cid}").json()["items"] == rules.STARTER_SUPPLIES, "never twice"


def test_delivery_job_paid_once(client):
    # Life mode's delivery: the game sends the pay and the experience under the run's id
    # ("job:<16 hex>" from the character, the day and the slot; "xp:" before it), retried until the backend has them: paid once.
    _, r = create_character(client, name="Saad")
    cid, acc = r.json()["id"], r.json()["account"]
    run = "job:0123456789abcdef"
    pay = {"id": run, "kind": "reward", "reason": "life:" + run, "entries": [{"account": acc, "money": 120.0}]}
    xp = {"id": "xp:" + run, "xp": 60.0, "reason": "life:" + run}
    for _ in range(2):
        assert client.post("/v1/economy/transactions", json=pay).status_code == 200
        assert client.post(f"/v1/characters/{cid}/xp", json=xp).status_code == 200
    assert client.get(f"/v1/accounts/{acc}").json()["balance"] == 120
    assert client.get(f"/v1/characters/{cid}").json()["xp"] == 60


def test_shop_purchase_as_the_game_sends_it(client):
    # Life mode's stall: the buyer's money to the shop, the goods to the buyer, one id, retried.
    _, r = create_character(client, name="Turki")
    acc = r.json()["account"]
    assert client.post("/v1/economy/transactions", json={"id": "job:00000000000000aa", "kind": "reward",
                       "entries": [{"account": acc, "money": 120.0}]}).status_code == 200
    buy = {"id": "buy:" + "1" * 32, "kind": "purchase", "reason": "life:shop:camp:bread", "entries": [
        {"account": acc, "money": -15.0}, {"account": "shop:camp", "money": 15.0},
        {"account": acc, "item": "item.bread", "count": 2.0}]}
    purse = client.get("/v1/accounts/shop:camp").json()["balance"]
    first = client.post("/v1/economy/transactions", json=buy)
    assert first.status_code == 200 and first.json()["result"] == "applied"
    again = client.post("/v1/economy/transactions", json=buy)
    assert again.status_code == 200 and again.json()["result"] == "duplicate"
    a = client.get(f"/v1/accounts/{acc}").json()
    assert a["balance"] == 105 and a["items"]["item.bread"] == rules.STARTER_SUPPLIES["item.bread"] + 2
    assert client.get("/v1/accounts/shop:camp").json()["balance"] == purse + 15
    dear = dict(buy, id="buy:" + "2" * 32, entries=[
        {"account": acc, "money": -500.0}, {"account": "shop:camp", "money": 500.0},
        {"account": acc, "item": "item.bread", "count": 1.0}])
    no = client.post("/v1/economy/transactions", json=dear)
    assert no.status_code == 409 and no.json()["result"] == "insufficient_money"
    assert client.get(f"/v1/accounts/{acc}").json()["balance"] == 105


def test_purchase_must_be_a_purchase(client):
    # Schema 6: a purchase's money nets to nothing, one shop is paid, goods only to the payer.
    _, a = create_character(client, name="Majed")
    _, b = create_character(client, name="Nawaf")
    acc, other = a.json()["account"], b.json()["account"]
    client.post("/v1/economy/transactions", json={"id": "seed-majed", "kind": "reward", "entries": [{"account": acc, "money": 100}]})
    forged = [
        [{"account": acc, "money": -1}, {"account": "shop:camp", "money": 50}, {"account": acc, "item": "item.bread", "count": 1}],
        [{"account": acc, "money": -10}, {"account": "shop:camp", "money": 10}, {"account": other, "item": "item.bread", "count": 5}],
        [{"account": acc, "money": -10}, {"account": other, "money": 10}, {"account": acc, "item": "item.bread", "count": 1}],
        [{"account": "shop:camp", "item": "item.bread", "count": 3}],
    ]
    for i, entries in enumerate(forged):
        r = client.post("/v1/economy/transactions", json={"id": f"forged-{i}", "kind": "purchase", "entries": entries})
        assert r.status_code == 422 and r.json()["result"] == "bad_transaction", i
    assert client.get(f"/v1/accounts/{acc}").json()["balance"] == 100


def test_one_server_per_character(client, db_url):
    # Schema 7: a game server claims a character; another is refused while the claim holds; the
    # holder renews or releases it; a lapsed claim can be taken.
    _, r = create_character(client, name="Rakan")
    cid = r.json()["id"]
    url = f"/v1/characters/{cid}/session"
    first = client.post(url, json={"server": "life-a", "ttl": 60})
    assert first.status_code == 200 and first.json()["result"] == "claimed" and first.json()["previous"] is None
    assert client.post(url, json={"server": "life-a", "ttl": 60}).status_code == 200  # renewed
    other = client.post(url, json={"server": "life-b", "ttl": 60})
    assert other.status_code == 409 and other.json() == {"result": "held", "server": "life-a", "expires_at": other.json()["expires_at"]}
    assert client.post(url + "/release", json={"server": "life-b"}).json()["result"] == "not_held"
    assert client.post(url + "/release", json={"server": "life-a"}).json()["result"] == "released"
    took = client.post(url, json={"server": "life-b", "ttl": 60})
    assert took.status_code == 200 and took.json()["previous"] == "life-a"  # life-b's own copy is old
    # Lapsed (a crashed server): taken by another.
    sql(db_url, f"UPDATE character_sessions SET expires_at = now() - interval '1 second' WHERE character_id = '{cid}';")
    assert client.post(url, json={"server": "life-c", "ttl": 60}).json()["result"] == "claimed"
    for bad in ({"server": "bad server!"}, {"server": "x", "ttl": 1}, {"server": "x", "ttl": True}, {}):
        assert client.post(url, json=bad).status_code == 422
    assert client.post("/v1/characters/00000000-0000-0000-0000-000000000000/session", json={"server": "x"}).status_code == 404


def test_stall_buys_from_players(client):
    # Schema 8: the shop pays from its purse, the goods leave the world; forged sales are refused.
    _, r = create_character(client, name="Hazem")
    _, r2 = create_character(client, name="Yazeed")
    acc, other = r.json()["account"], r2.json()["account"]
    purse = client.get("/v1/accounts/shop:camp").json()["balance"]
    assert purse >= 50000
    client.post("/v1/economy/transactions", json={"id": "hunt-seed", "kind": "loot", "entries": [
        {"account": acc, "item": "item.meat_raw", "count": 3}]})
    sale = {"id": "sale:" + "3" * 32, "kind": "sale", "reason": "life:shop:camp_buys_meat", "entries": [
        {"account": acc, "item": "item.meat_raw", "count": -2.0},
        {"account": acc, "money": 12.0}, {"account": "shop:camp", "money": -12.0}]}
    assert client.post("/v1/economy/transactions", json=sale).json()["result"] == "applied"
    assert client.post("/v1/economy/transactions", json=sale).json()["result"] == "duplicate"
    a = client.get(f"/v1/accounts/{acc}").json()
    assert a["balance"] == 12 and a["items"]["item.meat_raw"] == 1
    assert client.get("/v1/accounts/shop:camp").json()["balance"] == purse - 12
    assert "item.meat_raw" not in client.get("/v1/accounts/shop:camp").json()["items"]
    short = dict(sale, id="sale:" + "4" * 32)
    assert client.post("/v1/economy/transactions", json=short).json()["result"] == "insufficient_items"
    forged = [
        [{"account": acc, "money": 50}, {"account": "shop:camp", "money": -10}],  # money from nowhere
        [{"account": acc, "money": 500}, {"account": "shop:camp", "money": -500}],  # no goods
        [{"account": acc, "money": 10}, {"account": "shop:camp", "money": -10}, {"account": acc, "item": "item.meat_raw", "count": -1},
         {"account": "shop:camp", "item": "item.meat_cooked", "count": 50}],  # goods arrive
        [{"account": acc, "money": 1}, {"account": other, "money": 9}, {"account": "shop:camp", "money": -10},
         {"account": acc, "item": "item.meat_raw", "count": -1}],  # two paid
        [{"account": acc, "money": 10}, {"account": "container:1", "money": -10}, {"account": acc, "item": "item.meat_raw", "count": -1}],
        [{"account": acc, "money": 10}, {"account": "shop:camp", "money": -10}, {"account": other, "item": "item.bread", "count": -1}],
    ]
    for i, entries in enumerate(forged):
        assert client.post("/v1/economy/transactions", json={"id": f"fsale-{i}", "kind": "sale", "entries": entries}).status_code == 422, i
    assert client.get(f"/v1/accounts/{acc}").json()["balance"] == 12


def test_shop_purses_once(db_url):
    # Migration 008 paid each shop's purse once, through the ledger.
    assert sql(db_url, "SELECT count(*) FROM transactions WHERE id LIKE 'seed:purse:%';") == ["3"]


def test_life_state_saved_by_the_holder_only(client):
    # Schema 9: the state between servers, saved only by the claim's holder, with its version.
    _, r = create_character(client, name="Sultan")
    cid = r.json()["id"]
    url = f"/v1/characters/{cid}/life"
    assert client.get(url).json() == {"state": None, "version": 0}
    save = {"server": "life-a", "version": 0, "state": "v=1\nhealth=70\n"}
    assert client.put(url, json=save).json()["result"] == "not_holder"  # no claim yet
    client.post(f"/v1/characters/{cid}/session", json={"server": "life-a", "ttl": 60})
    first = client.put(url, json=save)
    assert first.status_code == 200 and first.json() == {"result": "saved", "version": 1}
    assert client.put(url, json=save).json() == {"result": "stale", "version": 1}  # a replay of version 0
    assert client.put(url, json=dict(save, version=1, state="v=1\nhealth=60\n")).json()["version"] == 2
    assert client.get(url).json() == {"state": "v=1\nhealth=60\n", "version": 2}
    other = client.put(url, json=dict(save, server="life-b", version=2))
    assert other.status_code == 409 and other.json()["result"] == "not_holder"
    for bad in ({"server": "life-a", "version": 2, "state": "x" * 20000}, {"server": "life-a", "version": -1, "state": ""},
                {"server": "life-a", "version": True, "state": ""}, {"server": "life a", "version": 2, "state": ""},
                {"server": "life-a", "version": 2**31, "state": ""}, {"server": "life-a", "version": 2, "state": "a\x00b"}):
        assert client.put(url, json=bad).status_code == 422
    assert client.get("/v1/characters/00000000-0000-0000-0000-000000000000/life").status_code == 404


def test_story_missions_done_once(client):
    # Schema 10: a mission won is recorded once; the list comes back in the order they were done.
    _, r = create_character(client, name="Fawaz")
    cid = r.json()["id"]
    url = f"/v1/characters/{cid}/story"
    assert client.get(url).json() == {"done": []}
    assert client.post(url, json={"mission": "m1_dirah_sunset"}).json() == {"result": "done"}
    assert client.post(url, json={"mission": "m1_dirah_sunset"}).json() == {"result": "already"}
    assert client.post(url, json={"id": "story:m2_cairo_dawn:" + cid, "mission": "m2_cairo_dawn"}).json() == {"result": "done"}
    assert client.get(url).json() == {"done": ["m1_dirah_sunset", "m2_cairo_dawn"]}
    for bad in ({"mission": "../x"}, {"mission": ""}, {"mission": "M1"}, {}):
        assert client.post(url, json=bad).status_code == 422
    assert client.get("/v1/characters/00000000-0000-0000-0000-000000000000/story").status_code == 404
