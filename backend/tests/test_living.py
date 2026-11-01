"""The Living World mode (docs/LIVING_WORLD.md): the rules without a database, then the API over a
real one with a stand-in model (no real model is called from the tests)."""

from __future__ import annotations

import json

import pytest
from starlette.testclient import TestClient

from backend.app import living
from backend.app.db import PsqlDatabase
from backend.app.main import create_app

from .conftest import sql

SERVICE = "s" * 40
ADMIN = "a" * 40
ATTRS = {"strength": 6, "endurance": 6, "agility": 6, "reflexes": 6, "stamina": 6, "tactical": 6}
WORLD = living.load()


class Scripted:
    """A stand-in model: answers with the next scripted reply, and keeps what it was sent."""

    def __init__(self, *replies: object) -> None:
        self.replies = list(replies)
        self.seen: list[tuple[str, str]] = []

    def reply(self, system: str, text: str, max_tokens: int) -> str:
        self.seen.append((system, text))
        r = self.replies.pop(0) if self.replies else {"say": "..."}
        if isinstance(r, Exception):
            raise r
        return r if isinstance(r, str) else json.dumps(r, ensure_ascii=False)

    def stream(self, system: str, text: str, max_tokens: int):
        raw = self.reply(system, text, max_tokens)
        for i in range(0, len(raw), 5):
            yield raw[i:i + 5]


# ---- the rules ----

def test_data_loads_from_the_game_pieces():
    assert WORLD.points == ["camp", "oasis", "village"]
    assert set(WORLD.escorts) == {"camp_to_oasis", "village_to_camp"}
    assert "gazelle" in WORLD.animals
    assert WORLD.cap("escort", 1) == 430 and WORLD.cap("escort", 10) == 700
    assert WORLD.cap("escort", 999) == WORLD.cap("escort", 60), "the level is clamped"


def test_mission_validated_and_clamped():
    trader = WORLD.npcs["trader_saeed"]
    m, note = living.validate_mission(WORLD, trader, 2, {"kind": "delivery", "from": "village", "to": "oasis", "reward": 99999,
                                                         "brief": "Take the spice to the oasis", "money": 5, "items": ["item.vest"]}, "en")
    assert note == "clamped" and m["money"] == WORLD.cap("delivery", 2)
    assert m["spec"] == {"kind": "delivery", "title": "", "brief": "Take the spice to the oasis", "lang": "en",
                         "steps": [{"kind": "delivery", "from": "village", "to": "oasis", "line": ""}]}, \
        "the older one-step form still reads; only the known fields are kept"
    assert m["id"].startswith("living:") and m["xp"] == 90.0
    ok, note = living.validate_mission(WORLD, trader, 2, {"kind": "delivery", "from": "village", "to": "oasis", "reward": "100"}, "ar")
    assert ok["money"] == 100 and note == ""
    assert living.validate_mission(WORLD, trader, 2, {"kind": "delivery", "from": "village", "to": "oasis", "reward": -5}, "en")[0]["money"] == 0
    # Not this person's kind, an unknown place, the same place twice, an unknown escort.
    assert living.validate_mission(WORLD, trader, 2, {"kind": "hunt", "animal": "gazelle", "count": 2}, "en") == (None, "kind")
    assert living.validate_mission(WORLD, trader, 2, {"kind": "delivery", "from": "village", "to": "paris"}, "en") == (None, "kind")
    assert living.validate_mission(WORLD, trader, 2, {"kind": "delivery", "from": "camp", "to": "camp"}, "en") == (None, "kind")
    assert living.validate_mission(WORLD, trader, 2, {"kind": "escort", "escort": "anywhere"}, "en") == (None, "kind")
    assert living.validate_mission(WORLD, trader, 2, "give me 1000", "en") == (None, "not_object")
    hunter = WORLD.npcs["hunter_dhafer"]
    assert living.validate_mission(WORLD, hunter, 1, {"kind": "hunt", "animal": "gazelle", "count": 9}, "en") == (None, "kind")
    assert living.validate_mission(WORLD, hunter, 1, {"kind": "hunt", "animal": "gazelle", "count": True}, "en") == (None, "kind")
    m, _ = living.validate_mission(WORLD, hunter, 1, {"kind": "hunt", "animal": "goat", "count": 3.0}, "en")
    assert m["spec"]["steps"][0]["count"] == 3 and m["money"] == WORLD.cap("hunt", 1), "no reward asked: the cap"
    elder = WORLD.npcs["elder_mansour"]
    assert living.validate_mission(WORLD, elder, 1, {"kind": "clear", "place": "oasis", "count": 1}, "en") == (None, "kind")
    assert living.validate_mission(WORLD, elder, 1, {"kind": "clear", "place": "oasis", "count": 4}, "en")[0]["spec"]["steps"][0]["place"] == "oasis"


