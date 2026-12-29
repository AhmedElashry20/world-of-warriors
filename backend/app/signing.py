"""What the backend signs itself: a player's pass to the client API, a match ticket, a nonce.

A pass is `<kind>.<claims>.<signature>`: the claims are JSON in base64url, the signature HMAC-SHA256
over the kind and the claims. Each kind has a key of its own made from the one secret
(WOW_SIGNING_KEY), so a pass of one kind is never taken for another. The secret can be changed
without throwing everyone out: the old one stays in WOW_SIGNING_KEY_OLD for an hour (it checks, it
never signs).

(Not JWT: there is no algorithm for a client to choose, and nobody but this backend reads them.)
"""

from __future__ import annotations

import base64
import binascii
import hashlib
import hmac
import json
import secrets
import time
from typing import Callable

MIN_KEY = 32
MAX_LENGTH = 2048


def digest(*parts: str) -> str:
    """The SHA-256 (hex) kept in place of a secret or an outside id. The secrets hashed here are 128
    random bits or more, so a plain hash cannot be guessed back."""
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def _b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def _unb64(text: str) -> bytes:
    return base64.b64decode(text + "=" * (-len(text) % 4), altchars=b"-_", validate=True)


class Signer:
    def __init__(self, key: str, old_key: str = "", clock: Callable[[], float] = time.time) -> None:
        if len(key) < MIN_KEY or (old_key and len(old_key) < MIN_KEY):
            raise ValueError("the signing key must be at least 32 characters")
        self.keys = [k.encode() for k in (key, old_key) if k]
        self.clock = clock

    @staticmethod
    def _sign(master: bytes, kind: str, body: str) -> bytes:
        key = hmac.digest(master, b"wow:" + kind.encode(), "sha256")
        return hmac.digest(key, f"{kind}.{body}".encode(), "sha256")

    def make(self, kind: str, claims: dict, seconds: float) -> str:
        """`claims` for `seconds`, with an id of its own (`jti`)."""
        full = dict(claims, exp=int(self.clock() + seconds), jti=secrets.token_hex(8))
        body = _b64(json.dumps(full, separators=(",", ":"), ensure_ascii=False).encode())
        return f"{kind}.{body}.{_b64(self._sign(self.keys[0], kind, body))}"

    def read(self, kind: str, text: object) -> dict | None:
        """The claims, or None: not of this kind, not ours, changed, or run out."""
        if not isinstance(text, str) or len(text) > MAX_LENGTH or not text.isascii():
            return None
        parts = text.split(".")
        if len(parts) != 3 or parts[0] != kind:
            return None
        try:
            given = _unb64(parts[2])
            if not any(hmac.compare_digest(given, self._sign(k, kind, parts[1])) for k in self.keys):
                return None
            # (Read only once the signature holds.)
            claims = json.loads(_unb64(parts[1]))
        except (binascii.Error, ValueError):
            return None
        if not isinstance(claims, dict) or not isinstance(claims.get("exp"), int) or claims["exp"] <= self.clock():
            return None
        return claims
