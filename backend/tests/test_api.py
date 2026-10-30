"""The HTTP API over a real database, as the application role (wow_app)."""

from __future__ import annotations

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
    sql(db_url, "INSERT INTO items (id) VALUES ('item.bread'), ('item.vest');"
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
    assert client.get(f"/v1/accounts/char:{cid}").json() == {"id": f"char:{cid}", "balance": 0, "items": {}}
    # The same name (any case) cannot be taken twice.
    r2 = client.post("/v1/characters", json={"player_id": pid, "name": "SAIF", "attributes": GOOD_ATTRS})
    assert r2.status_code == 409 and r2.json()["error"] == "create.err_name_taken"
    # Saves carry the version they read.
    save = {"version": 1, "level": 2, "xp": 12.5, "attributes": dict(GOOD_ATTRS, strength=7),
            "skills": {k: 51.0 for k in rules.SKILLS}}
    assert client.put(f"/v1/characters/{cid}", json=save).json() == {"version": 2}
    stale = client.put(f"/v1/characters/{cid}", json=save)
    assert stale.status_code == 409 and stale.json()["error"] == "stale_version"
    assert client.put(f"/v1/characters/{cid}", json=dict(save, version=2, level=61)).status_code == 422
    assert client.get(f"/v1/characters/{cid}").json()["level"] == 2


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
    assert client.get(f"/v1/accounts/{acc}").json() == {"id": acc, "balance": 300, "items": {}}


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
