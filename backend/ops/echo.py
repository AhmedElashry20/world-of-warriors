"""A region's echo: the game measures its way to each region by sending a few bytes here and timing
them back (backend/README.md, `GET /v1/match/options`).

    python -m backend.ops.echo 0.0.0.0:7700

What comes in goes back as it was, never longer (so it is of no use against anybody else), 1 to 64
bytes only, and to one address no more than 40 times in ten seconds. It keeps nothing and writes
nothing down. Standard library only: it runs on the game machines.
"""

from __future__ import annotations

import socket
import sys
import threading
import time

MOST_BYTES = 64
PER_WINDOW = 40
WINDOW = 10.0
MOST_ADDRESSES = 50_000


class Echo:
    def __init__(self, host: str, port: int) -> None:
        self.socket = socket.socket(socket.AF_INET6 if ":" in host else socket.AF_INET, socket.SOCK_DGRAM)
        self.socket.bind((host, port))
        self.socket.settimeout(0.5)
        self.port: int = self.socket.getsockname()[1]
        self.answered = 0
        self._stop = threading.Event()
        self._seen: dict[str, int] = {}
        self._from = time.monotonic()

    def allowed(self, who: str) -> bool:
        now = time.monotonic()
        if now - self._from >= WINDOW or len(self._seen) >= MOST_ADDRESSES:
            self._seen.clear()
            self._from = now
        n = self._seen.get(who, 0) + 1
        self._seen[who] = n
        return n <= PER_WINDOW

    def run(self) -> None:
        while not self._stop.is_set():
            try:
                data, who = self.socket.recvfrom(MOST_BYTES + 1)
                if 1 <= len(data) <= MOST_BYTES and self.allowed(who[0]):
                    self.socket.sendto(data, who)
                    self.answered += 1
            except TimeoutError:
                continue
            except OSError:
                if self._stop.is_set():
                    break
                # (An answer that could not be delivered comes back as an error of the next receive.)
        self.socket.close()

    def start(self) -> "Echo":
        threading.Thread(target=self.run, name="echo", daemon=True).start()
        return self

    def stop(self) -> None:
        self._stop.set()


if __name__ == "__main__":
    if len(sys.argv) != 2 or ":" not in sys.argv[1]:
        sys.exit("usage: python -m backend.ops.echo <address>:<port>")
    where, _, number = sys.argv[1].rpartition(":")
    try:
        Echo(where.strip("[]"), int(number)).run()
    except KeyboardInterrupt:
        pass
