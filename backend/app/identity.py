"""A player's sign-in with somebody we do not run: Epic, Apple, Google, PlayStation, Xbox.

The game signs in with the provider on the device and sends us the token it got; we check it here
and keep nothing of it but a hash of the provider's id for the player. We never see a password.

Each is a JSON Web Token signed by the provider (RS256), checked against the keys the provider
publishes:
    apple    https://appleid.apple.com        for our bundle id        (WOW_APPLE_AUD)
    google   https://accounts.google.com      for our client id        (WOW_GOOGLE_AUD)
    epic, psn, xbox: through Epic Online Services' Connect, which signs one token for all of them
             https://api.epicgames.dev         for our EOS client id    (WOW_EOS_AUD)
A provider without its setting is off (503 online.err_provider_off). Several ids are separated by
commas (an app's bundle on iOS and on Mac).

PlayStation and Xbox: their own tokens can only be checked with papers Sony and Microsoft give to
approved developers. EOS takes them on the console and answers with a token of the same form as the
rest, so nothing here changes when the consoles are approved.
"""

from __future__ import annotations

import json
import os
import threading
import time
import urllib.request
from typing import Callable

import jwt

from .signing import digest

PROVIDERS = ("epic", "apple", "google", "psn", "xbox")
MAX_TOKEN = 6000
LEEWAY = 30  # seconds a provider's clock may be ahead or behind
MAX_AGE = 900  # a token is for signing in now, not a pass to keep


class Refused(Exception):
    """The token is not good; `code` is what the client is told."""

    def __init__(self, code: str = "online.err_sign_in") -> None:
        super().__init__(code)
        self.code = code


class Source:
    """One signer: where its keys are, what it calls itself, and what it calls us."""

    def __init__(self, keys_url: str, issuers: tuple[str, ...], audience: str, prefix: bool = False) -> None:
        self.keys_url, self.issuers, self.prefix = keys_url, issuers, prefix
        self.audience = [a.strip() for a in audience.split(",") if a.strip()]


def _fetch(url: str) -> dict:
    with urllib.request.urlopen(url, timeout=5) as r:  # noqa: S310 (fixed https addresses, below)
        return json.loads(r.read(256 * 1024))


class Keys:
    """A provider's published keys, read again every six hours, or when a token names a new one (once a
    minute at most: a made-up name must not make us hammer the provider)."""

    TTL, AGAIN = 6 * 3600.0, 60.0

    def __init__(self, fetch: Callable[[str], dict] = _fetch, clock: Callable[[], float] = time.monotonic) -> None:
        self.fetch, self.clock = fetch, clock
        self.held: dict[str, tuple[float, dict]] = {}
        self.lock = threading.Lock()

    def get(self, url: str, kid: str):
        with self.lock:
            at, keys = self.held.get(url, (-1e18, {}))
            age = self.clock() - at
            if age > self.TTL or (kid not in keys and age > self.AGAIN):
                try:
                    fresh = {k["kid"]: jwt.PyJWK(k, algorithm="RS256").key for k in self.fetch(url).get("keys", [])
                             if isinstance(k, dict) and k.get("kty") == "RSA" and isinstance(k.get("kid"), str)}
                except Exception:  # noqa: BLE001 (the provider away, or nonsense: the old keys still hold)
                    if not keys:
                        raise Refused("online.err_provider_away") from None
                    fresh = keys
                keys = fresh
                self.held[url] = (self.clock(), keys)
            if kid not in keys:
                raise Refused()
            return keys[kid]


class Identities:
    # EOS's name for the account behind its token (its `act.eat` claim) -> ours.
    EOS_KINDS = {"epicgames": "epic", "psn": "psn", "xbl": "xbox"}

    def __init__(self, apple: str = "", google: str = "", eos: str = "", keys: Keys | None = None,
                 clock: Callable[[], float] = time.time) -> None:
        self.keys, self.clock = keys or Keys(), clock
        self.sources: dict[str, Source] = {}
        if apple:
            self.sources["apple"] = Source("https://appleid.apple.com/auth/keys", ("https://appleid.apple.com",), apple)
        if google:
            self.sources["google"] = Source("https://www.googleapis.com/oauth2/v3/certs",
                                            ("https://accounts.google.com", "accounts.google.com"), google)
        if eos:
            src = Source("https://api.epicgames.dev/auth/v1/oauth/jwks", ("https://api.epicgames.dev",), eos, prefix=True)
            self.sources.update(epic=src, psn=src, xbox=src)

    @classmethod
    def from_environment(cls) -> "Identities":
        return cls(os.environ.get("WOW_APPLE_AUD", ""), os.environ.get("WOW_GOOGLE_AUD", ""), os.environ.get("WOW_EOS_AUD", ""))

    def check(self, provider: str, token: object, nonce: str = "") -> tuple[str, float]:
        """(the hash we know the player by, when the token runs out); Refused when it is not good.

        `nonce`: the one we gave for this sign-in. Apple and Google sign its SHA-256 into the token,
        so a token caught elsewhere is no use here; EOS has no such claim, so its tokens are held to
        their age, and every token is taken once only (the caller's wow_use_token)."""
        src = self.sources.get(provider)
        if src is None:
            raise Refused("online.err_provider_off")
        if not isinstance(token, str) or not 20 <= len(token) <= MAX_TOKEN:
            raise Refused()
        try:
            head = jwt.get_unverified_header(token)
            # The algorithm is ours to say, never the token's ("none", or our public key as an HMAC secret).
            if head.get("alg") != "RS256" or not isinstance(head.get("kid"), str):
                raise Refused()
            claims = jwt.decode(token, self.keys.get(src.keys_url, head["kid"]), algorithms=["RS256"], audience=src.audience,
                                leeway=LEEWAY, options={"require": ["exp", "iat", "iss", "aud", "sub"], "verify_iss": False})
        except jwt.PyJWTError:
            raise Refused() from None
        issuer = str(claims["iss"])
        if not (issuer in src.issuers or (src.prefix and any(issuer.startswith(i + "/") for i in src.issuers))):
            raise Refused()
        if self.clock() - float(claims["iat"]) > MAX_AGE:
            raise Refused("online.err_sign_in_old")
        sub = claims["sub"]
        if not isinstance(sub, str) or not 1 <= len(sub) <= 255:
            raise Refused()
        if provider in ("apple", "google"):
            if not nonce or claims.get("nonce") != digest(nonce):
                raise Refused()
            return digest(provider, sub), float(claims["exp"])
        # EOS: which kind of account signed in, so an Epic one is not shown as a PlayStation's.
        act = claims.get("act")
        kind = str(act.get("eat", "")) if isinstance(act, dict) else ""
        if self.EOS_KINDS.get(kind.split("_")[0]) != provider:
            raise Refused()
        # The product user id is one per player of ours, whichever of their accounts signed in.
        return digest("eos", sub), float(claims["exp"])
