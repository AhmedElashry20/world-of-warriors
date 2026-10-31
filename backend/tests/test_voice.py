"""The Living World's voices: ADPCM, the services' audio, and the recording kept once per line."""

from __future__ import annotations

import math
import pathlib
import struct

import pytest
from starlette.testclient import TestClient

from backend.app import adpcm, living, voice
from backend.app.db import PsqlDatabase
from backend.app.main import create_app

from .test_living import ATTRS, SERVICE, ADMIN, WORLD, Scripted

FIXTURE = pathlib.Path(__file__).resolve().parents[2] / "unreal" / "RulesTests" / "data" / "voice_fixture.wva"


def tone(n: int, rate: int = 16000) -> list[int]:
    """A test signal: two tones and a fade, the same every time."""
    return [int(9000 * math.sin(2 * math.pi * 440 * i / rate) * (1 - i / n) + 4000 * math.sin(2 * math.pi * 1250 * i / rate))
            for i in range(n)]


def snr(a: list[int], b: list[int]) -> float:
    sig = sum(x * x for x in a)
    err = sum((x - y) ** 2 for x, y in zip(a, b)) or 1
    return 10 * math.log10(sig / err)


def test_adpcm_round_trip():
    for n in (1, 2, 504, 505, 506, 1011, 3000):
        src = tone(n)
        data = adpcm.encode(src, 16000)
        rate, back = adpcm.decode(data)
        assert rate == 16000 and len(back) == n
        assert back[0] == src[0], "each block starts with its sample as it is"
        if n > 100:
            assert snr(src, back) > 20, f"{n} samples: speech-quality"
    data = adpcm.encode(tone(16000), 16000)
    assert len(data) < 16000 * 2 / 3.9, "about a quarter of 16-bit PCM"
    with pytest.raises(ValueError):
        adpcm.decode(b"RIFF....")
    with pytest.raises(ValueError):
        adpcm.decode(data[:-50])


def test_fixture_for_the_game_decoder():
    # The game's decoder (Rules/WowVoice) is tested against this file: it must stay what the backend
    # makes. (Rewrite it by deleting it and running this test.)
    made = adpcm.encode(tone(1200), 16000)
    if not FIXTURE.exists():
        FIXTURE.write_bytes(made)
    assert FIXTURE.read_bytes() == made


def test_wav_and_raw_pcm():
    pcm = struct.pack("<4h", 1, -2, 3, -4)
    wav = (b"RIFF" + struct.pack("<I", 36 + len(pcm)) + b"WAVE" + b"fmt " + struct.pack("<IHHIIHH", 16, 1, 1, 16000, 32000, 2, 16)
           + b"LIST" + struct.pack("<I", 3) + b"abc\x00" + b"data" + struct.pack("<I", len(pcm)) + pcm)
    assert voice.pcm_of(wav) == pcm, "past other chunks (an odd one padded)"
    assert voice.pcm_of(pcm + b"\x01") == pcm, "raw: whole samples only"


def test_voices_and_ids():
    trader = WORLD.npcs["trader_saeed"]
    assert voice.voice_for(trader, "google", "ar") == "ar-XA-Chirp3-HD-Charon"
    assert voice.voice_for(trader, "google", "en") == "en-US-Chirp3-HD-Charon"
    assert voice.voice_for(trader, "elevenlabs", "ar") == "", "not chosen yet: not voiced"
    a = voice.line_id("google", "v", "ar", "مرحبا")
    assert len(a) == 40 and a == voice.line_id("google", "v", "ar", "مرحبا") and a != voice.line_id("google", "v2", "ar", "مرحبا")


class FakeSpeaker:
    name = "google"

    def __init__(self, seconds: float = 1.0, fail: bool = False) -> None:
        self.calls = 0
        self.seconds, self.fail = seconds, fail

    def speak(self, text: str, v: str, lang: str) -> bytes:
        self.calls += 1
        if self.fail:
            raise voice.VoiceError("down")
        return struct.pack(f"<{int(16000 * self.seconds)}h", *tone(int(16000 * self.seconds)))


