"""Backups: a dump of a database with players, money and history restores into an empty database
with every row back; a damaged file is caught; old dumps are pruned but never the newest."""

from __future__ import annotations

import datetime as dt
import json
import uuid

import pytest

from backend.db import migrate
from backend.ops import backup

from .conftest import sql
from .test_ledger import SEED, apply, give


@pytest.fixture()
def scratch_url(cluster):
    name = "scratch_" + uuid.uuid4().hex[:10]
    migrate.psql(cluster["url"], "-c", f"CREATE DATABASE {name}")
    yield cluster["url"].replace("/postgres?", f"/{name}?")
    migrate.psql(cluster["url"], "-c", f"DROP DATABASE {name} WITH (FORCE)")


def test_dump_and_restore(db_url, scratch_url, tmp_path):
    sql(db_url, SEED)
    give(db_url, "seed-a", "char:a", 1000)
    give(db_url, "seed-shop", "shop:souq", 500, {"item.bread": 20})
    assert apply(db_url, {"id": "buy-1", "kind": "purchase", "entries": [
        {"account": "char:a", "money": -30}, {"account": "shop:souq", "money": 30},
        {"account": "shop:souq", "item": "item.bread", "count": -2}, {"account": "char:a", "item": "item.bread", "count": 2}]})["result"] == "applied"
    path = backup.dump(db_url, tmp_path)
    assert path.exists() and path.with_name(path.name + ".sha256").exists()
    restored = backup.verify(path, scratch_url)
    # (Accounts: the seed's four and the three shops of migration 005; transactions and audit: the
    # seed's three and the shops' purses of migration 008.)
    assert restored["transactions"] == 6 and restored["accounts"] == 7 and restored["audit_log"] == 6
    # The restored copy holds the same money and stock, and its ledger still refuses a replay.
    assert sql(scratch_url, "SELECT balance FROM accounts WHERE id = 'char:a';") == ["970"]
    assert sql(scratch_url, "SELECT count FROM account_items WHERE account_id = 'char:a';") == ["2"]
    again = json.loads(sql(scratch_url, "SELECT wow_apply_transaction((:'p')::jsonb, 'test');",
                           p=json.dumps({"id": "buy-1", "kind": "purchase", "entries": []}))[0])
    assert again["result"] == "duplicate"


def test_damaged_dump_is_caught(db_url, scratch_url, tmp_path):
    sql(db_url, SEED)
    path = backup.dump(db_url, tmp_path)
    data = bytearray(path.read_bytes())
    data[len(data) // 2] ^= 0xFF
    path.write_bytes(bytes(data))
    with pytest.raises(RuntimeError, match="checksum"):
        backup.verify(path, scratch_url)


def test_prune_keeps_the_newest(tmp_path):
    now = dt.datetime(2026, 10, 30, 3, 0, tzinfo=dt.timezone.utc)
    for days in (40, 20, 15, 3, 0):
        stamp = (now - dt.timedelta(days=days)).strftime("%Y%m%d-%H%M%S")
        (tmp_path / f"wow-{stamp}.dump").write_bytes(b"x")
        (tmp_path / f"wow-{stamp}.dump.sha256").write_text("x")
    removed = backup.prune(tmp_path, keep_days=14, now=now)
    assert len(removed) == 3
    assert len(list(tmp_path.glob("wow-*.dump"))) == 2
    # Even when every dump is old, the newest stays.
    later = now + dt.timedelta(days=100)
    backup.prune(tmp_path, keep_days=14, now=later)
    assert len(list(tmp_path.glob("wow-*.dump"))) == 1
