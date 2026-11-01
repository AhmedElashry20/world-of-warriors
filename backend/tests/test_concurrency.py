"""What several game servers do at once, against the real database as the application role:
purchases racing on one purse never take it below zero, two servers claiming one character get one
claim, two saves over one version get one through, and an outbox replaying its entries in any order
and any number of times leaves the same accounts as sending each once."""

from __future__ import annotations

import random
from concurrent.futures import ThreadPoolExecutor

from backend.app.db import PsqlDatabase

from .conftest import sql

GOOD = {"strength": 6, "endurance": 6, "agility": 6, "reflexes": 6, "stamina": 6, "tactical": 6}
SKILLS = {"melee": 50.0, "marksmanship": 50.0, "tactics": 50.0, "fitness": 50.0}


def character(db: PsqlDatabase, name: str) -> str:
    pid = db.create_player("eos|" + name)
    cid = db.create_character(pid, name, GOOD, SKILLS)
    assert cid
    return cid


def test_purchases_racing_on_one_purse(app_url):
    db = PsqlDatabase(app_url)
    cid = character(db, "Racer")
    acc = f"char:{cid}"
    assert db.apply_transaction({"id": "seed-racer", "kind": "reward", "entries": [{"account": acc, "money": 100}]}, "t")["result"] == "applied"

    def buy(i: int) -> str:
        return db.apply_transaction({"id": f"buy-race-{i}", "kind": "purchase", "entries": [
            {"account": acc, "money": -15}, {"account": "shop:camp", "money": 15},
            {"account": acc, "item": "item.bread", "count": 1}]}, "t")["result"]

    with ThreadPoolExecutor(max_workers=12) as pool:
        results = list(pool.map(buy, range(24)))
    applied = results.count("applied")
    assert applied == 6 and results.count("insufficient_money") == 18, results  # 100 // 15
    a = db.get_account(acc)
    assert a["balance"] == 100 - 6 * 15 and a["items"]["item.bread"] == 6  # (made through the adapter: no starter kit)


def test_two_servers_claim_at_once(app_url):
    db = PsqlDatabase(app_url)
    cid = character(db, "Twice")
    for round_ in range(5):
        servers = [f"life-{round_}-{i}" for i in range(6)]
        with ThreadPoolExecutor(max_workers=6) as pool:
            results = list(pool.map(lambda s: db.claim_session(cid, s, 60, "t")["result"], servers))
        assert results.count("claimed") == 1 and results.count("held") == 5, results
        winner = servers[results.index("claimed")]
        assert db.release_session(cid, winner)["result"] == "released"


def test_two_saves_over_one_version(app_url):
    db = PsqlDatabase(app_url)
    cid = character(db, "Saver")
    assert db.claim_session(cid, "life-a", 60, "t")["result"] == "claimed"
    with ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(lambda i: db.save_life(cid, "life-a", 0, f"v=1\nhealth={i}\n")["result"], range(8)))
    assert results.count("saved") == 1 and results.count("stale") == 7, results
    assert db.get_life(cid)["version"] == 1


def test_an_outbox_replayed_in_any_order(app_url, db_url):
    db = PsqlDatabase(app_url)
    cid = character(db, "Replay")
    acc = f"char:{cid}"
    txs = [{"id": "job:000000000000000a", "kind": "reward", "entries": [{"account": acc, "money": 120}]},
           {"id": "gather:00000000000000a1", "kind": "loot", "entries": [{"account": acc, "item": "item.dates", "count": 3}]},
           {"id": "sup:" + "1" * 32, "kind": "loot", "entries": [{"account": acc, "item": "item.dates", "count": -2}]},
           {"id": "buy:" + "2" * 32, "kind": "purchase", "entries": [{"account": acc, "money": -15}, {"account": "shop:camp", "money": 15},
                                                                    {"account": acc, "item": "item.bread", "count": 2}]},
           {"id": "sale:" + "3" * 32, "kind": "sale", "entries": [{"account": acc, "item": "item.bread", "count": -1},
                                                                  {"account": acc, "money": 8}, {"account": "shop:camp", "money": -8}]}]
    # The order a lane keeps (items among themselves, money after its pay), each sent several times
    # with the replays shuffled in afterwards: the same as sending each once.
    for tx in txs:
        assert db.apply_transaction(tx, "t")["result"] == "applied", tx["id"]
    replays = [tx for tx in txs for _ in range(3)]
    random.Random(7).shuffle(replays)
    with ThreadPoolExecutor(max_workers=6) as pool:
        results = list(pool.map(lambda tx: db.apply_transaction(tx, "t")["result"], replays))
    assert set(results) == {"duplicate"}, results
    a = db.get_account(acc)
    assert a["balance"] == 120 - 15 + 8
    assert a["items"] == {"item.dates": 3 - 2, "item.bread": 2 - 1}
    assert sql(db_url, f"SELECT count(*) FROM transactions WHERE id IN ({','.join(repr(t['id']) for t in txs)});") == ["5"]
