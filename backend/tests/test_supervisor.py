"""One game machine: the keeper of its matches (ops/supervisor.py) against the real service API and
matchmaker, with a small stand-in for the game server's program; and the region's echo (ops/echo.py)."""

from __future__ import annotations

import json
import os
import pathlib
import signal
import socket
import subprocess
import sys
import threading
import time
import urllib.request

import pytest
import uvicorn

from backend.app.main import create_app
from backend.app.match import Config, Matchmaker
from backend.app.signing import Signer
from backend.ops import supervisor
from backend.ops.echo import Echo

ROOT = pathlib.Path(__file__).resolve().parents[2]
KEY = "s" * 40
ACCOUNT, SOLDIER = "11111111-1111-4111-8111-111111111111", "22222222-2222-4222-8222-222222222222"

# What a game server does, as far as its keeper is concerned (Game/WowServerLink.cpp).
STAND_IN = r'''
import json, os, pathlib, sys, time, urllib.request
said = dict(a[1:].split("=", 1) for a in sys.argv[1:] if a.startswith("-") and "=" in a)
url = next(a for a in sys.argv[1:] if a.startswith("/Game/"))
work = pathlib.Path(said["WowServerDir"])
name = said["WowInstance"]
(work / (name + ".argv")).write_text(json.dumps({"argv": sys.argv[1:], "env": sorted(k for k in os.environ if k.startswith("WOW") or "SECRET" in k)}))
print("LogNet: Login request: ?Name=Fahad?ticket=abc.def.ghi userId: NULL:Mac-1234 from 192.168.1.44:51123", flush=True)
behave = pathlib.Path("behave").read_text().strip()
if behave == "crash":
    sys.exit(3)
def ask(path, body):
    r = urllib.request.Request(os.environ["WOW_BACKEND_URL"] + path, json.dumps(body).encode(),
        {"Authorization": "Bearer " + os.environ["WOW_SERVICE_TOKEN"], "Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(r, timeout=5).read())
n = 0
while not (work / (name + ".json.drain")).exists():
    n += 1
    if not (behave == "hang" and n > 3):
        ask("/match/servers", {"server": said["WowServer"], "address": os.environ["WOW_PUBLIC_ADDRESS"], "port": int(said["port"]), "region": "local",
            "version": "0.1.0", "map": url.split("?")[0].split("/")[-1], "mode": said["WowMode"], "state": "open", "players": 0, "bots": 4,
            "size": int(said["WowSize"]), "match": said["WowMatch"], "tick_ms": 3.5})
        (work / (name + ".json")).write_text(json.dumps({"at": n, "players": 0, "bots": 4, "tick_p95_ms": 3.5, "memory_mb": 900}))
    time.sleep(0.2)
ask("/match/servers/" + said["WowServer"] + "/gone", {})
'''


def free_port(kind: int = socket.SOCK_STREAM) -> int:
    with socket.socket(socket.AF_INET, kind) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class NoDatabase:
    """The routes used here read nothing from it."""
    def audit(self, *_: object, **__: object) -> None: ...
    def ping(self) -> bool:
        return True


@pytest.fixture()
def service():
    m = Matchmaker(Config({"local": {"host": "127.0.0.1", "port": 7700}}, {"test": "Test"}, {"tdm": {"game": "tdm", "size": 8}}, ()),
                   Signer("k" * 40, ""), every=0.0)
    port = free_port()
    s = uvicorn.Server(uvicorn.Config(create_app(NoDatabase(), KEY, "a" * 40, matchmaker=m), port=port, log_level="error", lifespan="off"))
    t = threading.Thread(target=s.run, daemon=True)
    t.start()
    while not s.started:
        time.sleep(0.02)
    yield m, f"http://127.0.0.1:{port}/v1"
    s.should_exit = True
    t.join(timeout=5)


