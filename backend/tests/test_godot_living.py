"""End to end: the Godot test bed's Living World (core/living/living_link.gd, living_run.gd) against a
running backend with the stand-in model: a character connected, work asked for in Arabic, the
mission taken, every step played, the money paid once. Skipped without a Godot binary (GODOT)."""

from __future__ import annotations

import json
import os
import pathlib
import shutil
import socket
import subprocess
import sys
import time
import urllib.request

import pytest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SERVICE = "s" * 40
ADMIN = "a" * 40


def godot() -> str | None:
    for c in (os.environ.get("GODOT", ""), "/home/claude/tools/Godot_v4.7.2-stable_linux.x86_64",
              "/Applications/Godot.app/Contents/MacOS/Godot", shutil.which("godot") or ""):
        if c and os.path.exists(c):
            return c
    return None


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


@pytest.mark.skipif(godot() is None, reason="no Godot binary")
def test_godot_plays_a_living_mission(app_url):
    port = free_port()
    env = dict(os.environ, WOW_DATABASE_URL=app_url, WOW_SERVICE_TOKEN=SERVICE, WOW_ADMIN_TOKEN=ADMIN, WOW_LIVING_DEV="1")
    env.pop("WOW_LLM_API_KEY", None)
    env.pop("WOW_TTS_KEY", None)
    server = subprocess.Popen([sys.executable, "-m", "uvicorn", "backend.app.main:app", "--host", "127.0.0.1", "--port", str(port)],
                              cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    try:
        for _ in range(100):
            try:
                if urllib.request.urlopen(f"http://127.0.0.1:{port}/v1/health", timeout=1).status == 200:
                    break
            except OSError:
                time.sleep(0.1)
        else:
            pytest.fail("the backend did not start: " + server.stdout.read(4000).decode(errors="replace"))
        run = subprocess.run([godot(), "--headless", "--path", str(ROOT), "--script", "res://tests/living_e2e.gd"],
                             env=dict(env, WOW_BACKEND_URL=f"http://127.0.0.1:{port}/v1"), capture_output=True, text=True, timeout=180)
        line = next((l for l in run.stdout.splitlines() if l.startswith("E2E ")), None)
        assert line, run.stdout[-3000:] + run.stderr[-3000:]
        out = json.loads(line[4:])
        assert out["connected"] and out["accepted"] == "accepted" and out["told_accepted"], out
        assert out["steps"] == ["talk", "delivery", "talk"], out
        assert out["streamed"] >= 2 and out["streamed_last"] == out["say"], "the words came in pieces, the last one whole"
        assert out["result"] == "done" and out["told_done"], out
        assert out["paid"] == out["money"] > 0, "paid once, the mission's money"
        assert run.returncode == 0
    finally:
        server.terminate()
        server.wait(timeout=10)
