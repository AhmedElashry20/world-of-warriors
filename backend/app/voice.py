"""The Living World's voices: a person's line spoken by a text-to-speech service, once per line and
voice (the backend keeps it; a repeated line costs nothing), packed as IMA ADPCM (adpcm.py) for
the game server to pass to the player.

The service is the owner's choice (docs/LIVING_WORLD.md), from the environment, never the repo:
    WOW_TTS_PROVIDER   "google" (Cloud Text-to-Speech) or "elevenlabs"
    WOW_TTS_KEY        that service's API key
    WOW_TTS_TIMEOUT    seconds (default 20)
Each person's voice per service and language is data: data/living/npcs.json "voices".
"""

from __future__ import annotations

import base64
import hashlib
import json
import os
import struct
import urllib.error
import urllib.parse
import urllib.request
from typing import Protocol

from . import adpcm

RATE = 16000  # Hz: enough for speech, and both services give it


class VoiceError(Exception):
    """The service could not be reached or refused."""


class Speaker(Protocol):
    name: str

    def speak(self, text: str, voice: str, lang: str) -> bytes:
        """16-bit little-endian mono PCM at RATE."""
        ...


def pcm_of(data: bytes) -> bytes:
    """The samples of a WAV file (its "data" chunk), or the bytes as they are when not a WAV."""
    if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        return data[: len(data) // 2 * 2]
    pos = 12
    while pos + 8 <= len(data):
        tag, size = data[pos:pos + 4], struct.unpack_from("<I", data, pos + 4)[0]
        if tag == b"data":
            body = data[pos + 8:pos + 8 + size]
            return body[: len(body) // 2 * 2]
        pos += 8 + size + (size & 1)
    raise VoiceError("a WAV without data")


def _post(url: str, body: dict, headers: dict, timeout: float) -> bytes:
    req = urllib.request.Request(url, data=json.dumps(body).encode(), method="POST",
                                 headers={"content-type": "application/json", **headers})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.read()
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        raise VoiceError(type(e).__name__) from e


class GoogleSpeaker:
    """Cloud Text-to-Speech, POST v1/text:synthesize (LINEAR16 comes with a WAV header)."""

    name = "google"
    URL = "https://texttospeech.googleapis.com/v1/text:synthesize"

    def __init__(self, key: str, timeout: float = 20.0) -> None:
        self.key, self.timeout = key, timeout

    def speak(self, text: str, voice: str, lang: str) -> bytes:
        code = voice.rsplit("-", 3)[0] if voice.count("-") >= 3 else ("ar-XA" if lang == "ar" else "en-US")
        raw = _post(self.URL + "?" + urllib.parse.urlencode({"key": self.key}),
                    {"input": {"text": text}, "voice": {"languageCode": code, "name": voice},
                     "audioConfig": {"audioEncoding": "LINEAR16", "sampleRateHertz": RATE}}, {}, self.timeout)
        try:
            audio = base64.b64decode(json.loads(raw)["audioContent"])
        except (ValueError, KeyError, TypeError) as e:
            raise VoiceError("unreadable answer") from e
        return pcm_of(audio)


class ElevenLabsSpeaker:
    """ElevenLabs, POST v1/text-to-speech/{voice_id}?output_format=pcm_16000."""

    name = "elevenlabs"
    URL = "https://api.elevenlabs.io/v1/text-to-speech/"

    def __init__(self, key: str, timeout: float = 20.0, model: str = "eleven_multilingual_v2") -> None:
        self.key, self.timeout, self.model = key, timeout, model

    def speak(self, text: str, voice: str, lang: str) -> bytes:
        if not voice or not all(c.isalnum() for c in voice):
            raise VoiceError("no voice id")
        raw = _post(self.URL + voice + "?" + urllib.parse.urlencode({"output_format": f"pcm_{RATE}"}),
                    {"text": text, "model_id": self.model, "language_code": lang}, {"xi-api-key": self.key}, self.timeout)
        return pcm_of(raw)


def from_environment() -> Speaker | None:
    provider, key = os.environ.get("WOW_TTS_PROVIDER", ""), os.environ.get("WOW_TTS_KEY", "")
    timeout = float(os.environ.get("WOW_TTS_TIMEOUT", "20"))
    if not key:
        return None
    if provider == "google":
        return GoogleSpeaker(key, timeout)
    if provider == "elevenlabs":
        return ElevenLabsSpeaker(key, timeout)
    return None


def voice_for(npc: dict, provider: str, lang: str) -> str:
    """The person's voice on this service in this language ("" when none is set)."""
    v = (npc.get("voices") or {}).get(provider, "")
    if isinstance(v, dict):
        v = v.get(lang) or v.get("ar") or ""
    return v if isinstance(v, str) else ""


def line_id(provider: str, voice: str, lang: str, text: str) -> str:
    """The same line in the same voice is one recording (40 hex characters)."""
    return hashlib.sha256("\x1f".join((provider, voice, lang, text)).encode()).hexdigest()[:40]


def pack(pcm: bytes) -> bytes:
    samples = list(struct.unpack(f"<{len(pcm) // 2}h", pcm[: len(pcm) // 2 * 2]))
    return adpcm.encode(samples, RATE)
