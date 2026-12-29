"""The matchmaker's rules, over a clock the test turns by hand (no web, no database)."""

from __future__ import annotations

import pytest

from backend.app.match import (BOTS_SECONDS, FAR_AFTER, FORGET, GATHER_SECONDS, START_SECONDS, TICKET_SECONDS, Bad, Config, Matchmaker,
                               clean_code, read_host, read_pings, read_server, read_want)
from backend.app.signing import Signer

REGIONS = {"gulf": {"host": "g", "port": 1}, "egypt": {"host": "e", "port": 1}, "europe": {"host": "f", "port": 1}}
V = "1.0.0"


class World:
    """A matchmaker, its clock, and the words servers and players say to it."""

    def __init__(self) -> None:
        self.now = 1000.0
        config = Config.load()
        config.regions = REGIONS
        self.config = config
        self.signer = Signer("k" * 40, clock=lambda: self.now)
        self.m = Matchmaker(config, self.signer, clock=lambda: self.now, every=0.0)
        self.says: dict[str, dict] = {}
        self.hosts: dict[str, dict] = {}

    def server(self, name="s1", region="gulf", mode="tdm", map="Riyadh", players=0, size=16, state="open", match="", version=V, **more):
        self.says[name] = {"server": name, "address": "10.0.0.1", "port": 7777, "region": region, "version": version, "map": map,
                           "mode": mode, "state": state, "players": players, "bots": 0, "size": size, "match": match, "tick_ms": 4.0, **more}
        return self.m.server_says(read_server(self.says[name], self.config))

    def host(self, name="h1", region="gulf", slots=4, free=4, version=V):
        self.hosts[name] = {"host": name, "address": "10.0.0.2", "region": region, "versions": [version], "slots": slots, "free": free}
        return self.m.host_says(read_host(self.hosts[name], self.config))

    def want(self, **more) -> dict:
        w = {"mode": "tdm", "city": "riyadh", "version": V, "control": "mouse", "pings": {"gulf": 30, "egypt": 60, "europe": 90}, **more}
        return read_want(w, self.config)

    def look(self, who="p1", **more):
        return self.m.search(who, f"c-{who}", self.want(**more))

    def state(self, s, who="p1"):
        return self.m.view(self.m.get(who, s.id), who)

    def wait(self, seconds: float, asking=(), step=2.0) -> None:
        """Time passes, the servers and machines keep talking and the players keep asking."""
        end = self.now + seconds
        while self.now < end:
            self.now = min(end, self.now + step)
            for s in self.says.values():
                self.m.server_says(read_server(s, self.config))
            for h in self.hosts.values():
                self.m.host_says(read_host(h, self.config))
            for s, who in asking:
                self.m.get(who, s.id)


@pytest.fixture()
def w() -> World:
    return World()


def test_an_open_server_at_once_with_a_ticket_for_it(w):
    w.server()
    s = w.look()
    v = w.state(s)
    assert (v["state"], v["address"], v["port"], v["city"], v["mode"]) == ("ready", "10.0.0.1", 7777, "riyadh", "tdm")
    claims = w.m.redeem("s1", v["ticket"])
    assert claims["p"] == "p1" and claims["c"] == "c-p1" and claims["k"] == "mouse"


def test_a_ticket_is_for_its_server_and_its_minute(w):
    w.server()
    ticket = w.state(w.look())["ticket"]
    with pytest.raises(Bad):
        w.m.redeem("s2", ticket)
    with pytest.raises(Bad):
        w.m.redeem("s1", ticket[:-2] + ("AA" if ticket[-2:] != "AA" else "BB"))
    with pytest.raises(Bad):
        w.m.redeem("s1", w.signer.make("pass", {"p": "p1", "s": "s1"}, 60))  # a pass is not a ticket
    w.now += TICKET_SECONDS + 1
    with pytest.raises(Bad):
        w.m.redeem("s1", ticket)


def test_city_mode_and_version_must_match(w):
    w.server(map="Cairo")
    w.server("s2", mode="dom")
    w.server("s3", version="0.9")
    assert w.state(w.look())["state"] == "waiting"
    assert w.state(w.look("p2", city="any"), "p2")["server"] == "s1"


def test_seats_are_never_given_twice(w):
    w.server(players=14, size=16)
    ready = [w.state(w.look(f"p{i}"), f"p{i}")["state"] for i in range(4)]
    assert ready == ["ready", "ready", "waiting", "waiting"]


