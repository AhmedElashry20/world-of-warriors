"""The whole backend on this machine, to build and test against: a PostgreSQL of its own (no port, a
socket only this user can open), the migrations, and both doors on 127.0.0.1. Nothing here is for a
real server, and nothing leaves this machine.

    python -m backend.ops.local <folder> [--service 8080] [--front 8081]

The folder keeps the database between runs. Fresh secrets are made each time and written to
<folder>/local.env (readable by this user only), which a game server's or a client's start script
reads: WOW_BACKEND_URL, WOW_SERVICE_TOKEN, WOW_ADMIN_TOKEN, WOW_FRONT_URL. "ready" is printed when both
doors answer; Ctrl-C (or SIGTERM) stops everything it started.

Needs PostgreSQL 16's programs: PG_BINDIR, or on the PATH.
"""

from __future__ import annotations

import argparse
import os
import pathlib
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from backend.db import migrate  # noqa: E402

OWNER = "wowowner"


def bindir() -> str:
    given = os.environ.get("PG_BINDIR", "")
    found = given if given and os.path.exists(os.path.join(given, "initdb")) else os.path.dirname(shutil.which("initdb") or "")
    if not found:
        sys.exit("PostgreSQL's programs were not found: set PG_BINDIR to the folder with initdb")
    return found


def answers(url: str) -> bool:
    try:
        with urllib.request.urlopen(url, timeout=1) as r:
            return r.status == 200
    except OSError:
        return False


def main() -> int:
    p = argparse.ArgumentParser(description="The backend on this machine")
    p.add_argument("folder", type=pathlib.Path)
    p.add_argument("--service", type=int, default=8080)
    p.add_argument("--front", type=int, default=8081)
    args = p.parse_args()
    folder: pathlib.Path = args.folder.resolve()
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    folder.chmod(0o700)
    pg = bindir()
    os.environ["PATH"] = pg + os.pathsep + os.environ.get("PATH", "")
    data = folder / "postgres"
    if not (data / "PG_VERSION").exists():
        subprocess.run([f"{pg}/initdb", "-D", str(data), "-A", "trust", "-U", OWNER, "-E", "UTF8", "--no-locale"], check=True, capture_output=True)
    # (A socket's path may be 103 characters at most: a short folder of its own, this user's alone.)
    sockets = tempfile.mkdtemp(prefix="wow_pg_")
    subprocess.run([f"{pg}/pg_ctl", "-D", str(data), "-w", "-l", str(folder / "postgres.log"), "-o",
                    f"-k {sockets} -c listen_addresses=''", "start"], check=True, capture_output=True)
    serve = None
    try:
        def url(user: str, name: str) -> str:
            return f"postgresql://{user}@/{name}?host={sockets}"

        if not migrate.psql(url(OWNER, "postgres"), "-c", "SELECT 1 FROM pg_database WHERE datname = 'wow'").strip():
            migrate.psql(url(OWNER, "postgres"), "-c", "CREATE DATABASE wow")
        for name in migrate.migrate(url(OWNER, "wow")):
            print("applied", name)
        env = {"WOW_BACKEND_URL": f"http://127.0.0.1:{args.service}/v1", "WOW_SERVICE_TOKEN": secrets.token_urlsafe(32),
               "WOW_ADMIN_TOKEN": secrets.token_urlsafe(32), "WOW_FRONT_URL": f"http://127.0.0.1:{args.front}/v1"}
        written = folder / "local.env"
        written.unlink(missing_ok=True)
        with os.fdopen(os.open(written, os.O_CREAT | os.O_WRONLY | os.O_EXCL, 0o600), "w") as f:
            f.writelines(f"export {k}='{v}'\n" for k, v in {**env, "WOW_LOCAL_DATABASE": url(OWNER, "wow")}.items())
        serve = subprocess.Popen([sys.executable, "-m", "backend.app.serve"], cwd=ROOT, env={
            **os.environ, **env, "WOW_DATABASE_URL": url("wow_app", "wow"), "WOW_FRONT_DATABASE_URL": url("wow_front", "wow"),
            "WOW_SIGNING_KEY": secrets.token_urlsafe(48), "WOW_SERVICE_BIND": f"127.0.0.1:{args.service}",
            "WOW_FRONT_BIND": f"127.0.0.1:{args.front}"})
        stopping = []
        for sig in (signal.SIGINT, signal.SIGTERM):
            signal.signal(sig, lambda *_: stopping.append(1) or serve.terminate())
        for _ in range(100):
            if answers(env["WOW_BACKEND_URL"] + "/health") and answers(env["WOW_FRONT_URL"] + "/health"):
                print("ready", flush=True)
                break
            if serve.poll() is not None:
                return serve.returncode or 1
            time.sleep(0.2)
        code = serve.wait()
        return 0 if stopping else code
    finally:
        if serve is not None and serve.poll() is None:
            serve.terminate()
            serve.wait()
        (folder / "local.env").unlink(missing_ok=True)
        subprocess.run([f"{pg}/pg_ctl", "-D", str(data), "-m", "fast", "stop"], capture_output=True)
        shutil.rmtree(sockets, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