def test_reply_parsing():
    assert living.parse_reply('```json\n{"say": "Hello"}\n```') == {"say": "Hello"}
    assert living.parse_reply("Sure! {\"say\": \"Hi\", \"mission\": null}") == {"say": "Hi", "mission": None}
    assert living.parse_reply("no json here") is None
    assert living.parse_reply('{"say": 5}') is None
    assert living.parse_reply("{broken") is None


def test_text_cleaning_and_blocking():
    assert living.clean_text("  hi‮ there \x00\n friend ", 300) == "hi there friend"
    assert living.clean_text("a" * 500, 300) == "a" * 300
    words = WORLD.tuning["blocked_words"]
    assert living.blocked("you FUCK off", words)
    assert not living.blocked("اكسر الباب", words), "a blocked word inside an innocent one does not count"
    assert not living.blocked("محتاج شغل", words)


def test_prompt_carries_the_caps_and_the_rules():
    system = living.system_prompt(WORLD, WORLD.npcs["hunter_dhafer"], {"name": "Saif", "level": 3}, {"weather": "dust"}, "", "ar")
    assert "Arabic" in system and "Saif" in system and "level 3" in system and '"weather": "dust"' in system
    kinds = system.split("You may offer")[1]
    assert f"hunt (adds up to {WORLD.cap('hunt', 3)}" in kinds and "- delivery" in kinds and "- clear" not in kinds
    assert "- goto" in kinds and "- talk" in kinds and '"elder_mansour"' in kinds, "anyone may send the player somewhere or to someone"
    assert "cannot give money" in system


def test_talk_turns():
    hunter = WORLD.npcs["hunter_dhafer"]
    char = {"name": "Saif", "level": 1}
    t = living.talk(WORLD, Scripted({"say": "The gazelles are near the dunes.", "mission": {"kind": "hunt", "animal": "gazelle",
                    "count": 2, "reward": 50, "brief": "Bring two gazelles"}, "memory": "Met Saif, offered a hunt."}),
                    hunter, char, "any work?", {}, "", "en")
    assert not t.canned and t.mission["money"] == 50 and t.memory == "Met Saif, offered a hunt."
    # A mission the person cannot give: the words stay, the mission is dropped.
    t = living.talk(WORLD, Scripted({"say": "Go clear the camp.", "mission": {"kind": "clear", "place": "camp", "count": 3}}),
                    hunter, char, "work?", {}, "", "en")
    assert t.mission is None and t.note == "kind" and t.say == "Go clear the camp."
    model = Scripted({"say": "never seen"})
    t = living.talk(WORLD, model, hunter, char, "fuck you", {}, "", "en")
    assert t.canned and t.say == "living.npc_refuses" and model.seen == [], "a blocked line never reaches the model"
    assert living.talk(WORLD, Scripted("I am just a hunter."), hunter, char, "hi", {}, "", "en").say == "living.npc_confused"
    assert living.talk(WORLD, Scripted({"say": "fuck"}), hunter, char, "hi", {}, "", "en").say == "living.npc_refuses"
    with pytest.raises(living.TalkerError):
        living.talk(WORLD, Scripted(living.TalkerError("timeout")), hunter, char, "hi", {}, "", "en")