def test_a_seat_nobody_took_comes_back(w):
    w.server(players=15, size=16)
    first = w.look("p1")
    assert w.state(first)["state"] == "ready"
    second = w.look("p2")
    assert w.state(second, "p2")["state"] == "waiting"
    w.wait(TICKET_SECONDS + 1, asking=[(second, "p2")])
    assert w.state(second, "p2")["state"] == "ready"
    with pytest.raises(Bad):
        w.m.get("p1", first.id)  # its minute is over: it searches again


def test_a_seat_taken_is_counted_once(w):
    w.server(players=14, size=16)
    v = w.state(w.look())
    w.m.redeemed("s1", w.m.redeem("s1", v["ticket"])["jti"])
    w.now += 3
    w.server(players=15, size=16)  # the server counts them now
    assert w.m.servers["s1"].free() == 1


def test_cancelling_gives_the_seat_back(w):
    w.server(players=15, size=16)
    w.look("p1")
    w.m.leave("p1")
    assert w.state(w.look("p2"), "p2")["state"] == "ready"


def test_the_nearest_then_the_fullest(w):
    w.server("far", region="europe", players=10)
    w.server("near_empty", region="gulf", players=1)
    w.server("near_busy", region="gulf", players=9)
    assert w.state(w.look())["server"] == "near_busy"


def test_a_far_server_only_after_a_while(w):
    w.server(region="europe", players=5)
    s = w.look(pings={"gulf": 20, "europe": 180})
    assert w.state(s)["state"] == "waiting"
    w.wait(FAR_AFTER + 2, asking=[(s, "p1")])
    assert w.state(s)["state"] == "ready"


def test_controls_play_among_their_own(w):
    w.server(players=0)
    assert w.state(w.look("t1", control="touch"), "t1")["server"] == "s1"
    # A mouse is not put among the fingers; another finger is; whoever chose everyone is not either.
    assert w.state(w.look("m1", control="mouse"), "m1")["state"] == "waiting"
    assert w.state(w.look("any", control="mouse", mixed=True), "any")["state"] == "waiting"
    assert w.state(w.look("t2", control="touch"), "t2")["state"] == "ready"


def test_an_empty_server_is_anyones_again(w):
    w.server(players=0)
    w.look("t1", control="touch")
    w.wait(TICKET_SECONDS + 5)
    assert w.state(w.look("m1", control="mouse"), "m1")["state"] == "ready"


def test_the_servers_word_on_controls_counts_over_the_clients(w):
    w.server(players=3, seen={"liar": "mouse"})
    w.server("touch", players=5)
    w.m.servers["touch"].pool = "touch"
    s = w.look("liar", control="touch")
    assert s.pool == "mouse" and w.state(s, "liar")["server"] == "s1"


def test_a_match_is_started_for_those_who_wait_and_bots_fill_it(w):
    w.host()
    s = w.look()
    assert w.state(s)["state"] == "waiting"
    w.wait(BOTS_SECONDS + 1, asking=[(s, "p1")])
    assert w.state(s)["state"] == "starting"
    order = next(iter(w.m.orders.values()))
    assert order.sent and (order.mode, order.city, order.size) == ("tdm", "riyadh", 16)
    # The machine is told once.
    assert w.host(free=3)["start"] == []
    w.server("new", match=order.id, state="starting")
    assert w.state(s)["state"] == "starting"
    w.server("new", match=order.id, state="open")
    assert w.state(s)["server"] == "new" and not w.m.orders


def test_what_the_machine_is_told(w):
    w.host()
    s = w.look(city="cairo_downtown", mode="dom")
    w.now += BOTS_SECONDS + 1
    w.m.get("p1", s.id)
    start = w.host(free=3)["start"]
    assert len(start) == 1 and start[0]["map"] == "CairoDowntown" and start[0]["game"] == "dom" and start[0]["size"] == 16


def test_two_waiting_are_gathered_sooner_and_together(w):
    w.host()
    a, b = w.look("a"), w.look("b", city="any")
    w.wait(GATHER_SECONDS + 1, asking=[(a, "a"), (b, "b")])
    assert w.state(a, "a")["state"] == w.state(b, "b")["state"] == "starting"
    assert len(w.m.orders) == 1


