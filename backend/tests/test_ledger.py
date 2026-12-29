"""The ledger in PostgreSQL (wow_apply_transaction): the same rules as the game server's
WowEconomy, here with real transactions, row locks, constraints and roles."""

from __future__ import annotations

import json
import random
import subprocess
from concurrent.futures import ThreadPoolExecutor

import pytest

from backend.db import migrate

from .conftest import sql

SEED = """
INSERT INTO items (id, max_stack) VALUES ('item.bread', 999), ('item.medkit', 999), ('item.vest', 999),
    ('item.canned', 999), ('item.rifle_ammo', 999) ON CONFLICT (id) DO NOTHING;
INSERT INTO accounts (id) VALUES ('char:a'), ('char:b'), ('shop:souq'), ('container:7');
"""


def apply(url: str, tx: dict, actor: str = "test") -> dict:
    return json.loads(sql(url, "SELECT wow_apply_transaction((:'p')::jsonb, :'a');", p=json.dumps(tx), a=actor)[0])


def account(url: str, aid: str) -> tuple[int, dict]:
    bal = int(sql(url, "SELECT balance FROM accounts WHERE id = :'i';", i=aid)[0])
    rows = sql(url, "SELECT item_id || '=' || count FROM account_items WHERE account_id = :'i' ORDER BY 1;", i=aid)
    return bal, dict((r.split("=")[0], int(r.split("=")[1])) for r in rows)


def give(url: str, tid: str, to: str, money: int = 0, items: dict | None = None) -> None:
    entries = ([{"account": to, "money": money}] if money else []) + [
        {"account": to, "item": k, "count": v} for k, v in (items or {}).items()]
    assert apply(url, {"id": tid, "kind": "reward", "entries": entries})["result"] == "applied"


def purchase(tid, buyer, shop, item, count, price):
    total = count * price
    return {"id": tid, "kind": "purchase", "reason": shop, "entries": [
        {"account": buyer, "money": -total}, {"account": shop, "money": total},
        {"account": shop, "item": item, "count": -count}, {"account": buyer, "item": item, "count": count}]}


@pytest.fixture()
def seeded(db_url):
    sql(db_url, SEED)
    give(db_url, "seed-a", "char:a", 1000)
    give(db_url, "seed-b", "char:b", 50, {"item.canned": 3})
    give(db_url, "seed-shop", "shop:souq", 100000, {"item.bread": 200, "item.medkit": 10})
    give(db_url, "seed-c7", "container:7", 0, {"item.rifle_ammo": 60, "item.vest": 1})
    return db_url


def test_migrations_applied_once(cluster, db_url):
    assert cluster["template_applied"] == ["001_init.sql", "002_roles.sql", "003_xp_events.sql", "004_life_items.sql", "005_life_shops.sql", "006_purchase_checks.sql", "007_sessions.sql", "008_shop_sales.sql", "009_life_state.sql", "010_story.sql", "011_skill_events.sql", "012_point_events.sql", "013_training_operation.sql", "014_nvg_item.sql", "015_living_world.sql", "016_living_voice.sql", "017_accounts.sql"]
    assert migrate.migrate(db_url) == []
    assert sql(db_url, "SELECT count(*) FROM schema_migrations;") == ["17"]


def test_reward_once(seeded):
    tx = {"id": "mission:char:a:market_run", "kind": "reward", "reason": "mission:market_run",
          "entries": [{"account": "char:a", "money": 250}, {"account": "char:a", "item": "item.bread", "count": 2}]}
    assert apply(seeded, tx)["result"] == "applied"
    assert account(seeded, "char:a") == (1250, {"item.bread": 2})
    again = apply(seeded, tx)
    assert again["result"] == "duplicate" and len(again["entries"]) == 2
    assert account(seeded, "char:a") == (1250, {"item.bread": 2})
    bad = {"id": "r-neg", "kind": "reward", "entries": [{"account": "char:b", "money": -10}]}
    assert apply(seeded, bad)["result"] == "bad_transaction"


