"""Daily backups of the game database (PROJECT_NOTES.md section 5) and their restore check.

    python backend/ops/backup.py dump    <connection string> <backup folder>  [--keep-days 14]
    python backend/ops/backup.py verify  <backup file> <scratch connection string>
    python backend/ops/backup.py restore <backup file> <connection string of a new, empty database>

`dump` writes wow-YYYYMMDD-HHMMSS.dump (pg_dump custom format, compressed) and a .sha256 beside
it, then removes dumps older than --keep-days (never the newest one). Run it once a day from the
host's scheduler (cron / a systemd timer) and copy the folder off the database host (object storage
with versioning), so one machine's loss is not the backups' loss too.

`verify` proves a backup can be brought back: it checks the checksum, restores into the scratch
database (which it empties first: never point it at the live one), and compares each table's row
count with the counts the dump recorded when it was taken. A backup nobody has restored is a hope,
not a backup; run verify on the newest dump every week.

`restore` is for the day the database is lost: into a new database with nothing in it (it refuses any
other), with every right as it was. That matters as much as the rows: without the rights the service
cannot read, and the functions that move money would be open to every role. The two roles are made if
the new server lacks them; their passwords are not in a backup, and are set from the secret manager.

Uses PostgreSQL's own client programs (pg_dump, pg_restore, psql); passwords come from the
environment (PGPASSWORD) or ~/.pgpass, never from here.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import pathlib
import subprocess
import sys

# The roles the migrations give rights to (002, 017). They belong to the server, not to a database, so
# a dump names them and does not make them.
ROLES = ("wow_app", "wow_front")


def _run(args: list[str], stdin: str | None = None) -> str:
    out = subprocess.run(args, input=stdin, capture_output=True, text=True, check=False)
    if out.returncode != 0:
        raise RuntimeError(f"{args[0]}: {out.stderr.strip()}")
    return out.stdout


def counts(url: str) -> dict[str, int]:
    """Every table there is, asked of the database itself: a table a later migration adds is counted
    without anybody remembering to write it down here."""
    ask = ["psql", url, "-X", "-q", "-At", "-F", "\t", "-v", "ON_ERROR_STOP=1", "-c"]
    tables = _run(ask + ["SELECT quote_ident(tablename) FROM pg_tables WHERE schemaname = 'public' ORDER BY 1"]).split()
    if not tables:
        return {}
    rows = _run(ask + [" UNION ALL ".join(f"SELECT '{t}', count(*) FROM {t}" for t in tables)])
    return {name: int(n) for name, n in (line.split("\t") for line in rows.splitlines() if line)}


def sha256(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def dump(url: str, folder: pathlib.Path, keep_days: int = 14, now: dt.datetime | None = None) -> pathlib.Path:
    folder.mkdir(parents=True, exist_ok=True)
    stamp = (now or dt.datetime.now(dt.timezone.utc)).strftime("%Y%m%d-%H%M%S")
    target = folder / f"wow-{stamp}.dump"
    # The counts first, then the dump in one snapshot; a row added between the two only makes the
    # restore check stricter (it compares "at least", see verify).
    before = counts(url)
    _run(["pg_dump", url, "--format=custom", "--compress=6", "--no-owner", "--file", str(target)])
    (folder / (target.name + ".sha256")).write_text(f"{sha256(target)}  {target.name}\n", encoding="utf-8")
    (folder / (target.name + ".counts.json")).write_text(json.dumps(before, indent=1, sort_keys=True), encoding="utf-8")
    prune(folder, keep_days, now)
    return target


def prune(folder: pathlib.Path, keep_days: int, now: dt.datetime | None = None) -> list[str]:
    now = now or dt.datetime.now(dt.timezone.utc)
    dumps = sorted(folder.glob("wow-*.dump"))
    removed = []
    for d in dumps[:-1]:  # never the newest
        try:
            taken = dt.datetime.strptime(d.stem[4:], "%Y%m%d-%H%M%S").replace(tzinfo=dt.timezone.utc)
        except ValueError:
            continue
        if now - taken > dt.timedelta(days=keep_days):
            for extra in (d, d.with_name(d.name + ".sha256"), d.with_name(d.name + ".counts.json")):
                extra.unlink(missing_ok=True)
            removed.append(d.name)
    return removed


def _checked(path: pathlib.Path) -> dict[str, int]:
    expected = path.with_name(path.name + ".sha256").read_text(encoding="utf-8").split()[0]
    if sha256(path) != expected:
        raise RuntimeError(f"{path.name}: checksum does not match: the file is damaged")
    return json.loads(path.with_name(path.name + ".counts.json").read_text(encoding="utf-8"))


def _all_there(path: pathlib.Path, recorded: dict[str, int], url: str) -> dict[str, int]:
    restored = counts(url)
    short = {t: (recorded[t], restored.get(t, -1)) for t in recorded if restored.get(t, -1) < recorded[t]}
    if short:
        raise RuntimeError(f"{path.name}: restored fewer rows than were there: {short}")
    return restored


def verify(path: pathlib.Path, scratch_url: str) -> dict[str, int]:
    recorded = _checked(path)
    # An empty scratch database, then the restore. (The rights are left out: the scratch server need
    # not have the roles.)
    _run(["psql", scratch_url, "-X", "-q", "-v", "ON_ERROR_STOP=1", "-c",
          "DROP SCHEMA public CASCADE; CREATE SCHEMA public;"])
    _run(["pg_restore", "--dbname", scratch_url, "--no-owner", "--no-privileges", "--exit-on-error", str(path)])
    return _all_there(path, recorded, scratch_url)


def restore(path: pathlib.Path, url: str) -> dict[str, int]:
    recorded = _checked(path)
    if counts(url):
        raise RuntimeError("that database has tables in it: a restore goes into a new, empty one")
    for role in ROLES:
        _run(["psql", url, "-X", "-q", "-v", "ON_ERROR_STOP=1", "-c",
              f"DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '{role}') "
              f"THEN CREATE ROLE {role} LOGIN; END IF; END $$;"])
    # (In one transaction: a restore that stops half-way leaves nothing behind to be mistaken for it.)
    _run(["pg_restore", "--dbname", url, "--no-owner", "--exit-on-error", "--single-transaction", str(path)])
    return _all_there(path, recorded, url)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    d = sub.add_parser("dump")
    d.add_argument("url")
    d.add_argument("folder", type=pathlib.Path)
    d.add_argument("--keep-days", type=int, default=14)
    v = sub.add_parser("verify")
    v.add_argument("file", type=pathlib.Path)
    v.add_argument("scratch_url")
    r = sub.add_parser("restore")
    r.add_argument("file", type=pathlib.Path)
    r.add_argument("url")
    a = p.parse_args()
    if a.cmd == "dump":
        print("wrote", dump(a.url, a.folder, a.keep_days))
    elif a.cmd == "restore":
        print("restored, with its rights:", restore(a.file, a.url))
    else:
        print("restored and checked:", verify(a.file, a.scratch_url))


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as e:
        sys.exit(str(e))