class Machine:
    def __init__(self, folder: pathlib.Path, url: str, behave: str = "well", *more: str) -> None:
        self.build = folder / "builds" / "one"
        self.build.mkdir(parents=True)
        (self.build / "stand_in.py").write_text(STAND_IN)
        (self.build / "behave").write_text(behave)
        (self.build / "server.json").write_text(json.dumps({"version": "0.1.0", "command": [sys.executable, "stand_in.py", "{url}", "-server"]}))
        self.work = folder / "work"
        self.metrics = free_port()
        self.out = (folder / "out.txt").open("w+")
        env = {**os.environ, "WOW_BACKEND_URL": url, "WOW_SERVICE_TOKEN": KEY, "WOW_PUBLIC_ADDRESS": "127.0.0.1", "WOW_HOST_NAME": "m1",
               "WOW_ADMIN_TOKEN": "never for a match", "SOME_SECRET": "never for a match"}
        self.process = subprocess.Popen([sys.executable, "-m", "backend.ops.supervisor", "--builds", str(folder / "builds"), "--work", str(self.work),
                                         "--slots", "2", "--port", "7900", "--metrics", f"127.0.0.1:{self.metrics}", *more],
                                        cwd=ROOT, env=env, stdout=self.out, stderr=subprocess.STDOUT)

    def text(self) -> str:
        self.out.flush()
        return (pathlib.Path(self.out.name)).read_text()

    def numbers(self) -> str:
        with urllib.request.urlopen(f"http://127.0.0.1:{self.metrics}/metrics", timeout=2) as r:
            return r.read().decode()

    def end(self) -> None:
        if self.process.poll() is None:
            self.process.send_signal(signal.SIGTERM)
            self.process.send_signal(signal.SIGTERM)
            self.process.wait(timeout=30)
        self.out.close()


def until(what, seconds: float = 20.0):
    ends = time.monotonic() + seconds
    while time.monotonic() < ends:
        got = what()
        if got:
            return got
        time.sleep(0.1)
    raise AssertionError("it never came")


WANT = {"mode": "tdm", "city": "any", "version": "0.1.0", "control": "pad", "pings": {"local": 10}, "mixed": False, "squad": ""}


def room(m: Matchmaker):
    """A room starts its match at once (nobody else is waited for)."""
    with m.lock:
        return m.room_new(ACCOUNT, SOLDIER, {**WANT, "city": "test", "size": 6, "options": {"time": "night", "bots": False}})


def state(m: Matchmaker, s) -> dict:
    with m.lock:
        return m.view(m.get(ACCOUNT, s.id), ACCOUNT)


def test_a_match_ordered_played_and_drained(service, tmp_path):
    m, url = service
    machine = Machine(tmp_path, url)
    try:
        until(lambda: m.hosts.get("m1"))
        s = room(m)
        ready = until(lambda: state(m, s) if state(m, s)["state"] == "ready" else None)
        assert (ready["address"], ready["port"], ready["server"][:8]) == ("127.0.0.1", 7900, "m1-7900-")
        given = json.loads((machine.work / "slot0.argv").read_text())
        assert "/Game/Maps/Test?game=tdm?team=3?MaxPlayers=10?time=night?bots=0" in given["argv"]
        # The secret is in its environment, never on its command line; nothing else secret is there at all.
        assert not any(KEY in a for a in given["argv"])
        assert "WOW_ADMIN_TOKEN" not in given["env"] and "SOME_SECRET" not in given["env"]
        shown = until(lambda: machine.numbers() if "tick_p95_ms{" in machine.numbers() else None)
        assert "wow_slots_free 1\n" in shown and 'city="test"' in shown and ACCOUNT not in shown
        # Told to stop: the match is told to drain, ends, and only then the machine goes.
        machine.process.send_signal(signal.SIGTERM)
        assert machine.process.wait(timeout=20) == 0
        assert "stopped: every match had ended" in machine.text() and "exit code" not in machine.text()
        assert not m.servers and m.hosts["m1"].free == 0
        log = next((machine.work / "logs").glob("*.log")).read_text()
        assert "Login request" in log and not any(w in log for w in ("192.168", "Fahad", "abc.def", "Mac-1234"))
    finally:
        machine.end()


def test_a_match_that_crashes_frees_its_slot(service, tmp_path):
    m, url = service
    machine = Machine(tmp_path, url, "crash")
    try:
        until(lambda: m.hosts.get("m1"))
        room(m)
        until(lambda: "exit code 3" in machine.text())
        until(lambda: "wow_matches_crashed_total 1" in machine.numbers() and "wow_slots_free 2\n" in machine.numbers())
    finally:
        machine.end()