@pytest.fixture()
def voiced(db_url, app_url):
    model, speaker = Scripted(), FakeSpeaker(seconds=12.0)
    app = create_app(PsqlDatabase(app_url), SERVICE, ADMIN, talker=model, world=WORLD, speaker=speaker)
    with TestClient(app) as c:
        c.headers["authorization"] = f"Bearer {SERVICE}"
        pid = c.post("/v1/players", json={"external_id": "eos|voice"}).json()["id"]
        cid = c.post("/v1/characters", json={"player_id": pid, "name": "Hamad", "attributes": ATTRS}).json()["id"]
        c.post(f"/v1/admin/players/{pid}/entitlements", json={"id": "r1", "feature": "living_world", "days": 5, "reason": "t"},
               headers={"authorization": f"Bearer {ADMIN}"})
        yield {"c": c, "model": model, "speaker": speaker, "cid": cid}


def say(v, text="مرحبا", lang="ar"):
    return v["c"].post("/v1/living/talk", json={"character_id": v["cid"], "npc": "trader_saeed", "text": text, "lang": lang})


def test_a_line_spoken_once(voiced):
    voiced["model"].replies.append({"say": "أهلاً يا ولدي."})
    lid = say(voiced).json()["voice"]
    assert lid and len(lid) == 40
    assert voiced["speaker"].calls == 0, "not spoken until asked for"
    r = voiced["c"].get(f"/v1/living/voice/{lid}")
    assert r.status_code == 200 and r.headers["x-wow-codec"] == "ima-adpcm-wva1"
    rate, samples = adpcm.decode(r.content)
    assert rate == 16000 and len(samples) == 16000 * 12, "12 s (past 128 KB as hex: the psql adapter's script path)"
    assert voiced["c"].get(f"/v1/living/voice/{lid}").content == r.content and voiced["speaker"].calls == 1, "kept: paid once"
    # The same words again: the same recording.
    voiced["model"].replies.append({"say": "أهلاً يا ولدي."})
    assert say(voiced).json()["voice"] == lid


def test_voice_refusals(voiced):
    assert voiced["c"].get("/v1/living/voice/" + "0" * 40).status_code == 404, "only lines the backend noted"
    assert voiced["c"].get("/v1/living/voice/nothex").status_code == 404
    voiced["model"].replies.append("not json")
    assert say(voiced).json()["voice"] is None, "a canned line is not voiced"
    voiced["speaker"].fail = True
    voiced["model"].replies.append({"say": "Hello."})
    lid = say(voiced, "hello", "en").json()["voice"]
    r = voiced["c"].get(f"/v1/living/voice/{lid}")
    assert r.status_code == 503 and r.json()["error"] == "living.voice_off"
    voiced["speaker"].fail = False
    assert voiced["c"].get(f"/v1/living/voice/{lid}").status_code == 200, "tried again later"


def test_no_service_no_voice(db_url, app_url):
    app = create_app(PsqlDatabase(app_url), SERVICE, ADMIN, talker=Scripted({"say": "hi"}), world=WORLD)
    with TestClient(app) as c:
        c.headers["authorization"] = f"Bearer {SERVICE}"
        pid = c.post("/v1/players", json={"external_id": "eos|mute"}).json()["id"]
        cid = c.post("/v1/characters", json={"player_id": pid, "name": "Mute", "attributes": ATTRS}).json()["id"]
        c.post(f"/v1/admin/players/{pid}/entitlements", json={"id": "r2", "feature": "living_world", "days": 5, "reason": "t"},
               headers={"authorization": f"Bearer {ADMIN}"})
        r = c.post("/v1/living/talk", json={"character_id": cid, "npc": "trader_saeed", "text": "hi", "lang": "en"})
        assert r.json()["say"] == "hi" and r.json()["voice"] is None