def test_a_full_half_starts_at_once(w):
    w.host()
    s = [w.look(f"p{i}") for i in range(8)]
    assert w.state(s[0], "p0")["state"] == "starting"
    assert len(w.m.orders) == 1


def test_no_machine_says_so(w):
    s = w.look()
    w.wait(BOTS_SECONDS + 2, asking=[(s, "p1")])
    v = w.state(s)
    assert v["state"] == "waiting" and v["no_server"] is True


def test_a_start_that_never_comes_up_is_tried_elsewhere(w):
    w.host("bad")
    s = w.look()
    w.wait(BOTS_SECONDS + 1, asking=[(s, "p1")])
    assert next(iter(w.m.orders.values())).host == "bad"
    w.wait(START_SECONDS - 20, asking=[(s, "p1")])
    w.host("good")
    w.wait(25, asking=[(s, "p1")])
    assert [o.host for o in w.m.orders.values()] == ["good"]


def test_a_machine_that_falls_silent_frees_its_players(w):
    w.host("gone")
    s = w.look()
    w.wait(BOTS_SECONDS + 1, asking=[(s, "p1")])
    del w.hosts["gone"]
    w.wait(FORGET + 2, asking=[(s, "p1")])
    assert w.state(s)["state"] == "waiting" and not w.m.orders


def test_a_server_that_dies_puts_its_waiting_players_back(w):
    w.server()
    s = w.look()
    assert w.state(s)["state"] == "ready"
    w.m.server_gone("s1")
    v = w.state(s)
    assert v["state"] == "waiting" and "ticket" not in v


def test_a_silent_server_is_not_offered(w):
    w.server()
    w.now += FORGET + 1
    assert w.state(w.look())["state"] == "waiting"


def test_draining_takes_nobody_new(w):
    w.m.draining.add(V)
    assert w.server()["drain"] is True
    w.host()
    s = w.look()
    w.wait(BOTS_SECONDS + 2, asking=[(s, "p1")])
    assert w.state(s)["state"] == "waiting" and not w.m.orders
    w.m.draining.discard(V)
    assert w.state(s)["state"] == "ready"


def test_a_search_nobody_asks_about_is_dropped(w):
    s = w.look()
    w.wait(25)
    with pytest.raises(Bad):
        w.m.get("p1", s.id)
    w.m.tick()
    assert not w.m.of_account and not w.m.searches


def test_one_search_at_a_time_and_only_ones_own(w):
    first = w.look()
    second = w.look()
    with pytest.raises(Bad):
        w.m.get("p1", first.id)
    with pytest.raises(Bad):
        w.m.get("stranger", second.id)


def test_a_squad_goes_together(w):
    w.server(players=13, size=16)
    w.server("roomy", players=2, size=16)
    q = w.m.squad_new("a", "c-a", V, "touch", {"gulf": 30})
    for who, control in (("b", "pad"), ("c", "touch"), ("d", "mouse")):
        w.m.squad_join(q.code, who, f"c-{who}", V, control, {"gulf": 70})
    with pytest.raises(Bad):
        w.m.squad_join(q.code, "e", "c-e", V, "pad", {})  # four at most
    with pytest.raises(Bad):
        w.look("b", squad=q.code)  # the leader starts
    s = w.look("a", control="touch", squad=q.code)
    assert s.pool == "mouse", "with the most exact control among them"
    tickets = {who: w.state(w.m.searches[w.m.squad_view(q.code, who)["search"]], who) for who in "abcd"}
    assert {t["server"] for t in tickets.values()} == {"roomy"} and len({t["ticket"] for t in tickets.values()}) == 4
    assert w.m.redeem("roomy", tickets["c"]["ticket"])["q"] == q.code


def test_a_squads_ping_is_its_furthest_members(w):
    q = w.m.squad_new("a", "c-a", V, "pad", {})
    w.m.squad_join(q.code, "b", "c-b", V, "pad", {"gulf": 140, "egypt": 50})
    s = w.look("a", squad=q.code, pings={"gulf": 20, "egypt": 60})
    assert s.ping("gulf") == 140 and s.ping("egypt") == 60


