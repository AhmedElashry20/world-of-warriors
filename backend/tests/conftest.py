"""A throwaway PostgreSQL for the tests: a fresh cluster in a temporary folder, the migrations
applied once to a template database, and a new database copied from it for every test.

Needs the PostgreSQL server programs (initdb, pg_ctl) and psql; the tests are skipped without them.
Run as root (the cloud session), the cluster runs as the `postgres` user.
"""

from __future__ import annotations

import glob
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import uuid

import pytest

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from backend.db import migrate  # noqa: E402

PORT = "55433"
OWNER = "wowowner"


def _bindir() -> str | None:
    for candidate in [os.environ.get("PG_BINDIR", "")] + sorted(glob.glob("/usr/lib/postgresql/*/bin"), reverse=True) \
            + ["/opt/homebrew/bin", "/usr/local/bin"]:
        if candidate and os.path.exists(os.path.join(candidate, "initdb")):
            return candidate
    found = shutil.which("initdb")
    return os.path.dirname(found) if found else None


def _as_owner(args: list[str]) -> list[str]:
    # PostgreSQL refuses to run as root.
    if os.geteuid() == 0:
        return ["runuser", "-u", "postgres", "--", *args]
    return args


@pytest.fixture(scope="session")
def cluster():
    bindir = _bindir()
    if not bindir or not shutil.which("psql"):
        pytest.skip("PostgreSQL server programs not found")
    base = tempfile.mkdtemp(prefix="wow_pg_")
    data = os.path.join(base, "data")
    if os.geteuid() == 0:
        shutil.chown(base, "postgres")
    subprocess.run(_as_owner([f"{bindir}/initdb", "-D", data, "-A", "trust", "-U", OWNER, "-E", "UTF8", "--no-locale"]),
                   check=True, capture_output=True)
    subprocess.run(_as_owner([f"{bindir}/pg_ctl", "-D", data, "-w", "-l", os.path.join(base, "log"), "-o",
                              f"-k {base} -p {PORT} -c listen_addresses=''", "start"]), check=True, capture_output=True)
    url = f"postgresql://{OWNER}@/postgres?host={base}&port={PORT}"
    template = url.replace("/postgres?", "/wow_template?")
    try:
        migrate.psql(url, "-c", "CREATE DATABASE wow_template")
        applied = migrate.migrate(template)
        yield {"url": url, "base": base, "template_applied": applied}
    finally:
        subprocess.run(_as_owner([f"{bindir}/pg_ctl", "-D", data, "-m", "immediate", "stop"]), capture_output=True)
        shutil.rmtree(base, ignore_errors=True)


@pytest.fixture()
def db_url(cluster):
    """A fresh database (from the migrated template) for one test, as the owner."""
    name = "t_" + uuid.uuid4().hex[:12]
    migrate.psql(cluster["url"], "-c", f"CREATE DATABASE {name} TEMPLATE wow_template")
    yield cluster["url"].replace("/postgres?", f"/{name}?")
    migrate.psql(cluster["url"], "-c", f"DROP DATABASE {name} WITH (FORCE)")


@pytest.fixture()
def app_url(db_url):
    """The same database as the application's own role (wow_app)."""
    return db_url.replace(f"{OWNER}@", "wow_app@")


def sql(url: str, script: str, **values) -> list[str]:
    """Runs `script` with psql variables (`:'name'`), returning the output lines."""
    args = ["psql", url, "-X", "-q", "-At", "-v", "ON_ERROR_STOP=1"]
    for k, v in values.items():
        args += ["-v", f"{k}={v}"]
    out = subprocess.run(args, input=script, capture_output=True, text=True, check=False)
    if out.returncode != 0:
        raise RuntimeError(out.stderr.strip())
    return [line for line in out.stdout.splitlines() if line]