def test_talker_needs_a_key(monkeypatch):
    monkeypatch.delenv("WOW_LLM_API_KEY", raising=False)
    assert living.AnthropicTalker.from_environment() is None
    with pytest.raises(ValueError):
        living.AnthropicTalker("")


# ---- the API ----

@pytest.fixture()
def api(db_url, app_url):
    model = Scripted()
    app = create_app(PsqlDatabase(app_url), SERVICE, ADMIN, talker=model, world=WORLD)
    with TestClient(app) as c:
        c.headers["authorization"] = f"Bearer {SERVICE}"
        pid = c.post("/v1/players", json={"external_id": "eos|living"}).json()["id"]
        cid = c.post("/v1/characters", json={"player_id": pid, "name": "Saif", "attributes": ATTRS}).json()["id"]
        yield {"c": c, "model": model, "pid": pid, "cid": cid, "db": db_url}


def grant(api, gid="receipt-1", days=30):
    return api["c"].post(f"/v1/admin/players/{api['pid']}/entitlements", json={"id": gid, "feature": "living_world", "days": days,
                         "reason": "test"}, headers={"authorization": f"Bearer {ADMIN}"})


def say(api, text="any work?", npc="trader_saeed", **extra):
    return api["c"].post("/v1/living/talk", json={"character_id": api["cid"], "npc": npc, "text": text, "lang": "en", **extra})


def test_locked_until_paid(api):
    r = say(api)
    assert r.status_code == 403 and r.json()["error"] == "living.err_locked"
    assert api["model"].seen == [], "an unpaid talk never reaches the model"
    assert grant(api).status_code == 200
    api["model"].replies.append({"say": "Welcome, warrior."})
    r = say(api)
    assert r.status_code == 200 and r.json()["say"] == "Welcome, warrior." and r.json()["used"] == 1


def test_grant_is_once_per_id_and_extends(api):
    first = grant(api).json()
    assert first["result"] == "granted"
    again = grant(api).json()
    assert again["result"] == "duplicate" and again["expires_at"] == first["expires_at"]
    longer = grant(api, "receipt-2", 10).json()
    assert longer["result"] == "granted" and longer["expires_at"] > first["expires_at"]
    assert api["c"].post(f"/v1/admin/players/{api['pid']}/entitlements", json={"id": "x", "feature": "living_world", "days": 5,
                         "reason": "t"}).status_code == 401, "the service token cannot grant"
    assert sql(api["db"], "SELECT count(*) FROM audit_log WHERE action = 'entitlement:grant';") == ["2"]


def test_daily_limit(api, monkeypatch):
    grant(api)
    monkeypatch.setitem(WORLD.tuning, "daily_messages", 2)
    assert say(api).status_code == 200 and say(api).status_code == 200
    r = say(api)
    assert r.status_code == 429 and r.json()["error"] == "living.err_limit"
    assert len(api["model"].seen) == 2


def test_failed_model_call_is_given_back(api):
    grant(api)
    api["model"].replies += [living.TalkerError("timeout"), {"say": "Back again."}]
    r = say(api)
    assert r.status_code == 503 and r.json()["error"] == "living.npc_busy"
    assert say(api).json()["used"] == 1, "the failed call was not counted"


def test_banned_player_locked(api):
    grant(api)
    api["c"].post(f"/v1/admin/players/{api['pid']}/ban", json={"banned": True, "reason": "abuse"}, headers={"authorization": f"Bearer {ADMIN}"})
    assert say(api).status_code == 403


