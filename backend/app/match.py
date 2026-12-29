"""Finding a match: which players go to which game server.

The game servers and the machines they run on tell this service what they are doing every few
seconds; a player's device says what it wants to play and how far each region is; the answer is a
server and a ticket, signed, for that server only, good for a minute and taken once.

`Matchmaker` is plain Python over a clock (no web, no database), so every rule here is tested by
itself; `service_routes` and `client_routes` put it behind the two doors (README.md).

Everything lives in memory. After a restart the servers and machines are known again within one
heartbeat, a player waiting asks again by itself, and nobody already playing is touched: a match
needs this service only at its door. So one copy runs at a time.

What a client says decides only what it could choose anyway: its city, its mode, how far it says
each region is (held between 5 and 999 ms, known regions only). How it plays (touch, pad, mouse) is
its word too, until a game server has seen its input: then the server's word counts.
"""

from __future__ import annotations

import json
import os
import pathlib
import re
import secrets
import threading
import time
from collections import Counter
from dataclasses import dataclass, field
from typing import Callable

from .signing import Signer

HEARTBEAT = 5.0           # how often a server or machine is heard from
FORGET = 15.0             # silent this long: gone
TICKET_SECONDS = 60.0     # time to load the map's first part and connect
ASKED_SECONDS = 20.0      # a search nobody asks about any more has been left
GATHER_SECONDS = 6.0      # wait for others before starting a match for oneself
BOTS_SECONDS = 15.0       # ... and no longer than this: bots fill the rest
FAR_AFTER = 30.0          # a server further than NEAR_PING is taken only after this long
NEAR_PING = 120           # ms: shots land where they were aimed
UNKNOWN_PING = 250        # ms, for a region the client did not measure
START_SECONDS = 150.0     # a match's process that is not up by then is not coming
SQUAD_MOST = 4
SQUAD_SECONDS = 3600.0
ROOM_SECONDS = 3600.0     # an empty room's code is kept this long
MOST_SEARCHES, MOST_SQUADS, MOST_ROOMS, MOST_SERVERS = 20_000, 10_000, 5_000, 2_000

CONTROLS = ("touch", "pad", "mouse")  # from the least exact to the most
ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"  # (no 0 O 1 I L: read out over the phone)
NAME = re.compile(r"^[A-Za-z0-9_.:-]{1,64}$")
VERSION = re.compile(r"^[A-Za-z0-9_.+-]{1,32}$")
ADDRESS = re.compile(r"^[A-Za-z0-9.:\[\]-]{1,253}$")
CODE = re.compile(rf"^[{ALPHABET}]{{6}}$")


def new_code(length: int = 6) -> str:
    return "".join(secrets.choice(ALPHABET) for _ in range(length))


def clean_code(raw: object) -> str:
    """A code as the player typed it (spaces, dashes, small letters), or ''."""
    text = re.sub(r"[\s-]", "", raw).upper() if isinstance(raw, str) and len(raw) <= 24 else ""
    return text if CODE.match(text) else ""


class Bad(Exception):
    """The request cannot be done; `code` is what the caller is told."""

    def __init__(self, code: str, status: int = 422) -> None:
        super().__init__(code)
        self.code, self.status = code, status


@dataclass
class Config:
    regions: dict[str, dict]
    cities: dict[str, str]
    modes: dict[str, dict]
    versions: tuple[str, ...] = ()  # empty: any version a server runs

    @classmethod
    def load(cls, path: str | None = None) -> "Config":
        f = pathlib.Path(path or os.environ.get("WOW_MATCH_CONFIG") or pathlib.Path(__file__).with_name("match_config.json"))
        c = json.loads(f.read_text(encoding="utf-8"))
        return cls(c["regions"], c["cities"], c["modes"], tuple(c.get("versions", ())))


@dataclass
class Member:
    """One player in a search."""
    account: str
    character: str
    control: str
    pings: dict[str, int] = field(default_factory=dict)
    ticket: str = ""
    jti: str = ""


