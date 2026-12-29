"""One game machine's keeper: starts a process for each match the matchmaker orders here, watches that
it lives, keeps its log without anybody's address in it, shows its numbers, and lets matches end before
the machine stops or changes to another version of the game.

    python -m backend.ops.supervisor --builds /srv/wow/builds --slots 12 --port 7800

    WOW_BACKEND_URL, WOW_SERVICE_TOKEN   the service API, over the private network (environment only)
    WOW_PUBLIC_ADDRESS                   where players reach this machine
    WOW_REGION                           the region of the matchmaker's list it is in
    WOW_HOST_NAME                        this machine's name to the matchmaker (default: its own)

    --builds    a folder with a folder for each version of the game, each with a server.json:
                {"version": "0.1.0", "command": ["./WorldOfWarriorsServer.sh", "{url}", "-server"]}
                (`{url}` is the map and its options; the command runs in its build's folder). A new
                version is put beside the old one and both are offered; a file named `retired` in the old
                one's folder stops offering it, and its folder can go when its last match has ended.
    --slots     matches at once. Measure first: backend/README.md, "How much one machine carries".
    --port      the first match's port (UDP); the next ones follow.
    --echo      the port the game measures its way here with (UDP; ops/echo.py). 0: none.
    --metrics   where /metrics (Prometheus' text form) and /health are read; this machine only.

SIGTERM: no new matches; those being played end first (each process is told by a file); then it stops.
A second SIGTERM, or --drain-most seconds, ends them at once. Standard library only: nothing else has to
be installed on a game machine.
"""

from __future__ import annotations

import argparse
import dataclasses
import http.server
import json
import os
import pathlib
import re
import signal
import socket
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))

from backend.ops.echo import Echo  # noqa: E402

BEAT = 5.0
START_MOST = 240.0       # a process that has not measured itself by then never came up
SILENT_MOST = 30.0       # ... and one that stops measuring itself hangs
LOG_MOST = 50 * 1024 * 1024
LOG_DAYS = 14
MEMORY_MOST = 90.0       # percent: above it no new match, whatever the slots say
CLEAN_EXITS = (0, 128 + signal.SIGTERM, -signal.SIGTERM)

WORD = re.compile(r"^[A-Za-z0-9_.-]{1,64}$")
# What an order may ask of a match (everything else is refused: it ends in a command line).
OPTIONS = {"time": re.compile(r"^(|morning|noon|sunset|night|rain|night_rain)$")}

# Nobody's address, ticket, platform id or name stays in a log.
ADDRESS = re.compile(r"(?<![\w.])(?:\d{1,3}(?:\.\d{1,3}){3}|\[(?:[0-9a-fA-F]{0,4}:){2,7}[0-9a-fA-F]{0,4}\]|(?:[0-9a-fA-F]{0,4}:){3,7}[0-9a-fA-F]{0,4})"
                     r"(?::\d{1,5})?(?![\w.])")
SAID = re.compile(r"(?i)\b(ticket|name|wow_name|wow_char|userid|uniqueid|authorization)(\s*[=:]\s*)[^\s?&,\]]+")
KILLED = re.compile(r"(LogWow: (?:Display: )?).* killed by .* with ")
JOINED = re.compile(r"(?i)(join succeeded:).*$")


def scrub(line: str) -> str:
    line = KILLED.sub(r"\1- killed by - with ", JOINED.sub(r"\1 -", SAID.sub(r"\1\2-", line)))
    return ADDRESS.sub("<address>", line)


@dataclasses.dataclass
class Build:
    folder: pathlib.Path
    version: str
    command: list[str]


def builds(folder: pathlib.Path) -> dict[str, Build]:
    """The versions this machine can run, newest folder first; a damaged one is passed over."""
    out: dict[str, Build] = {}
    for d in sorted((p for p in folder.iterdir() if p.is_dir()), key=lambda p: p.stat().st_mtime, reverse=True):
        if (d / "retired").exists() or not (d / "server.json").exists():
            continue
        try:
            said = json.loads((d / "server.json").read_text("utf-8"))
            version, command = said["version"], said["command"]
        except (ValueError, KeyError, TypeError, OSError) as e:
            print(f"build {d.name}: server.json is no good ({type(e).__name__})", flush=True)
            continue
        if isinstance(version, str) and WORD.match(version) and isinstance(command, list) and command and all(isinstance(c, str) for c in command):
            out.setdefault(version, Build(d, version, command))
    return out