def test_purchase_refusals_change_nothing(seeded):
    assert apply(seeded, purchase("p1", "char:a", "shop:souq", "item.bread", 4, 15))["result"] == "applied"
    assert account(seeded, "char:a") == (940, {"item.bread": 4})
    assert apply(seeded, purchase("p2", "char:b", "shop:souq", "item.medkit", 1, 80))["result"] == "insufficient_money"
    assert account(seeded, "char:b") == (50, {"item.canned": 3})
    assert account(seeded, "shop:souq")[1]["item.medkit"] == 10
    assert apply(seeded, purchase("p3", "char:a", "shop:souq", "item.medkit", 11, 1))["result"] == "insufficient_items"
    assert apply(seeded, purchase("p4", "char:a", "shop:souq", "item.gold", 1, 1))["result"] == "unknown_item"
    assert apply(seeded, purchase("p5", "char:ghost", "shop:souq", "item.bread", 1, 1))["result"] == "unknown_account"
    # A refused id is not remembered: once the money is there, the same request goes through, once.
    give(seeded, "pay-b", "char:b", 100)
    assert apply(seeded, purchase("p2", "char:b", "shop:souq", "item.medkit", 1, 80))["result"] == "applied"
    assert apply(seeded, purchase("p2", "char:b", "shop:souq", "item.medkit", 1, 80))["result"] == "duplicate"
    assert account(seeded, "char:b")[1]["item.medkit"] == 1


def test_stack_emptied_is_removed_and_pay_then_receive(seeded):
    sell_all = {"id": "s1", "kind": "sale", "entries": [
        {"account": "shop:souq", "money": -30}, {"account": "char:b", "money": 30},
        {"account": "char:b", "item": "item.canned", "count": -3}, {"account": "shop:souq", "item": "item.canned", "count": 3}]}
    assert apply(seeded, sell_all)["result"] == "applied"
    assert account(seeded, "char:b") == (80, {})
    # Pays 80 and is paid 80 in one transaction with 80 to its name: never below zero half way.
    swap = {"id": "t-swap", "kind": "trade", "entries": [
        {"account": "char:b", "money": -80}, {"account": "char:a", "money": 80},
        {"account": "char:a", "money": -80}, {"account": "char:b", "money": 80}]}
    assert apply(seeded, swap)["result"] == "applied"
    assert account(seeded, "char:b")[0] == 80


def test_death_penalty_once(seeded):
    tx = {"id": "death:char:a:841", "kind": "death_penalty", "reason": "death", "entries": [],
          "penalty_percent": 20, "penalty_account": "char:a"}
    out = apply(seeded, tx)
    assert out["result"] == "applied" and out["entries"][0]["money"] == -200
    assert account(seeded, "char:a")[0] == 800
    assert apply(seeded, tx)["result"] == "duplicate"
    assert account(seeded, "char:a")[0] == 800
    assert apply(seeded, dict(tx, id="d0", penalty_percent=0))["result"] == "bad_transaction"


def test_audit_log_has_every_attempt(seeded):
    apply(seeded, purchase("aud-1", "char:b", "shop:souq", "item.medkit", 1, 80), actor="server:eu-1")
    rows = sql(seeded, "SELECT actor || '|' || result FROM audit_log WHERE transaction_id = 'aud-1';")
    assert rows == ["server:eu-1|insufficient_money"]


def test_same_id_at_once_applies_once(seeded):
    tx = {"id": "race-1", "kind": "reward", "entries": [{"account": "char:a", "money": 100}]}
    with ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(lambda _: apply(seeded, tx)["result"], range(8)))
    assert results.count("applied") == 1 and results.count("duplicate") == 7
    assert account(seeded, "char:a")[0] == 1100


def test_last_vest_goes_to_one_player(seeded):
    def grab(who: str) -> str:
        return apply(seeded, {"id": f"loot:7:vest:{who}", "kind": "loot", "entries": [
            {"account": "container:7", "item": "item.vest", "count": -1}, {"account": who, "item": "item.vest", "count": 1}]})["result"]

    with ThreadPoolExecutor(max_workers=2) as pool:
        results = sorted(pool.map(grab, ["char:a", "char:b"]))
    assert results == ["applied", "insufficient_items"]
    total = sum(account(seeded, a)[1].get("item.vest", 0) for a in ("char:a", "char:b", "container:7"))
    assert total == 1


def test_app_role_cannot_touch_money_directly(seeded, app_url):
    for stmt in ("UPDATE accounts SET balance = 99999999 WHERE id = 'char:b';",
                 "INSERT INTO accounts (id, balance) VALUES ('char:rich', 1000000);",
                 "INSERT INTO account_items (account_id, item_id, count) VALUES ('char:b', 'item.vest', 5);",
                 "DELETE FROM audit_log;",
                 "UPDATE audit_log SET result = 'applied';",
                 "DELETE FROM transactions;",
                 "UPDATE characters SET level = 60;",
                 "UPDATE characters SET xp = 1e9;",
                 "INSERT INTO xp_events (id, character_id, amount, level_after) SELECT 'fake', id, 5, 60 FROM characters;",
                 "DELETE FROM xp_events;"):
        with pytest.raises(RuntimeError, match="permission denied"):
            sql(app_url, stmt)
    # What it may do: open an empty account, and move money through the ledger function.
    sql(app_url, "INSERT INTO accounts (id) VALUES ('char:new');")
    assert apply(app_url, {"id": "via-fn", "kind": "reward", "entries": [{"account": "char:new", "money": 5}]})["result"] == "applied"
    assert account(seeded, "char:new")[0] == 5