@dataclass
class Search:
    id: str
    mode: str
    city: str  # "any": whichever is playing
    version: str
    pool: str  # touch, pad, mouse, or "any"
    members: dict[str, Member]
    created: float
    asked: float
    squad: str = ""
    room: str = ""
    server: str = ""
    match: str = ""
    ready_at: float = 0.0

    def ping(self, region: str) -> int:
        """The furthest member's: a squad plays where nobody in it is left behind."""
        return max((m.pings.get(region, UNKNOWN_PING) for m in self.members.values()), default=UNKNOWN_PING)


@dataclass
class Server:
    id: str
    address: str
    port: int
    region: str
    version: str
    map: str
    mode: str
    state: str
    players: int
    size: int
    match: str
    seen: float
    bots: int = 0
    tick_ms: float = 0.0
    pool: str = ""   # who plays here ("" until somebody does)
    room: str = ""   # a private room's code
    # Seats given but not counted by the server yet: ticket id -> (until, when it was taken or 0).
    seats: dict[str, tuple[float, float]] = field(default_factory=dict)

    def free(self) -> int:
        return self.size - self.players - len(self.seats)


@dataclass
class Host:
    id: str
    address: str
    region: str
    versions: tuple[str, ...]
    slots: int
    free: int
    seen: float
    cpu: float = 0.0
    memory: float = 0.0
    failed_until: float = 0.0  # a start there did not come up: others first for a while


@dataclass
class Order:
    """A match asked of a machine and not up yet."""
    id: str
    host: str
    region: str
    mode: str
    city: str
    version: str
    pool: str
    size: int
    created: float
    room: str = ""
    options: dict = field(default_factory=dict)
    sent: bool = False


@dataclass
class Squad:
    code: str
    leader: str
    members: dict[str, Member]
    version: str
    touched: float
    search: str = ""


@dataclass
class Room:
    code: str
    owner: str
    mode: str
    city: str
    version: str
    size: int
    options: dict
    touched: float
    region: str = ""


