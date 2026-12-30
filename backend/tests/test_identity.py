"""Sign-ins from outside: tokens signed as Apple, Google and Epic sign them (by a key of the test's own,
published the way theirs are), and every way of forging one."""

from __future__ import annotations

import base64
import json
import time

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

from backend.app.identity import Identities, Keys, Refused
from backend.app.signing import digest

ISSUERS = {"apple": "https://appleid.apple.com", "google": "https://accounts.google.com", "epic": "https://api.epicgames.dev/auth/v1/oauth",
           "psn": "https://api.epicgames.dev/auth/v1/oauth", "xbox": "https://api.epicgames.dev"}
KINDS = {"epic": "epicgames_id_token", "psn": "psn_id_token", "xbox": "xbl_xsts_token"}
KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
OTHER = rsa.generate_private_key(public_exponent=65537, key_size=2048)


def published(key, kid: str) -> dict:
    return {**json.loads(jwt.algorithms.RSAAlgorithm.to_jwk(key.public_key())), "kid": kid, "use": "sig", "alg": "RS256"}


class Provider:
    """All the providers at once, with one signing key."""

    def __init__(self) -> None:
        self.keys = [published(KEY, "k1")]
        self.fetched = 0

    def fetch(self, _url: str) -> dict:
        self.fetched += 1
        return {"keys": self.keys}

    def identities(self, **more) -> Identities:
        return Identities("our.app, our.mac.app", "our-google", "our-eos", keys=Keys(self.fetch, **more))

    def token(self, provider: str, who: str, given: str = "", key=KEY, kid: str = "k1", alg: str = "RS256", **claims) -> str:
        aud = {"apple": "our.app", "google": "our-google"}.get(provider, "our-eos")
        now = int(time.time())
        body = {"iss": ISSUERS[provider], "aud": aud, "sub": who, "iat": now, "exp": now + 3600}
        if provider in ("apple", "google"):
            body["nonce"] = digest(given)
        else:
            body["act"] = {"eat": KINDS[provider], "pltfm": "other"}
        body.update(claims)
        return jwt.encode({k: v for k, v in body.items() if v is not None}, key, algorithm=alg, headers={"kid": kid})

    def sign_in(self, front, provider: str, who: str) -> dict:
        """What the game sends after a sign-in: with a nonce of ours where the provider takes one."""
        nonce = front.post("/v1/auth/nonce", json={}).json()["nonce"] if provider in ("apple", "google") else ""
        return {"provider": provider, "token": self.token(provider, who, nonce, jti=str(time.time_ns())), "nonce": nonce}


def refused(call) -> str:
    with pytest.raises(Refused) as e:
        call()
    return e.value.code


@pytest.mark.parametrize("provider", list(ISSUERS))
def test_a_good_token(provider):
    p = Provider()
    who, until = p.identities().check(provider, p.token(provider, "abc", "n"), "n")
    assert len(who) == 64 and "abc" not in who and until > time.time()
    assert p.identities().check(provider, p.token(provider, "abc", "n"), "n")[0] == who
    assert p.identities().check(provider, p.token(provider, "abd", "n"), "n")[0] != who


@pytest.mark.parametrize("provider", list(ISSUERS))
@pytest.mark.parametrize("wrong", [{"aud": "someone.else"}, {"iss": "https://evil.example"}, {"iss": "https://api.epicgames.dev.evil.example/x"},
                                   {"exp": 1}, {"iat": 1}, {"sub": None}, {"sub": ""}, {"exp": None}, {"iat": None}, {"key": OTHER},
                                   {"kid": "k9"}], ids=str)
def test_a_bad_token(provider, wrong):
    p = Provider()
    refused(lambda: p.identities().check(provider, p.token(provider, "abc", "n", **wrong), "n"))


def test_the_algorithm_is_ours_to_choose():
    p = Provider()
    now = int(time.time())
    body = {"iss": ISSUERS["apple"], "aud": "our.app", "sub": "abc", "iat": now, "exp": now + 60, "nonce": digest("n")}
    none = jwt.encode(body, None, algorithm="none", headers={"kid": "k1"})
    refused(lambda: p.identities().check("apple", none, "n"))
    # The public key, which everybody has, used as an HMAC secret.
    raw = lambda d: base64.urlsafe_b64encode(json.dumps(d).encode()).rstrip(b"=").decode()  # noqa: E731
    import hashlib
    import hmac
    from cryptography.hazmat.primitives import serialization
    pem = KEY.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
    head = raw({"alg": "HS256", "kid": "k1"}) + "." + raw(body)
    forged = head + "." + base64.urlsafe_b64encode(hmac.new(pem, head.encode(), hashlib.sha256).digest()).rstrip(b"=").decode()
    refused(lambda: p.identities().check("apple", forged, "n"))


def test_a_nonce_ties_a_token_to_this_sign_in():
    p = Provider()
    token = p.token("google", "abc", "mine")
    refused(lambda: p.identities().check("google", token, "yours"))
    refused(lambda: p.identities().check("google", token, ""))
    refused(lambda: p.identities().check("google", p.token("google", "abc", "mine", nonce=None), "mine"))


def test_an_epic_account_is_not_a_playstation():
    p = Provider()
    refused(lambda: p.identities().check("psn", p.token("epic", "abc")))
    refused(lambda: p.identities().check("epic", p.token("epic", "abc", act=None)))


def test_a_provider_that_is_not_set_is_off():
    assert refused(lambda: Identities().check("apple", "x" * 50, "n")) == "online.err_provider_off"
    for junk in (None, 5, "", "a.b.c", "x" * 10_000, "ي" * 50, "." * 60):
        refused(lambda: Provider().identities().check("apple", junk, "n"))


def test_the_providers_keys_are_kept_and_renewed():
    p, now = Provider(), [0.0]
    ids = p.identities(clock=lambda: now[0])
    ids.check("apple", p.token("apple", "a", "n"), "n")
    ids.check("apple", p.token("apple", "b", "n"), "n")
    assert p.fetched == 1
    # Tokens naming keys nobody has do not make us ask again and again.
    for _ in range(5):
        refused(lambda: ids.check("apple", p.token("apple", "a", "n", kid="nope"), "n"))
    assert p.fetched == 1
    # The provider changes its key: found a minute later.
    p.keys = [published(OTHER, "k2")]
    now[0] += 61
    ids.check("apple", p.token("apple", "a", "n", key=OTHER, kid="k2"), "n")
    assert p.fetched == 2


def test_the_provider_away():
    def away(_: str) -> dict:
        raise OSError("no route")
    ids = Identities("our.app", keys=Keys(away))
    assert refused(lambda: ids.check("apple", Provider().token("apple", "a", "n"), "n")) == "online.err_provider_away"