def test_a_match_that_hangs_is_stopped(service, tmp_path, monkeypatch):
    m, url = service
    # (A shorter patience than the real one, set the same way a slow machine would lengthen it.)
    args = supervisor.arguments(["--builds", str(tmp_path / "b"), "--work", str(tmp_path / "w"), "--slots", "1", "--port", "7950"])
    monkeypatch.setattr(supervisor, "SILENT_MOST", 1.0)
    (tmp_path / "b" / "one").mkdir(parents=True)
    (tmp_path / "b" / "one" / "stand_in.py").write_text(STAND_IN)
    (tmp_path / "b" / "one" / "behave").write_text("hang")
    (tmp_path / "b" / "one" / "server.json").write_text(json.dumps({"version": "0.1.0", "command": [sys.executable, "stand_in.py", "{url}"]}))
    keeper = supervisor.Supervisor(args, {**os.environ, "WOW_BACKEND_URL": url, "WOW_SERVICE_TOKEN": KEY, "WOW_PUBLIC_ADDRESS": "127.0.0.1"})
    keeper.start({"match": "abcd1234", "mode": "tdm", "game": "tdm", "city": "test", "map": "Test", "version": "0.1.0", "size": 8, "options": {}})
    assert keeper.free() == 0

    def gone() -> bool:
        keeper.look()
        return not keeper.matches

    until(gone, 30.0)
    assert keeper.counts["hung"] == 1 and keeper.free() == 1


def test_orders_are_held_to_their_form(tmp_path):
    (tmp_path / "b" / "one").mkdir(parents=True)
    (tmp_path / "b" / "one" / "server.json").write_text(json.dumps({"version": "0.1.0", "command": ["/usr/bin/false", "{url}"]}))
    args = supervisor.arguments(["--builds", str(tmp_path / "b"), "--work", str(tmp_path / "w"), "--slots", "1"])
    keeper = supervisor.Supervisor(args, {"WOW_BACKEND_URL": "http://127.0.0.1:1/v1", "WOW_SERVICE_TOKEN": KEY, "WOW_PUBLIC_ADDRESS": "127.0.0.1"})
    good = {"match": "abcd1234", "mode": "tdm", "game": "tdm", "city": "test", "map": "Test", "version": "0.1.0", "size": 8, "options": {}}
    for wrong in ({"map": "Test?cmd=1"}, {"map": "../../x"}, {"match": "-exec=1 2"}, {"game": ""}, {"version": "9.9.9"}, {"size": "8"}, {"size": 5000}, {"options": [1]}):
        keeper.start({**good, **wrong})
    assert keeper.counts == {"started": 0, "ended": 0, "crashed": 0, "hung": 0, "refused": 8}


def test_builds_side_by_side(tmp_path):
    for name, version, retired in (("a", "0.1.0", True), ("b", "0.2.0", False), ("c", "0.3.0", False)):
        (tmp_path / name).mkdir()
        (tmp_path / name / "server.json").write_text(json.dumps({"version": version, "command": ["x"]}))
        if retired:
            (tmp_path / name / "retired").touch()
    (tmp_path / "d").mkdir()
    (tmp_path / "d" / "server.json").write_text("{")
    assert set(supervisor.builds(tmp_path)) == {"0.2.0", "0.3.0"}


@pytest.mark.parametrize("line, kept, lost", [
    ("[2026.12.29-21.04.33:120][ 12]LogNet: Close: 10.0.0.7:7777, Driver: x", "[2026.12.29-21.04.33:120][ 12]", "10.0.0.7"),
    ("LogNet: Login request: /Game/Maps/Test?Name=أحمد?ticket=t.x.y userId: ABC-1", "Login request", "أحمد"),
    ("LogNet: Join succeeded: Fahad the first", "Join succeeded", "Fahad"),
    ("LogWow: جندي 12 killed by Sara with ak (head)", "killed by - with ak (head)", "جندي"),
    ("LogWow: جندي 12 killed by Sara with ak", "killed by", "Sara"),
    ("LogNet: RemoteAddr: [2001:db8:0:1::5]:51111 closed", "closed", "2001:db8"),
    ("LogWow: Server: 8 players, 8 bots; tick 3.10 ms", "8 players, 8 bots; tick 3.10 ms", "address"),
])
def test_logs_keep_no_personal_data(line, kept, lost):
    out = supervisor.scrub(line)
    assert kept in out and lost not in out


def test_the_echo_gives_back_what_came_and_no_more():
    echo = Echo("127.0.0.1", 0).start()
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.settimeout(0.5)
            s.sendto(b"12345678", ("127.0.0.1", echo.port))
            assert s.recvfrom(200)[0] == b"12345678"
            s.sendto(b"x" * 65, ("127.0.0.1", echo.port))  # too long: not answered
            with pytest.raises(TimeoutError):
                s.recvfrom(200)
            for _ in range(100):
                s.sendto(b"again", ("127.0.0.1", echo.port))
            got = 0
            with pytest.raises(TimeoutError):
                while True:
                    s.recvfrom(200)
                    got += 1
            assert got == 39  # forty in ten seconds from one address, one of them used above
    finally:
        echo.stop()
