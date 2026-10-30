"""Applies backend/db/migrations/NNN_*.sql in order, each once, each in its own transaction.

    python backend/db/migrate.py "postgresql://owner@host/wow"

Uses the psql client (libpq), so it needs no Python database driver. The connection string comes
from the argument or WOW_DATABASE_URL; passwords come from the environment (PGPASSWORD) or
~/.pgpass, never from this repository. Run it as the database owner, not as wow_app.
"""

from __future__ import annotations

import os
import pathlib
import re
import subprocess
import sys

MIGRATIONS = pathlib.Path(__file__).resolve().parent / "migrations"
NAME = re.compile(r"^(\d{3})_[a-z0-9_]+\.sql$")


def psql(url: str, *args: str, stdin: str | None = None) -> str:
    out = subprocess.run(
        ["psql", url, "-X", "-q", "-At", "-v", "ON_ERROR_STOP=1", *args],
        input=stdin, capture_output=True, text=True, check=False,
    )
    if out.returncode != 0:
        raise RuntimeError(out.stderr.strip() or f"psql exited {out.returncode}")
    return out.stdout


def pending(url: str) -> list[tuple[int, pathlib.Path]]:
    psql(url, "-c", "CREATE TABLE IF NOT EXISTS schema_migrations ("
                    "version integer PRIMARY KEY, name text NOT NULL, applied_at timestamptz NOT NULL DEFAULT now())")
    done = {int(v) for v in psql(url, "-c", "SELECT version FROM schema_migrations").split()}
    files = []
    for f in sorted(MIGRATIONS.iterdir()):
        m = NAME.match(f.name)
        if m and int(m.group(1)) not in done:
            files.append((int(m.group(1)), f))
    return files


def migrate(url: str) -> list[str]:
    applied = []
    for version, f in pending(url):
        # The file and its record in one transaction: a failed migration leaves no trace.
        script = f.read_text(encoding="utf-8") + (
            f"\nINSERT INTO schema_migrations (version, name) VALUES ({version}, '{f.name}');\n")
        psql(url, "-1", "-f", "-", stdin=script)
        applied.append(f.name)
    return applied


if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("WOW_DATABASE_URL", "")
    if not target:
        sys.exit("usage: migrate.py <connection string>  (or set WOW_DATABASE_URL)")
    for name in migrate(target):
        print("applied", name)
