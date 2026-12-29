"""What both doors share: a body read no further than its limit, whose address is asking, and limits
that do not themselves grow without end under a flood."""

from __future__ import annotations

import ipaddress
import json
import time
from collections import OrderedDict
from typing import Callable

from starlette.requests import Request
from starlette.responses import JSONResponse


def error(status: int, code: str, **more: object) -> JSONResponse:
    headers = {"retry-after": str(more.pop("retry"))} if "retry" in more else None
    return JSONResponse({"error": code, **more}, status_code=status, headers=headers)


class TooLarge(Exception):
    pass


async def read_body(request: Request, most: int) -> bytes:
    """The body, or TooLarge as soon as it passes `most` (never held whole first)."""
    said = request.headers.get("content-length", "")
    if said.isdigit() and int(said) > most:
        raise TooLarge
    got = bytearray()
    async for part in request.stream():
        got += part
        if len(got) > most:
            raise TooLarge
    return bytes(got)


def parse_object(raw: bytes) -> dict | None:
    """A JSON object, else None. (Deep nesting ends in RecursionError; NaN and Infinity are not JSON.)"""
    def never(_: str) -> None:
        raise ValueError
    try:
        body = json.loads(raw or b"null", parse_constant=never)
        if b"\\ud" in raw.lower():
            # (Half of a surrogate pair is no text: it can be neither hashed nor stored. A whole pair passes.)
            json.dumps(body, ensure_ascii=False).encode()
    except (ValueError, RecursionError):
        return None
    return body if isinstance(body, dict) else None


class Address:
    """Who is asking. Behind our own proxy (WOW_TRUSTED_PROXIES, addresses or networks) it is the last
    address the proxy wrote in X-Forwarded-For; from anyone else that header is only a claim, and is
    not read. An IPv6 home or phone has a whole /64 to ask from, so it counts as one."""

    def __init__(self, trusted: str = "") -> None:
        self.trusted = [ipaddress.ip_network(t.strip()) for t in trusted.split(",") if t.strip()]

    def of(self, request: Request) -> str:
        peer = request.client.host if request.client else ""
        try:
            ip = ipaddress.ip_address(peer)
        except ValueError:
            return peer or "?"
        if any(ip in n for n in self.trusted):
            hops = [h.strip() for h in request.headers.get("x-forwarded-for", "").split(",") if h.strip()]
            for hop in reversed(hops):
                try:
                    ip = ipaddress.ip_address(hop)
                except ValueError:
                    break
                if not any(ip in n for n in self.trusted):
                    break
        if ip.version == 6:
            if ip.ipv4_mapped:
                return str(ip.ipv4_mapped)
            return str(ipaddress.ip_network((ip, 64), strict=False))
        return str(ip)


class Limits:
    """Token buckets by name: `rules` = {name: (tokens a second, most at once)}. At most `most`
    callers are remembered; the ones not heard from longest go first (theirs are full again anyway)."""

    def __init__(self, rules: dict[str, tuple[float, float]], clock: Callable[[], float] = time.monotonic, most: int = 100_000) -> None:
        self.rules, self.clock, self.most = rules, clock, most
        self.held: OrderedDict[tuple[str, str], tuple[float, float]] = OrderedDict()

    def allow(self, name: str, who: str, cost: float = 1.0) -> bool:
        rate, burst = self.rules[name]
        now = self.clock()
        left, at = self.held.pop((name, who), (burst, now))
        left = min(burst, left + (now - at) * rate)
        ok = left >= cost
        self.held[(name, who)] = (left - cost if ok else left, now)
        while len(self.held) > self.most:
            self.held.popitem(last=False)
        return ok

    def wait(self, name: str) -> int:
        """Whole seconds until one more is allowed (for Retry-After)."""
        rate = self.rules[name][0]
        return max(1, int(1.0 / rate + 0.999)) if rate > 0 else 3600