class Matchmaker:
    def __init__(self, config: Config, signer: Signer, clock: Callable[[], float] = time.monotonic, every: float = 0.25) -> None:
        self.config, self.signer, self.clock = config, signer, clock
        # The line is gone through this often at most, from its head, whoever's word sets it off: a
        # thousand players asking cost no more than one, and nobody jumps it.
        self.every, self.last = every, -1e18
        self.by_map = {m: c for c, m in config.cities.items()}
        self.servers: dict[str, Server] = {}
        self.hosts: dict[str, Host] = {}
        self.orders: dict[str, Order] = {}
        self.searches: dict[str, Search] = {}
        self.of_account: dict[str, str] = {}  # account -> its search
        self.squads: dict[str, Squad] = {}
        self.squad_of: dict[str, str] = {}
        self.rooms: dict[str, Room] = {}
        self.seen_control: dict[str, str] = {}  # account -> how a server saw it play
        self.draining: set[str] = set()  # versions, machines or servers told to finish
        self.turn = 0
        # Seats of the matches being started that are spoken for, and the searches one match could
        # answer together (both worked out afresh each time the line is gone through).
        self.given: Counter[str] = Counter()
        self.alike: dict[tuple, list[Search]] = {}
        self.lock = threading.Lock()  # (both doors' handlers run in threads: one at a time in here)

    # --- What the servers and machines say (the service's token) ---

    def server_says(self, s: dict) -> dict:
        now = self.clock()
        old = self.servers.get(s["server"])
        if old is None and len(self.servers) >= MOST_SERVERS:
            raise Bad("too_many", 503)
        order = self.orders.get(s["match"]) if s["match"] else None
        new = Server(s["server"], s["address"], s["port"], s["region"], s["version"], s["map"], s["mode"], s["state"], s["players"],
                     s["size"], s["match"], now, s["bots"], s["tick_ms"])
        if old is not None:
            new.pool, new.room = old.pool, old.room
            # A seat taken is counted by the server from its next word on; one never taken runs out.
            new.seats = {t: (until, taken) for t, (until, taken) in old.seats.items()
                         if (taken == 0.0 and until > now) or (taken > 0.0 and taken > now - 1.0)}
        if order is not None:
            new.pool, new.room = new.pool or order.pool, order.room
            if s["state"] == "open":
                del self.orders[order.id]
        elif new.players == 0 and not new.seats and not new.room:
            new.pool = ""  # empty again: whoever comes next
        self.servers[new.id] = new
        for account, control in s.get("seen", {}).items():
            if len(self.seen_control) < 200_000 or account in self.seen_control:
                self.seen_control[account] = control
        self.tick()
        return {"ttl": int(FORGET), "drain": bool({new.id, new.version, new.region} & self.draining)}

    def server_gone(self, server: str) -> None:
        self.servers.pop(server, None)

    def host_says(self, h: dict) -> dict:
        now = self.clock()
        old = self.hosts.get(h["host"])
        # What it was not told of yet is not in its own count.
        untold = sum(o.host == h["host"] and not o.sent for o in self.orders.values())
        self.hosts[h["host"]] = Host(h["host"], h["address"], h["region"], tuple(h["versions"]), h["slots"], h["free"] - untold, now, h["cpu"],
                                     h["memory"], old.failed_until if old else 0.0)
        self.tick()
        start = []
        for o in self.orders.values():
            if o.host == h["host"] and not o.sent:
                o.sent = True
                start.append({"match": o.id, "mode": o.mode, "game": self.config.modes[o.mode]["game"], "city": o.city,
                              "map": self.config.cities[o.city], "version": o.version, "size": o.size, "options": o.options})
        return {"ttl": int(FORGET), "start": start, "drain": bool({h["host"], h["region"]} & self.draining)}

    def redeem(self, server: str, ticket: object) -> dict:
        """The claims of a ticket good at `server`, else Bad. (Once only: the caller's database.)"""
        claims = self.signer.read("ticket", ticket)
        if claims is None or claims.get("s") != server:
            raise Bad("online.err_ticket", 403)
        return claims

    def redeemed(self, server: str, jti: str) -> None:
        s = self.servers.get(server)
        if s and jti in s.seats:
            s.seats[jti] = (s.seats[jti][0], self.clock())

    # --- What the players ask ---

    def control_of(self, account: str, said: str) -> str:
        return self.seen_control.get(account, said)

    def _member(self, account: str, character: str, control: str, pings: dict[str, int]) -> Member:
        return Member(account, character, self.control_of(account, control), pings)

    def search(self, account: str, character: str, want: dict) -> Search:
        self.leave(account)
        if len(self.searches) >= MOST_SEARCHES:
            raise Bad("online.err_busy", 503)
        now = self.clock()
        members = {account: self._member(account, character, want["control"], want["pings"])}
        code = want.get("squad", "")
        if code:
            squad = self.squads.get(code)
            if squad is None or account not in squad.members:
                raise Bad("online.err_squad", 404)
            if squad.leader != account:
                raise Bad("online.err_not_leader", 409)
            for m in squad.members.values():
                if m.account != account:
                    self.leave(m.account)
                    members[m.account] = Member(m.account, m.character, self.control_of(m.account, m.control), m.pings)
            squad.touched = now
        # Friends with different controls play together, among those with the most exact of theirs.
        pool = "any" if want["mixed"] else max((m.control for m in members.values()), key=CONTROLS.index)
        s = Search(secrets.token_hex(16), want["mode"], want["city"], want["version"], pool, members, now, now, squad=code)
        self._keep(s)
        if code:
            self.squads[code].search = s.id
        self.tick()
        return s

    def _keep(self, s: Search) -> None:
        self.searches[s.id] = s
        for a in s.members:
            self.of_account[a] = s.id

    def get(self, account: str, search: str) -> Search:
        s = self.searches.get(search)
        if s is None or account not in s.members or self._left(s, self.clock()):
            raise Bad("online.err_search_gone", 404)
        s.asked = self.clock()
        self.tick()
        s = self.searches.get(search)
        if s is None:
            raise Bad("online.err_search_gone", 404)
        return s

    def leave(self, account: str) -> None:
        """Out of the search it is in; a squad's search ends for all when its leader leaves."""
        s = self.searches.get(self.of_account.pop(account, ""))
        if s is None:
            return
        squad = self.squads.get(s.squad)
        lead = squad is not None and squad.leader == account
        m = s.members.pop(account, None)
        if m and m.jti and s.server in self.servers:
            self.servers[s.server].seats.pop(m.jti, None)
        if not s.members or lead:
            self._drop(s)

    def _drop(self, s: Search) -> None:
        self.searches.pop(s.id, None)
        for m in s.members.values():
            if self.of_account.get(m.account) == s.id:
                del self.of_account[m.account]
            if m.jti and s.server in self.servers:
                self.servers[s.server].seats.pop(m.jti, None)
        squad = self.squads.get(s.squad)
        if squad and squad.search == s.id:
            squad.search = ""

    def view(self, s: Search, account: str) -> dict:
        now = self.clock()
        out = {"search": s.id, "waited": int(now - s.created), "mode": s.mode, "city": s.city, "poll_after": 2}
        if s.room:
            out["room"] = s.room
        if s.server:
            server = self.servers[s.server]
            m = s.members[account]
            out.update(state="ready", address=server.address, port=server.port, ticket=m.ticket, server=server.id,
                       city=self.by_map.get(server.map, ""), mode=server.mode, map=server.map,
                       expires_in=max(0, int(s.ready_at + TICKET_SECONDS - now)))
            return out
        out["state"] = "starting" if s.match in self.orders else "waiting"
        out["players"] = sum(len(o.members) for o in self.alike.get(self._kind(s), [s]) if self._same_city(o, s))
        # Nobody can take it now: the game offers a match on the device with bots meanwhile.
        out["no_server"] = out["state"] == "waiting" and now - s.created > BOTS_SECONDS
        return out

    # --- Squads ---

    def squad_new(self, account: str, character: str, version: str, control: str, pings: dict[str, int]) -> Squad:
        self.squad_leave(account)
        if len(self.squads) >= MOST_SQUADS:
            raise Bad("online.err_busy", 503)
        code = new_code()
        while code in self.squads or code in self.rooms:
            code = new_code()
        q = Squad(code, account, {account: Member(account, character, control, pings)}, version, self.clock())
        self.squads[code] = q
        self.squad_of[account] = code
        return q

    def squad_join(self, code: str, account: str, character: str, version: str, control: str, pings: dict[str, int]) -> Squad:
        q = self.squads.get(code)
        if q is None:
            raise Bad("online.err_squad", 404)
        if account not in q.members:
            if len(q.members) >= SQUAD_MOST:
                raise Bad("online.err_squad_full", 409)
            if version != q.version:
                raise Bad("online.err_version", 409)
            self.squad_leave(account)
        q.members[account] = Member(account, character, control, pings)
        q.touched = self.clock()
        self.squad_of[account] = code
        return q

    def squad_leave(self, account: str) -> None:
        q = self.squads.get(self.squad_of.pop(account, ""))
        if q is None:
            return
        if q.search in self.searches and self.of_account.get(account) == q.search:
            self.leave(account)
        q.members.pop(account, None)
        if not q.members:
            self.squads.pop(q.code, None)
        elif q.leader == account:
            q.leader = next(iter(q.members))

    def squad_view(self, code: str, account: str) -> dict:
        q = self.squads.get(code)
        if q is None or account not in q.members:
            raise Bad("online.err_squad", 404)
        q.touched = self.clock()
        return {"code": q.code, "leader": q.leader == account, "members": [{"character": m.character, "control": m.control,
                "leader": m.account == q.leader} for m in q.members.values()], "size": SQUAD_MOST, "search": q.search}

    # --- Rooms ---

    def room_new(self, account: str, character: str, want: dict) -> Search:
        self.leave(account)
        if len(self.rooms) >= MOST_ROOMS or sum(r.owner == account for r in self.rooms.values()) >= 3:
            raise Bad("online.err_busy", 503)
        code = new_code()
        while code in self.squads or code in self.rooms:
            code = new_code()
        self.rooms[code] = Room(code, account, want["mode"], want["city"], want["version"], want["size"], want["options"], self.clock())
        return self.room_join(code, account, character, want["version"], want["control"], want["pings"])

    def room_join(self, code: str, account: str, character: str, version: str, control: str, pings: dict[str, int]) -> Search:
        room = self.rooms.get(code)
        if room is None:
            raise Bad("online.err_room", 404)
        if version != room.version:
            raise Bad("online.err_version", 409)
        self.leave(account)
        now = room.touched = self.clock()
        s = Search(secrets.token_hex(16), room.mode, room.city, room.version, "any", {account: self._member(account, character, control, pings)},
                   now, now, room=code)
        self._keep(s)
        self.tick()
        return s

    # --- The matching itself ---

    @staticmethod
    def _kind(s: Search) -> tuple:
        """Two searches of one kind (and cities that agree) could be answered by one match."""
        return (s.mode, s.version, s.pool, s.room)

    @staticmethod
    def _same_city(a: Search, b: Search) -> bool:
        return a.city == b.city or "any" in (a.city, b.city)

    @staticmethod
    def _left(s: Search, now: float) -> bool:
        return now - s.asked > ASKED_SECONDS or bool(s.server and now > s.ready_at + TICKET_SECONDS)

    def tick(self) -> None:
        now = self.clock()
        if now - self.last < self.every:
            return
        self.last = now
        for sid in [k for k, s in self.servers.items() if now - s.seen > FORGET]:
            del self.servers[sid]
        for hid in [k for k, h in self.hosts.items() if now - h.seen > FORGET]:
            del self.hosts[hid]
        for s in self.servers.values():
            for t in [t for t, (until, taken) in s.seats.items() if taken == 0.0 and until <= now]:
                del s.seats[t]
        for o in [o for o in self.orders.values() if now - o.created > START_SECONDS or (o.host not in self.hosts and not self._up(o.id))]:
            del self.orders[o.id]
            if o.host in self.hosts:
                self.hosts[o.host].failed_until = now + 60.0
        for s in [s for s in self.searches.values() if self._left(s, now)]:
            self._drop(s)
        for q in [q for q in self.squads.values() if now - q.touched > SQUAD_SECONDS]:
            for a in q.members:
                self.squad_of.pop(a, None)
            del self.squads[q.code]
        used = {s.room for s in self.servers.values()} | {o.room for o in self.orders.values()}
        for r in [r for r in self.rooms.values() if r.code not in used and now - r.touched > ROOM_SECONDS]:
            del self.rooms[r.code]
        self.given, self.alike = Counter(), {}
        line = []
        for s in self.searches.values():
            if s.server and s.server not in self.servers:
                # It went before they got there: back in the line, at its old place.
                s.server, s.match = "", ""
                for m in s.members.values():
                    m.ticket = m.jti = ""
            if not s.server:
                if s.match in self.orders:
                    self.given[s.match] += len(s.members)
                line.append(s)
                self.alike.setdefault(self._kind(s), []).append(s)
        for s in sorted(line, key=lambda s: s.created):
            self._place(s, now)

    def _up(self, match: str) -> bool:
        return any(s.match == match for s in self.servers.values())

    def _near(self, region: str, s: Search, now: float) -> bool:
        return s.ping(region) <= NEAR_PING or now - s.created > FAR_AFTER or bool(s.room)

    def _place(self, s: Search, now: float) -> None:
        need = len(s.members)
        # A match being played (or just opened) with room for them.
        best: Server | None = None
        best_key: tuple = ()
        for v in self.servers.values():
            if (v.state != "open" or v.version != s.version or v.mode != s.mode or v.room != s.room or v.free() < need
                    or {v.id, v.version, v.region} & self.draining or not self._near(v.region, s, now)):
                continue
            if s.city != "any" and self.config.cities[s.city] != v.map:
                continue
            if not s.room and s.pool != "any" and v.pool not in ("", s.pool):
                continue
            if not s.room and s.pool == "any" and v.pool not in ("", "any"):
                continue
            # The nearest first (within 40 ms is as good), then the one with the most people in it.
            key = (-(s.ping(v.region) // 40), v.players + len(v.seats), v.id == s.match)
            if best is None or key > best_key:
                best, best_key = v, key
        if best is not None:
            self._seat(s, best, now)
            return
        # One being started that they fit in.
        if s.match in self.orders:
            return
        s.match = ""
        for o in self.orders.values():
            if (o.mode == s.mode and o.version == s.version and o.room == s.room and (s.room or o.pool == s.pool)
                    and s.city in ("any", o.city) and o.size - self.given[o.id] >= need and self._near(o.region, s, now)):
                s.match = o.id
                self.given[o.id] += need
                return
        # A new one: when enough wait together, or this one has waited long enough (bots fill it).
        together = [x for x in self.alike[self._kind(s)] if not x.match and not x.server and self._same_city(x, s)]
        people = sum(len(x.members) for x in together)
        waited = now - s.created
        size = self.rooms[s.room].size if s.room in self.rooms else int(self.config.modes[s.mode]["size"])
        if not s.room and people < size // 2 and waited < (GATHER_SECONDS if people > need else BOTS_SECONDS):
            return
        host = self._host_for(s, now)
        if host is None:
            return
        city = s.city
        if city == "any":
            names = sorted(self.config.cities)
            city = names[self.turn % len(names)]
            self.turn += 1
        o = Order(secrets.token_hex(8), host.id, host.region, s.mode, city, s.version, s.pool, size, now, s.room,
                  dict(self.rooms[s.room].options) if s.room in self.rooms else {})
        self.orders[o.id] = o
        host.free -= 1
        seats = size
        for x in sorted(together, key=lambda x: x.created):
            if x.city in ("any", city) and len(x.members) <= seats and self._near(host.region, x, now):
                x.match = o.id
                self.given[o.id] += len(x.members)
                seats -= len(x.members)

    def _host_for(self, s: Search, now: float) -> Host | None:
        good = [h for h in self.hosts.values() if h.free > 0 and s.version in h.versions and self._near(h.region, s, now)
                and not {h.id, h.region, s.version} & self.draining]
        return min(good, key=lambda h: (h.failed_until > now, s.ping(h.region) // 40, -h.free / max(1, h.slots)), default=None)

    def _seat(self, s: Search, v: Server, now: float) -> None:
        v.pool = v.pool or s.pool
        s.server, s.ready_at = v.id, now
        for m in s.members.values():
            m.ticket = self.signer.make("ticket", {"p": m.account, "c": m.character, "s": v.id, "m": v.match, "q": s.squad, "r": s.room,
                                                   "k": m.control}, TICKET_SECONDS)
            m.jti = self.signer.read("ticket", m.ticket)["jti"]
            v.seats[m.jti] = (now + TICKET_SECONDS, 0.0)

    # --- For the owner's eyes ---

    def numbers(self) -> dict:
        self.tick()
        return {"servers": len(self.servers), "open": sum(v.state == "open" for v in self.servers.values()),
                "players": sum(v.players for v in self.servers.values()), "bots": sum(v.bots for v in self.servers.values()),
                "machines": len(self.hosts), "slots_free": sum(h.free for h in self.hosts.values()), "starting": len(self.orders),
                "searching": sum(len(s.members) for s in self.searches.values() if not s.server), "squads": len(self.squads),
                "rooms": len(self.rooms), "worst_tick_ms": round(max((v.tick_ms for v in self.servers.values()), default=0.0), 2)}


# --- What is accepted from outside, before it reaches the Matchmaker ---

def _int(v: object, low: int, high: int) -> int:
    if isinstance(v, float) and v.is_integer():
        v = int(v)  # (Unreal's JSON writer sends 300 as 300.0)
    if isinstance(v, bool) or not isinstance(v, int) or not low <= v <= high:
        raise Bad("bad_request")
    return v


def _number(v: object, low: float, high: float) -> float:
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not low <= v <= high:  # (NaN fails both)
        raise Bad("bad_request")
    return float(v)


def _text(v: object, form: re.Pattern) -> str:
    if not isinstance(v, str) or not form.fullmatch(v):
        raise Bad("bad_request")
    return v


def read_server(b: dict, config: Config) -> dict:
    out = {"server": _text(b.get("server"), NAME), "address": _text(b.get("address"), ADDRESS), "port": _int(b.get("port"), 1, 65535),
           "region": _text(b.get("region"), NAME), "version": _text(b.get("version"), VERSION), "map": _text(b.get("map"), NAME),
           "mode": _text(b.get("mode"), NAME), "state": b.get("state"), "size": _int(b.get("size"), 1, 200),
           "players": _int(b.get("players"), 0, 200), "bots": _int(b.get("bots", 0), 0, 200),
           "match": _text(b["match"], NAME) if b.get("match") else "", "tick_ms": _number(b.get("tick_ms", 0.0), 0.0, 1e5)}
    if out["state"] not in ("starting", "open", "draining") or out["region"] not in config.regions or out["mode"] not in config.modes:
        raise Bad("bad_request")
    seen = b.get("seen", {})
    if not isinstance(seen, dict) or len(seen) > 200 or not all(isinstance(k, str) and NAME.match(k) and v in CONTROLS for k, v in seen.items()):
        raise Bad("bad_request")
    out["seen"] = seen
    return out


def read_host(b: dict, config: Config) -> dict:
    versions = b.get("versions")
    if not isinstance(versions, list) or not 1 <= len(versions) <= 16:
        raise Bad("bad_request")
    slots = _int(b.get("slots"), 0, 512)
    out = {"host": _text(b.get("host"), NAME), "address": _text(b.get("address"), ADDRESS), "region": _text(b.get("region"), NAME),
           "versions": [_text(v, VERSION) for v in versions], "slots": slots, "free": _int(b.get("free"), 0, slots),
           "cpu": _number(b.get("cpu", 0.0), 0.0, 1e3), "memory": _number(b.get("memory", 0.0), 0.0, 1e3)}
    if out["region"] not in config.regions:
        raise Bad("bad_request")
    return out


def read_pings(v: object, config: Config) -> dict[str, int]:
    if v is None:
        return {}
    if not isinstance(v, dict) or len(v) > 64:
        raise Bad("bad_request")
    out = {}
    for region, ms in v.items():
        if region in config.regions and isinstance(ms, (int, float)) and not isinstance(ms, bool) and ms == ms:
            out[region] = int(min(999.0, max(5.0, ms)))
    return out


def read_want(b: dict, config: Config, room: bool = False) -> dict:
    version = _text(b.get("version"), VERSION)
    if config.versions and version not in config.versions:
        raise Bad("online.err_version", 409)
    if not isinstance(b.get("mode"), str) or b["mode"] not in config.modes or not isinstance(b.get("city"), str) or b.get("control") not in CONTROLS:
        raise Bad("bad_request")
    city = b["city"]
    if city not in config.cities and (city != "any" or room):
        raise Bad("bad_request")
    mixed = b.get("mixed", False)
    if not isinstance(mixed, bool):
        raise Bad("bad_request")
    out = {"mode": b["mode"], "city": city, "version": version, "control": b["control"], "pings": read_pings(b.get("pings"), config),
           "mixed": mixed, "squad": ""}
    if b.get("squad"):
        out["squad"] = clean_code(b["squad"])
        if not out["squad"]:
            raise Bad("online.err_squad", 404)
    if room:
        most = int(config.modes[b["mode"]]["size"])
        out["size"] = _int(b.get("size", most), 2, most)
        when, bots = b.get("time", ""), b.get("bots", True)
        if when not in ("", "morning", "noon", "sunset", "night", "rain", "night_rain") or not isinstance(bots, bool):
            raise Bad("bad_request")
        out["options"] = {"time": when, "bots": bots}
    return out


def region_list(config: Config) -> list[dict]:
    return [{"id": k, "host": r["host"], "port": r["port"]} for k, r in config.regions.items()]