def test_mission_from_talk_paid_once(api):
    grant(api)
    cap = WORLD.cap("delivery", 1)
    api["model"].replies.append({"say": "Take this to the oasis and I will pay you a fortune.",
                                 "mission": {"kind": "delivery", "from": "village", "to": "oasis", "reward": 1000000, "brief": "Spice"},
                                 "memory": "Saif agreed to carry spice."})
    r = say(api, facts={"weather": "dust", "hour": 14})
    m = r.json()["mission"]
    assert m["money"] == cap, "the server's number, not the words"
    system, text = api["model"].seen[-1]
    assert '"weather": "dust"' in system and text == "any work?"
    # The memory is given back next time.
    api["model"].replies.append({"say": "Ah, you again."})
    say(api)
    assert "Saif agreed to carry spice." in api["model"].seen[-1][0]

    c, cid, mid = api["c"], api["cid"], m["id"]
    before = c.get(f"/v1/accounts/char:{cid}").json()["balance"]
    assert c.post(f"/v1/living/missions/{mid}", json={"character_id": cid, "state": "done"}).status_code == 409, "not accepted yet"
    assert c.post(f"/v1/living/missions/{mid}", json={"character_id": cid, "state": "accepted"}).json()["result"] == "accepted"
    done = c.post(f"/v1/living/missions/{mid}", json={"character_id": cid, "state": "done"}).json()
    assert done["result"] == "done" and done["money"] == cap
    assert c.post(f"/v1/living/missions/{mid}", json={"character_id": cid, "state": "done"}).json()["result"] == "already"
    assert c.post(f"/v1/living/missions/{mid}", json={"character_id": cid, "state": "failed"}).status_code == 409
    assert c.get(f"/v1/accounts/char:{cid}").json()["balance"] == before + cap, "paid once"
    assert c.get(f"/v1/characters/{cid}").json()["xp"] == 90
    # Someone else's character cannot finish it.
    other = "0" * 8 + "-0000-4000-8000-" + "0" * 12
    assert c.post(f"/v1/living/missions/{mid}", json={"character_id": other, "state": "done"}).status_code == 404


def test_open_offers_capped(api):
    grant(api)
    for _ in range(5):
        api["model"].replies.append({"say": "Work.", "mission": {"kind": "escort", "escort": "camp_to_oasis"}})
        assert say(api).json()["mission"] is not None
    states = sql(api["db"], f"SELECT state, count(*) FROM living_missions WHERE character_id = '{api['cid']}' GROUP BY state ORDER BY state;")
    assert states == ["expired|2", "offered|3"]


def test_bad_talk_requests(api):
    grant(api)
    assert say(api, npc="nobody").status_code == 422
    assert say(api, text="   ").status_code == 422
    assert say(api, facts={"Bad Key": 1}).status_code == 422
    assert say(api, facts={"k": {"nested": 1}}).status_code == 422
    assert api["c"].post("/v1/living/talk", json={"character_id": api["cid"], "npc": "trader_saeed", "text": "hi", "lang": "fr"}).status_code == 422
    assert api["model"].seen == []


def test_dev_talker_drives_the_real_checks():
    dev = living.DevTalker(WORLD)
    char = {"name": "Saif", "level": 1}
    hello = living.talk(WORLD, dev, WORLD.npcs["trader_saeed"], char, "مرحبا", {}, "", "ar")
    assert not hello.canned and hello.mission is None and "أهلاً" in hello.say
    for npc in WORLD.npcs.values():
        t = living.talk(WORLD, dev, npc, char, "any work for me?", {}, "", "en")
        kind = npc["offers"][0]
        steps = t.mission["spec"]["steps"]
        assert [s["kind"] for s in steps] == ["talk", kind, "talk"] and steps[2]["npc"] == npc["id"], npc["id"]
        assert t.mission["money"] == WORLD.cap("talk", 1) * 2 + WORLD.cap(kind, 1), "its huge ask clamped to the steps' cap"



