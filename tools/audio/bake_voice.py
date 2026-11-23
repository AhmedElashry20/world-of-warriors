#!/usr/bin/env python3
"""The game's spoken lines in Arabic (core/voice_lines.gd), made once with the owner's text-to-speech
service: the story's radio lines in each speaker's voice, the briefings in the commander's, and the
soldiers' shouts in each soldier's (data/voice/voices.json), from the lines' Arabic text in
localization/strings.csv.

    WOW_TTS_PROVIDER=google WOW_TTS_KEY=... python3 -I tools/audio/bake_voice.py
    python3 -I tools/audio/bake_voice.py --list      (the lines, their characters, nothing sent)

The service and key are the backend's (backend/app/voice.py: "google" for Cloud Text-to-Speech or
"elevenlabs"), from the environment, never the repository. Writes
assets/audio/voice/ar/<speaker>/<key>.wav (16 kHz mono) and data/voice/baked.json (each file's
provider, voice and text, hashed): a line whose text and voice have not changed is not asked for
again. Then import them into the project (the editor, or Godot --headless --import).
Only the lines' own words go to the service.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from backend.app import voice as tts  # noqa: E402

VOICES = ROOT / "data" / "voice" / "voices.json"
STORY = ROOT / "data" / "story"
OUT = ROOT / "assets" / "audio" / "voice" / "ar"
BAKED = ROOT / "data" / "voice" / "baked.json"
# Google's Chirp 3 HD price (docs/LIVING_WORLD.md): $30 a million characters, the first million a month free.
PRICE_PER_MILLION = 30.0


def strings() -> dict[str, str]:
    with open(ROOT / "localization" / "strings.csv", encoding="utf-8", newline="") as f:
        rows = list(csv.reader(f))
    ar = rows[0].index("ar")
    return {r[0]: r[ar] for r in rows[1:] if len(r) > ar}


def _said(v) -> list[dict]:
    out = []
    if isinstance(v, dict):
        if "who" in v and "say" in v:
            out.append(v)
        for x in v.values():
            out += _said(x)
    elif isinstance(v, list):
        for x in v:
            out += _said(x)
    return out


def lines(voices: dict) -> list[tuple[str, str]]:
    """[(speaker, key)], in the order and by the rules of VoiceLines.lines()."""
    out: list[tuple[str, str]] = []
    seen: set[tuple[str, str]] = set()

    def add(speaker: str, key: str) -> None:
        if speaker and key and (speaker, key) not in seen:
            seen.add((speaker, key))
            out.append((speaker, key))

    for path in sorted(STORY.glob("m*.json")):
        m = json.loads(path.read_text(encoding="utf-8"))
        for key in m.get("briefing", []):
            add(voices.get("briefing", ""), key)
        for line in _said(m):
            add(line["who"].removeprefix("story.who."), line["say"])
    for key in voices.get("callouts", []):
        for s in voices.get("soldiers", []):
            add(s, key)
    return out


def write_wav(path: Path, pcm: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(tts.RATE)
        w.writeframes(pcm)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--list", action="store_true", help="list the lines and their length; nothing is sent")
    ap.add_argument("--force", action="store_true", help="ask for every line again")
    args = ap.parse_args()
    voices = json.loads(VOICES.read_text(encoding="utf-8"))
    text = strings()
    todo = lines(voices)
    missing = [k for _, k in todo if not text.get(k, "").strip()]
    if missing:
        print(f"no Arabic text for: {', '.join(sorted(set(missing)))}", file=sys.stderr)
        return 1
    chars = sum(len(text[k]) for _, k in todo)
    if args.list:
        for s, k in todo:
            print(f"{s:12} {k:28} {text[k]}")
        print(f"{len(todo)} lines, {chars} characters (at most ${chars * PRICE_PER_MILLION / 1e6:.2f} "
              "at Chirp 3 HD's price, under its free million a month)")
        return 0
    speaker = tts.from_environment()
    if speaker is None:
        print("No voice service: set WOW_TTS_PROVIDER (google or elevenlabs) and WOW_TTS_KEY "
              "(docs/LIVING_WORLD.md, Voices). Nothing was made.", file=sys.stderr)
        return 2
    baked = json.loads(BAKED.read_text(encoding="utf-8")) if BAKED.exists() else {}
    made = kept = 0
    for s, k in todo:
        voice = voices["speakers"].get(s, {}).get(speaker.name, "")
        if not voice:
            print(f"no {speaker.name} voice for {s} in {VOICES.relative_to(ROOT)}", file=sys.stderr)
            return 1
        out = OUT / s / f"{k}.wav"
        rel = str(out.relative_to(ROOT))
        mark = hashlib.sha1(f"{speaker.name}|{voice}|{text[k]}".encode()).hexdigest()
        if not args.force and baked.get(rel) == mark and out.exists():
            kept += 1
            continue
        try:
            pcm = speaker.speak(text[k], voice, "ar")
        except tts.VoiceError as e:
            print(f"{s} {k}: the service refused or could not be reached ({e})", file=sys.stderr)
            BAKED.write_text(json.dumps(baked, indent=1, sort_keys=True) + "\n", encoding="utf-8")
            return 3
        write_wav(out, pcm)
        baked[rel] = mark
        made += 1
        print(f"{rel}: {len(pcm) / 2 / tts.RATE:.1f} s", flush=True)
    BAKED.write_text(json.dumps(baked, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    print(f"{made} made, {kept} as they were ({len(todo)} lines). Import them into the project next.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