class Log:
    """A match's log: scrubbed, held to a size, one file a match."""

    def __init__(self, path: pathlib.Path, most: int = LOG_MOST) -> None:
        self.path, self.most, self.size = path, most, 0
        self.file = path.open("w", encoding="utf-8", errors="replace")

    def pump(self, source) -> None:
        for raw in iter(source.readline, b""):
            line = scrub(raw.decode("utf-8", "replace").rstrip("\r\n")) + "\n"
            if self.size < self.most:
                self.file.write(line)
                self.file.flush()
            self.size += len(line)
        if self.size > self.most:
            self.file.write(f"... {self.size - self.most} more bytes were not kept\n")
        self.file.close()


@dataclasses.dataclass
class Match:
    order: str
    slot: int
    version: str
    mode: str
    city: str
    started: float
    process: subprocess.Popen
    metrics: pathlib.Path
    pump: threading.Thread
    seen: float = 0.0
    numbers: dict = dataclasses.field(default_factory=dict)
    told: bool = False


class Supervisor:
    def __init__(self, args: argparse.Namespace, env: dict[str, str]) -> None:
        self.args = args
        self.url = env.get("WOW_BACKEND_URL", "").rstrip("/")
        self.key = env.get("WOW_SERVICE_TOKEN", "")
        self.address = env.get("WOW_PUBLIC_ADDRESS", "")
        self.region = env.get("WOW_REGION", "local")
        self.name = re.sub(r"[^A-Za-z0-9_.-]", "-", env.get("WOW_HOST_NAME", "") or socket.gethostname())[:48]
        if not self.url or not self.key or not self.address:
            sys.exit("WOW_BACKEND_URL, WOW_SERVICE_TOKEN and WOW_PUBLIC_ADDRESS are needed (backend/.env.example)")
        # A match's process is given what it needs of the environment and no more.
        self.child_env = {k: v for k, v in env.items() if k in ("PATH", "HOME", "USER", "LANG", "TMPDIR", "LD_LIBRARY_PATH", "WOW_BACKEND_URL",
                                                                "WOW_SERVICE_TOKEN", "WOW_PUBLIC_ADDRESS", "WOW_REGION")}
        self.child_env["WOW_REGION"] = self.region
        self.work: pathlib.Path = args.work.resolve()
        self.logs = self.work / "logs"
        self.logs.mkdir(parents=True, exist_ok=True)
        self.matches: dict[int, Match] = {}
        self.lock = threading.Lock()
        self.draining = 0.0
        self.now_or_never = False
        self.counts = {"started": 0, "ended": 0, "crashed": 0, "hung": 0, "refused": 0}
        self.backend_ok = 0.0

    # --- One match ---

    def start(self, order: dict) -> None:
        """Starts what the matchmaker ordered. Its words end in a command line, so each is held to its
        form here too, whoever sent them; no shell reads them."""
        words = {k: order.get(k) for k in ("match", "mode", "game", "city", "map", "version")}
        size, options = order.get("size"), order.get("options") or {}
        slot = next((i for i in range(self.args.slots) if i not in self.matches), None)
        build = builds(self.args.builds).get(str(words["version"]))
        good = (all(isinstance(v, str) and WORD.match(v) for v in words.values()) and isinstance(size, int) and 1 <= size <= 100
                and isinstance(options, dict))
        if slot is None or build is None or not good:
            self.counts["refused"] += 1
            print(f"order refused: {'no slot' if slot is None else 'no such version' if build is None else 'not an order'}", flush=True)
            return
        url = f"/Game/Maps/{words['map']}?game={words['game']}?team={max(1, size // 2)}?MaxPlayers={size + 4}"
        when = options.get("time", "")
        if isinstance(when, str) and when and OPTIONS["time"].match(when):
            url += f"?time={when}"
        if options.get("bots") is False:
            url += "?bots=0"
        port = self.args.port + slot
        instance = f"slot{slot}"
        metrics = self.work / f"{instance}.json"
        for old in (metrics, pathlib.Path(f"{metrics}.drain")):
            old.unlink(missing_ok=True)
        command = [c.replace("{url}", url) for c in build.command]
        command += [f"-port={port}", f"-WowMatch={words['match']}", f"-WowServer={self.name}-{port}-{words['match'][:8]}", f"-WowMode={words['mode']}",
                    f"-WowSize={size}", f"-WowInstance={instance}", f"-WowServerDir={self.work}", "-unattended", "-stdout", "-FullStdOutLogOutput",
                    "-NODEFAULTLOG", "-LogCmds=LogNet Warning, LogHandshake Error, LogOnline Warning"]
        process = subprocess.Popen(command, cwd=build.folder, env=self.child_env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, start_new_session=True)
        log = Log(self.logs / f"{time.strftime('%Y%m%d-%H%M%S', time.gmtime())}-{words['match']}.log")
        pump = threading.Thread(target=log.pump, args=(process.stdout,), daemon=True)
        pump.start()
        with self.lock:
            self.matches[slot] = Match(words["match"], slot, build.version, words["mode"], words["city"], time.monotonic(), process, metrics, pump)
        self.counts["started"] += 1
        print(f"match {words['match']}: {words['mode']} in {words['city']}, version {build.version}, port {port}, process {process.pid}", flush=True)

    def tell_drain(self) -> None:
        for m in self.matches.values():
            if not m.told:
                pathlib.Path(f"{m.metrics}.drain").touch()
                m.told = True

    def look(self) -> None:
        """Each match's process: ended, crashed, or no longer measuring itself."""
        now = time.monotonic()
        for slot, m in list(self.matches.items()):
            code = m.process.poll()
            if code is None:
                try:
                    said = json.loads(m.metrics.read_text("utf-8"))
                    if isinstance(said, dict) and said.get("at") != m.numbers.get("at"):
                        m.numbers, m.seen = said, now
                except (OSError, ValueError):
                    pass
                silent = now - m.seen > SILENT_MOST if m.seen else now - m.started > self.args.start_most
                if silent or self.now_or_never:
                    if silent:
                        self.counts["hung"] += 1
                        print(f"match {m.order}: {'silent' if m.seen else 'never came up'}, stopped", flush=True)
                    self.kill(m)
                    code = m.process.returncode
                else:
                    continue
            m.pump.join(timeout=5)
            clean = code in CLEAN_EXITS
            self.counts["ended" if clean else "crashed"] += 1
            print(f"match {m.order}: ended after {now - m.started:.0f} s{'' if clean else f', exit code {code}'}", flush=True)
            for old in (m.metrics, pathlib.Path(f"{m.metrics}.drain")):
                old.unlink(missing_ok=True)
            with self.lock:
                del self.matches[slot]

    @staticmethod
    def kill(m: Match) -> None:
        # (Asked first: what was earned is kept in the outbox's file on the way out.)
        m.process.terminate()
        try:
            m.process.wait(timeout=15)
        except subprocess.TimeoutExpired:
            m.process.kill()
            m.process.wait()

    # --- The machine ---

    def memory(self) -> float:
        """Percent of the machine's memory in use (on a machine without /proc: by the matches)."""
        try:
            with open("/proc/meminfo", encoding="ascii") as f:
                said = {line.split(":")[0]: int(line.split()[1]) for line in f}
            return round(100.0 * (1.0 - said["MemAvailable"] / said["MemTotal"]), 1)
        except (OSError, KeyError, ValueError):
            total = os.sysconf("SC_PHYS_PAGES") * os.sysconf("SC_PAGE_SIZE") / 1048576.0
            return round(min(100.0, 100.0 * sum(float(m.numbers.get("memory_mb", 0.0)) for m in self.matches.values()) / total), 1)

    @staticmethod
    def cpu() -> float:
        return round(min(100.0, 100.0 * os.getloadavg()[0] / (os.cpu_count() or 1)), 1)

    def free(self) -> int:
        return 0 if self.draining or self.memory() > MEMORY_MOST else self.args.slots - len(self.matches)

    def beat(self) -> None:
        """This machine's word to the matchmaker, and the orders in its answer."""
        versions = list(builds(self.args.builds))[:16]
        if not versions:
            print("no build to offer", flush=True)
            return
        body = {"host": self.name, "address": self.address, "region": self.region, "versions": versions, "slots": self.args.slots,
                "free": self.free(), "cpu": self.cpu(), "memory": self.memory()}
        ask = urllib.request.Request(self.url + "/match/hosts", json.dumps(body).encode(), {
            "Authorization": f"Bearer {self.key}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(ask, timeout=5) as r:
                answer = json.loads(r.read(1 << 20))
        except (OSError, ValueError) as e:
            # (Matches go on without it; none is ordered until it answers again.)
            print(f"the backend did not answer: {e.code if isinstance(e, urllib.error.HTTPError) else type(e).__name__}", flush=True)
            return
        self.backend_ok = time.monotonic()
        for order in answer.get("start", []):
            if self.draining:
                break  # (given up with its order's time: the matchmaker asks another machine)
            self.start(order)
        if answer.get("drain"):
            self.tell_drain()

    def sweep(self) -> None:
        for f in self.logs.glob("*.log"):
            if time.time() - f.stat().st_mtime > LOG_DAYS * 86400:
                f.unlink(missing_ok=True)

    def text(self) -> str:
        """The numbers in Prometheus' text form. Labels name a match and a place, never a player."""
        out = [f"wow_slots {self.args.slots}", f"wow_slots_free {self.free()}", f"wow_draining {int(bool(self.draining))}",
               f"wow_cpu_percent {self.cpu()}", f"wow_memory_percent {self.memory()}",
               f"wow_backend_seconds_ago {time.monotonic() - self.backend_ok if self.backend_ok else -1:.0f}"]
        out += [f"wow_matches_{k}_total {v}" for k, v in self.counts.items()]
        with self.lock:
            for m in self.matches.values():
                label = f'{{match="{m.order}",mode="{m.mode}",city="{m.city}",version="{m.version}"}}'
                for k in ("players", "bots", "tick_avg_ms", "tick_p95_ms", "tick_p99_ms", "tick_worst_ms", "ticks_late", "in_bytes_s", "out_bytes_s", "memory_mb"):
                    v = m.numbers.get(k)
                    if isinstance(v, (int, float)):
                        out.append(f"wow_match_{k}{label} {v}")
        return "\n".join(out) + "\n"

    def healthy(self) -> bool:
        return bool(self.backend_ok) and time.monotonic() - self.backend_ok < 60.0

    def on_stop(self, *_: object) -> None:
        if self.draining:
            self.now_or_never = True
        self.draining = self.draining or time.monotonic()

    def run(self) -> int:
        shown = None
        if self.args.metrics:
            keeper = self

            class Shown(http.server.BaseHTTPRequestHandler):
                def do_GET(self) -> None:  # noqa: N802 (the library's name)
                    ok = self.path == "/metrics" or (self.path == "/health" and keeper.healthy())
                    body = (keeper.text() if self.path == "/metrics" else json.dumps({"ok": keeper.healthy()})).encode()
                    self.send_response(200 if ok else 503 if self.path == "/health" else 404)
                    self.send_header("Content-Type", "text/plain; version=0.0.4" if self.path == "/metrics" else "application/json")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)

                def log_message(self, *_: object) -> None:
                    pass

            host, _, port = self.args.metrics.rpartition(":")
            shown = http.server.ThreadingHTTPServer((host, int(port)), Shown)
            threading.Thread(target=shown.serve_forever, daemon=True).start()
        echo = Echo("0.0.0.0", self.args.echo).start() if self.args.echo else None
        signal.signal(signal.SIGTERM, self.on_stop)
        signal.signal(signal.SIGINT, self.on_stop)
        print(f"machine {self.name}, region {self.region}: {self.args.slots} slots from port {self.args.port}", flush=True)
        self.sweep()
        next_beat = 0.0
        while not (self.draining and not self.matches):
            now = time.monotonic()
            if self.draining:
                self.tell_drain()
                if now - self.draining > self.args.drain_most:
                    self.now_or_never = True
            self.look()
            if now >= next_beat:
                next_beat = now + BEAT
                self.beat()
            time.sleep(0.25)
        self.beat()  # (no slot free: nothing more is ordered here)
        if echo:
            echo.stop()
        if shown:
            shown.shutdown()
        print("stopped: every match had ended", flush=True)
        return 0


def arguments(argv: list[str] | None = None) -> argparse.Namespace:
    p = argparse.ArgumentParser(description="One game machine's keeper")
    p.add_argument("--builds", type=pathlib.Path, required=True)
    p.add_argument("--work", type=pathlib.Path, default=pathlib.Path("wow-server"), help="numbers and logs")
    p.add_argument("--slots", type=int, required=True)
    p.add_argument("--port", type=int, default=7800)
    p.add_argument("--echo", type=int, default=0)
    p.add_argument("--metrics", default="", help="e.g. 127.0.0.1:9400")
    p.add_argument("--drain-most", type=float, default=960.0)
    p.add_argument("--start-most", type=float, default=START_MOST)
    a = p.parse_args(argv)
    if not 1 <= a.slots <= 512 or not 1024 <= a.port <= 65535 - a.slots:
        p.error("slots or port out of range")
    return a


if __name__ == "__main__":
    sys.exit(Supervisor(arguments(), dict(os.environ)).run())