def test_randomized_conservation(seeded):
    who = ["char:a", "char:b", "shop:souq", "container:7"]
    for w in who:
        give(seeded, f"base-{w}", w, 500, {"item.bread": 20, "item.canned": 20})
    money_before = int(sql(seeded, "SELECT sum(balance) FROM accounts;")[0])
    items_before = sql(seeded, "SELECT item_id || '=' || sum(count) FROM account_items GROUP BY item_id ORDER BY 1;")
    rng = random.Random(7)
    sent = []
    applied = 0
    for i in range(300):
        a, b = rng.sample(who, 2)
        item = rng.choice(["item.bread", "item.canned"])
        n = rng.randint(1, 8)
        pay = rng.randint(0, 120)
        tx = {"id": f"rx{i}", "kind": "trade", "entries": [
            {"account": a, "money": -pay}, {"account": b, "money": pay},
            {"account": b, "item": item, "count": -n}, {"account": a, "item": item, "count": n}]}
        if pay == 0:
            tx["entries"] = tx["entries"][2:]
        sent.append(tx)
        applied += apply(seeded, tx)["result"] == "applied"
        if rng.random() < 0.25:
            old = rng.choice(sent)
            done = sql(seeded, "SELECT count(*) FROM transactions WHERE id = :'i';", i=old["id"]) == ["1"]
            res = apply(seeded, old)["result"]
            if done:
                assert res == "duplicate"
    assert int(sql(seeded, "SELECT sum(balance) FROM accounts;")[0]) == money_before
    assert sql(seeded, "SELECT item_id || '=' || sum(count) FROM account_items GROUP BY item_id ORDER BY 1;") == items_before
    assert sql(seeded, "SELECT count(*) FROM accounts WHERE balance < 0;") == ["0"]
    assert applied > 100


def test_death_with_nothing_to_take(seeded, app_url):
    # 4 money at 20% is 0: applied as nothing to take (not refused), once.
    sql(seeded, "INSERT INTO accounts (id) VALUES ('char:poor');")
    assert apply(seeded, {"id": "r-poor", "kind": "reward", "entries": [{"account": "char:poor", "money": 4}]})["result"] == "applied"
    tx = {"id": "death-poor", "kind": "death_penalty", "penalty_percent": 20, "penalty_account": "char:poor"}
    assert apply(app_url, tx)["result"] == "applied"
    assert account(seeded, "char:poor")[0] == 4
    assert apply(app_url, tx)["result"] == "duplicate"
    # Enough money: 20% taken as before.
    apply(seeded, {"id": "r-rich", "kind": "reward", "entries": [{"account": "char:poor", "money": 96}]})
    assert apply(app_url, {"id": "death-2", "kind": "death_penalty", "penalty_percent": 20, "penalty_account": "char:poor"})["result"] == "applied"
    assert account(seeded, "char:poor")[0] == 80


def test_life_supplies_as_items(seeded, app_url):
    # The game server's supply changes: gained and used in one transaction, never below zero.
    sql(seeded, "INSERT INTO accounts (id) VALUES ('char:life');")
    give = {"id": "sup-1", "kind": "loot", "reason": "life:supplies",
            "entries": [{"account": "char:life", "item": "item.dates", "count": 3}, {"account": "char:life", "item": "item.meat_raw", "count": 2}]}
    assert apply(app_url, give)["result"] == "applied"
    use = {"id": "sup-2", "kind": "loot", "reason": "life:supplies",
           "entries": [{"account": "char:life", "item": "item.dates", "count": -1}, {"account": "char:life", "item": "item.meat_raw", "count": -1},
                       {"account": "char:life", "item": "item.meat_cooked", "count": 1}]}
    assert apply(app_url, use)["result"] == "applied"
    assert account(seeded, "char:life")[1] == {"item.dates": 2, "item.meat_cooked": 1, "item.meat_raw": 1}
    over = {"id": "sup-3", "kind": "loot", "entries": [{"account": "char:life", "item": "item.dates", "count": -5}]}
    assert apply(app_url, over)["result"] == "insufficient_items"
    assert account(seeded, "char:life")[1]["item.dates"] == 2