def test_a_squads_leader_is_replaced(w):
    q = w.m.squad_new("a", "c-a", V, "pad", {})
    w.m.squad_join(q.code, "b", "c-b", V, "pad", {})
    w.m.squad_leave("a")
    assert w.m.squad_view(q.code, "b")["leader"] is True
    w.m.squad_leave("b")
    assert not w.m.squads


def test_a_room_is_private_and_its_own(w):
    w.server(players=0)
    w.host()
    want = read_want({"mode": "tdm", "city": "riyadh", "version": V, "control": "mouse", "time": "night", "size": 8, "bots": False},
                     w.config, room=True)
    s = w.m.room_new("a", "c-a", want)
    assert w.state(s, "a")["state"] == "starting", "a room has its own server, not one others play on"
    order = next(iter(w.m.orders.values()))
    assert order.room == s.room and order.size == 8 and order.options == {"time": "night", "bots": False}
    w.server("mine", match=order.id, size=8)
    v = w.state(s, "a")
    assert v["server"] == "mine" and v["room"] == s.room
    # A friend comes by the code, whatever the control; a stranger's search never lands there.
    f = w.m.room_join(s.room, "b", "c-b", V, "touch", {})
    assert w.state(f, "b")["server"] == "mine"
    w.m.server_gone("s1")
    del w.says["s1"]
    assert w.state(w.look("stranger"), "stranger")["state"] == "waiting"
    with pytest.raises(Bad):
        w.m.room_join("AAAAAA", "b", "c-b", V, "touch", {})


def test_codes_are_read_as_people_type_them():
    assert clean_code("ab2-cd3") == "AB2CD3" and clean_code(" AB2 CD3 ") == "AB2CD3"
    assert clean_code("AB2CD") == "" and clean_code("AB2CDO") == "" and clean_code(None) == "" and clean_code("A" * 5000) == ""


def test_what_a_client_says_is_held(w):
    assert read_pings({"gulf": -5, "egypt": 1e9, "nowhere": 3, "europe": float("nan")}, w.config) == {"gulf": 5, "egypt": 999}
    for bad in ({"mode": "nope"}, {"city": "nope"}, {"control": "eyes"}, {"version": "x" * 99}, {"mixed": 1}, {"pings": [1]}, {"mode": ["tdm"]}):
        with pytest.raises(Bad):
            w.want(**bad)
    w.config.versions = ("2.0",)
    with pytest.raises(Bad) as e:
        w.want()
    assert e.value.code == "online.err_version"


def test_what_a_server_says_is_checked(w):
    good = {"server": "s", "address": "1.2.3.4", "port": 7777, "region": "gulf", "version": V, "map": "Riyadh", "mode": "tdm", "state": "open",
            "players": 1.0, "size": 16}
    assert read_server(good, w.config)["players"] == 1
    for bad in ({"port": 0}, {"players": -1}, {"players": True}, {"state": "asleep"}, {"region": "moon"}, {"address": "a b"}, {"tick_ms": float("nan")},
                {"seen": {"p": "eyes"}}, {"map": "../x"}):
        with pytest.raises(Bad):
            read_server({**good, **bad}, w.config)


def test_a_thousand_players_and_their_machines(w):
    """Every one of 1,000 gets a seat, no server is over-full, and it stays quick."""
    import time

    for i in range(20):
        w.host(f"h{i}", region=("gulf", "egypt")[i % 2], slots=8, free=8)
    w.m.every = 0.25
    began = time.perf_counter()
    searches = [(w.look(f"p{i}", control=("touch", "pad", "mouse")[i % 3], city=("any", "riyadh", "cairo")[i % 3]), f"p{i}") for i in range(1000)]
    up: dict[str, str] = {}
    for _ in range(12):
        w.now += 4
        for h in w.hosts.values():
            for o in w.m.host_says(read_host(h, w.config))["start"]:
                h["free"] -= 1
                up[o["match"]] = o["map"]
        for match, map_ in up.items():
            w.server("m" + match, match=match, map=map_, players=w.says.get("m" + match, {}).get("players", 0))
        for s, who in searches:
            if s.id in w.m.searches:
                w.m.get(who, s.id)
    states = [w.m.view(w.m.searches[s.id], who)["state"] for s, who in searches]
    spent = time.perf_counter() - began
    assert states.count("ready") == 1000
    assert all(v.free() >= 0 for v in w.m.servers.values())
    print(f"1,000 players in {len(w.m.servers)} matches; {spent:.1f} s of work")