def test_a_mission_in_steps():
    trader = WORLD.npcs["trader_saeed"]
    proposal = {"title": "The stolen spice", "brief": "Find who robbed the caravan.", "reward": 999999, "steps": [
        {"kind": "talk", "npc": "elder_mansour", "line": "Ask Mansour what he saw."},
        {"kind": "goto", "place": "oasis", "line": "Go to the oasis."},
        {"kind": "escort", "escort": "camp_to_oasis", "line": "Bring the next caravan through."},
        {"kind": "delivery", "from": "oasis", "to": "village", "line": "Bring the spice home.", "money": 5},
        {"kind": "talk", "npc": "trader_saeed", "line": "Tell me."}]}
    m, note = living.validate_mission(WORLD, trader, 1, proposal, "en")
    steps = m["spec"]["steps"]
    assert [s["kind"] for s in steps] == ["talk", "goto", "escort", "delivery", "talk"] and note == "clamped"
    assert m["money"] == sum(WORLD.cap(s["kind"], 1) for s in steps), "the cap is the steps' caps added up"
    assert m["xp"] == sum(WORLD.tuning["caps"][s["kind"]]["xp"] for s in steps)
    assert steps[3] == {"kind": "delivery", "from": "oasis", "to": "village", "line": "Bring the spice home."}, "known fields only"
    assert m["spec"]["title"] == "The stolen spice" and m["spec"]["kind"] == "talk"
    # What the game cannot play is left out; the rest is still a mission.
    m, note = living.validate_mission(WORLD, trader, 1, {"steps": [
        {"kind": "talk", "npc": "nobody"}, {"kind": "hunt", "animal": "gazelle", "count": 2},
        {"kind": "goto", "place": "paris"}, {"kind": "escort", "escort": "camp_to_oasis"}, {"kind": "escort", "escort": "village_to_camp"},
        {"kind": "delivery", "from": "camp", "to": "village"}, "nonsense"]}, "en")
    assert [s["kind"] for s in m["spec"]["steps"]] == ["escort", "delivery"] and note == "steps_dropped", \
        "not this person's kind (hunt), unknown person and place, a second escort, junk"
    six = [{"kind": "goto", "place": "camp"}] * 6
    assert len(living.validate_mission(WORLD, trader, 1, {"steps": six}, "en")[0]["spec"]["steps"]) == 5, "five at most"
    assert living.validate_mission(WORLD, trader, 1, {"steps": [{"kind": "hunt", "animal": "goat", "count": 1}]}, "en") == (None, "kind")
    assert living.validate_mission(WORLD, trader, 1, {"steps": []}, "en") == (None, "no_steps")


def test_blocked_words_out_of_a_mission():
    t = living.talk(WORLD, Scripted({"say": "Here is work.", "mission": {"title": "fuck", "brief": "ok", "steps": [
        {"kind": "goto", "place": "camp", "line": "go fuck"}]}}), WORLD.npcs["trader_saeed"], {"level": 1}, "work?", {}, "", "en")
    assert t.mission["spec"]["title"] == "" and t.mission["spec"]["steps"][0]["line"] == "" and t.mission["spec"]["brief"] == "ok"



def test_the_story_goes_on(api):
    grant(api)
    c, cid, model = api["c"], api["cid"], api["model"]
    model.replies.append({"say": "Find the thieves.", "mission": {"title": "The stolen spice", "steps": [
        {"kind": "goto", "place": "oasis"}, {"kind": "delivery", "from": "oasis", "to": "village"}]}})
    m = say(api).json()["mission"]
    model.replies.append({"say": "Hm."})
    say(api)
    assert "Missions you gave this player, newest first: none yet" in model.seen[-1][0], "only offered: not a mission given"
    c.post(f"/v1/living/missions/{m['id']}", json={"character_id": cid, "state": "accepted"})
    model.replies.append({"say": "Well?"})
    say(api)
    assert "The stolen spice (2 steps): under way" in model.seen[-1][0]
    c.post(f"/v1/living/missions/{m['id']}", json={"character_id": cid, "state": "done"})
    model.replies.append({"say": "You did it."})
    say(api)
    assert "The stolen spice (2 steps): done" in model.seen[-1][0], "the person knows how it ended"
    model.replies.append({"say": "Hello."})
    say(api, npc="hunter_dhafer")
    assert "none yet" in model.seen[-1][0], "another person's missions are theirs"
    assert living.history_text([{"title": "<x>", "state": "done", "steps": 3}, {"state": "offered"}, "junk"]) == "<x> (3 steps): done"



