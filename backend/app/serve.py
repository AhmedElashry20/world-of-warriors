"""Runs the backend: the game servers' door and the clients' door, in one process (the matchmaker is
shared memory between them), each on an address of its own.

    python -m backend.app.serve

    WOW_SERVICE_BIND   default 127.0.0.1:8080: our game servers only; never open it to the internet
    WOW_FRONT_BIND     default 127.0.0.1:8081: the clients', behind an HTTPS proxy
and the settings named in app/main.py, app/front.py and backend/.env.example.
"""

from __future__ import annotations

import asyncio
import contextlib
import logging
import os
import signal

import uvicorn

from .front import create_front
from .identity import Identities
from .main import database, from_environment
from .match import Config, Matchmaker
from .signing import Signer
from .web import Address


def _bind(name: str, default: str) -> tuple[str, int]:
    host, _, port = os.environ.get(name, default).rpartition(":")
    return host.strip("[]"), int(port)


def servers() -> list[uvicorn.Server]:
    signer = Signer(os.environ.get("WOW_SIGNING_KEY", ""), os.environ.get("WOW_SIGNING_KEY_OLD", ""))
    matchmaker = Matchmaker(Config.load(), signer)
    front_url = os.environ.get("WOW_FRONT_DATABASE_URL", "")
    if not front_url:
        raise RuntimeError("WOW_FRONT_DATABASE_URL is not set")
    service = from_environment(matchmaker)
    front = create_front(database(front_url), signer, matchmaker, Identities.from_environment(),
                         address=Address(os.environ.get("WOW_TRUSTED_PROXIES", "")))
    out = []
    for app, (host, port), most in ((service, _bind("WOW_SERVICE_BIND", "127.0.0.1:8080"), 500),
                                    (front, _bind("WOW_FRONT_BIND", "127.0.0.1:8081"), 2000)):
        # No access log: it would keep every player's address. Whoever asks is limited, not written down.
        # Our own code reads X-Forwarded-For, by its own rule (web.Address), so uvicorn does not.
        out.append(uvicorn.Server(uvicorn.Config(app, host=host, port=port, access_log=False, proxy_headers=False, server_header=False,
                                                 limit_concurrency=most, timeout_keep_alive=20, timeout_graceful_shutdown=10,
                                                 h11_max_incomplete_event_size=16 * 1024, log_level="info", lifespan="off")))
    return out


async def run() -> None:
    both = servers()
    for s in both:
        s.capture_signals = contextlib.nullcontext  # type: ignore[method-assign] (one handler for the two, below)

    def stop() -> None:
        for s in both:
            s.should_exit = True

    loop = asyncio.get_running_loop()
    for sig in (signal.SIGINT, signal.SIGTERM):
        loop.add_signal_handler(sig, stop)
    # Either ending ends both: half a backend is worse than one started again by its keeper.
    tasks = [asyncio.create_task(s.serve()) for s in both]
    await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
    stop()
    await asyncio.gather(*tasks)


if __name__ == "__main__":
    logging.getLogger("uvicorn.error").setLevel(logging.INFO)
    asyncio.run(run())