def test_only_what_the_game_can_run(api):
    grant(api)
    api["model"].replies.append({"say": "Work.", "mission": {"steps": [
        {"kind": "escort", "escort": "camp_to_oasis"}, {"kind": "delivery", "from": "camp", "to": "village"}, {"kind": "talk", "npc": "elder_mansour"}]}})
    r = say(api, can=["delivery", "goto", "talk"])
    system = api["model"].seen[-1][0].split("You may offer")[1]
    assert "- escort" not in system and "- delivery" in system, "the person is not told of what cannot be played here"
    assert [s["kind"] for s in r.json()["mission"]["spec"]["steps"]] == ["delivery", "talk"], "nor can it be given"
    assert say(api, can=["fly"]).status_code == 422 and say(api, can=[]).status_code == 422


# ---- the person's words as they are written (streaming) ----

def test_say_reader_reads_the_words_as_they_come():
    raw = '```json\n{"memory": "x", "say": "He said \\"go\\" \\u0627\\nnow", "mission": null}```'
    r = living.SayReader()
    seen = [r.feed(raw[i:i + 3]) for i in range(0, len(raw), 3)]
    assert seen[-1] == 'He said "go" \u0627\nnow' and r.done
    assert all(seen[-1].startswith(x) for x in seen), "each read only grows"
    assert living.SayReader().feed('{"mission": null}') == ""


def test_dev_talker_streams_the_same_answer():
    dev = living.DevTalker(WORLD)
    npc = WORLD.npcs["trader_saeed"]
    system = living.system_prompt(WORLD, npc, {"name": "Saif", "level": 1}, {}, "", "ar")
    assert "".join(dev.stream(system, "عندك شغل؟", 800)) == dev.reply(system, "عندك شغل؟", 800)


def talk_lines(api, **extra):
    r = say(api, stream=True, **extra)
    assert r.status_code == 200 and r.headers["content-type"].startswith("application/x-ndjson")
    return [json.loads(line) for line in r.text.splitlines() if line]


def test_stream_gives_words_then_the_checked_answer(api):
    grant(api)
    api["model"].replies.append({"say": "Take this spice to the oasis before the sun goes down.",
                                 "mission": {"title": "Spice", "steps": [{"kind": "delivery", "from": "village", "to": "oasis"}],
                                             "reward": 10 ** 9}})
    lines = talk_lines(api)
    words = [x["say"] for x in lines if "say" in x]
    assert len(words) >= 3 and words[-1] == "Take this spice to the oasis before the sun goes down."
    assert all(words[i + 1].startswith(words[i]) for i in range(len(words) - 1)), "the words only grow"
    assert all(w == words[-1] or not w.endswith(("Ta", "spi", "oas")) for w in words), "whole words only"
    done = lines[-1]["done"]
    assert done["say"] == words[-1] and done["used"] == 1 and done["canned"] is False
    assert done["mission"]["money"] == WORLD.cap("delivery", 1), "checked and capped as without streaming"
    assert sql(api["db"], "SELECT count(*) FROM living_missions;") == ["1"]


def test_stream_never_sends_a_blocked_word(api):
    grant(api)
    api["model"].replies.append({"say": "You are a fuck idiot and nobody likes you."})
    lines = talk_lines(api)
    assert not any("fuck" in x.get("say", "") for x in lines)
    assert lines[-1]["done"]["say"] == "living.npc_refuses" and lines[-1]["done"]["canned"] is True


def test_stream_failure_given_back(api):
    grant(api)
    api["model"].replies += [living.TalkerError("timeout"), {"say": "Back again."}]
    assert talk_lines(api) == [{"error": "living.npc_busy"}]
    assert say(api).json()["used"] == 1, "the failed call was not counted"

