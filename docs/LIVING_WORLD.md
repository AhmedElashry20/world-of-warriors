# Living World (العالم الحي): talk to people, get missions built for you

A **paid** game mode (decision of 2026-10-31, `docs/DECISIONS.md`). The player talks freely, typed
for now and voice later, to people in the Life-mode world. A language model on the **server** gives
each person a voice, a memory and a view of the world, and can propose a mission built from what was
said. The server decides everything that matters: whether the mission is possible, where it happens,
what it pays. The model only writes words and fills in a proposal form.

Status: the **backend prototype** exists (schema 15, `backend/app/living.py`, the `/v1/living/*`
routes, tests with a stand-in model). The Godot test bed plays it end to end in its Life world (see
"Trying it in Godot"); the Unreal client code is written but not compiled. A real model has not been called from here: the cloud session has no API key and no route to the
provider. See "What is not done" below.

## What the player gets

- **Free speech with people:** a trader, a tribal elder, a militia officer, a hunter. Each one has a
  persona, a home place and a way of speaking (data: `data/living/npcs.json`), answers in the
  player's language (Arabic or English), and stays in character.
- **The person remembers:** a short memory per character and person (what was said, what was promised,
  missions done or failed), kept on the server and given back to the model next time.
- **The person knows the world:** time of day, weather, the player's level and standing, recent
  events the game server passes in (a sandstorm yesterday, a caravan raided).
- **Missions from conversation:** "I need work", "the men who robbed the caravan..." The model may answer
  with a mission proposal. The server checks it, fixes the reward, and offers it as a mission card.
  The player accepts or not.

## The rule: the model writes, the server decides

The proposal is a form with only these mission kinds, which are pieces the game already runs:

| kind | built from | the model chooses | the server checks |
| --- | --- | --- | --- |
| `delivery` | `data/life/jobs.json` job points | from, to | both are known job points, and they differ |
| `escort` | `data/life/escorts.json` | which escort | it is a known escort |
| `hunt` | `data/life/animals.json` | animal, count | a known animal; count 1 to the cap |
| `clear` | the job points | place, raiders | a known place; raiders between the minimum and the cap |

The model sees the caps (tuning: `data/living/tuning.json`). The server still:

1. Refuses a kind this person does not offer, or an unknown place, route or animal (no mission;
   the words still go back).
2. **Clamps** the reward to the cap for that kind and level. The cap is base pay plus a share per
   level. The mission card shows the server's number, whatever the words said.
3. Gives a mission id (`living:<uuid>`). The reward is paid once, on `done`, through the ledger
   (`wow_apply_transaction`, the same id) together with the experience (`wow_add_xp`, the same
   id). A second `done` changes nothing (rule 4).
4. Never lets the model give money, items or experience directly. There is no such field, and
   anything outside the form is dropped.

## Paid, with a daily limit

- **Entitlement:** `living_world` per player, with an expiry date. It is granted by an id that is
  used once (a store receipt id later; today an admin grant, audited). A second grant with the same
  id changes nothing. Each new grant extends the expiry from the later of now and the current expiry.
- **Daily limit:** even paying players get N messages per character per day (tuning: `daily_messages`).
  It caps the model cost per player. The count is taken atomically in the database before the model
  is called; a refused call costs nothing.
- A banned player, or one with no live entitlement, is refused with `living.err_locked`. Over the
  limit, the refusal is `living.err_limit`.
- Prices and store integration (App Store, Google Play, Steam or Epic) are not decided. The receipt
  checks need those stores' server APIs, which is a blocker until the stores are set up.

## Safety

- The player's text is cut to `max_input_chars`, control characters are stripped, and the text
  goes to the model as the player's line, never as instructions. The system prompt tells the model
  it is a character in a fictional game, never gives money or items, and only proposes missions in
  the form.
- A blocked-words list (tuning) is checked on what the player says and on what the person replies.
  A match means a canned in-character line (`living.npc_refuses`) instead.
- The reply is cut to `max_reply_chars`. Text that is not the expected JSON becomes `living.npc_confused`.
- No real people, brands or real-world violence targets: the personas are fictional, and the
  prompt says so.
- Every talk is counted, and every mission offer, finish and entitlement grant is in the audit
  log. The player's raw text is not stored, only the short memory the model wrote.

## Cost and speed

- Default model: a small, fast one (`WOW_LLM_MODEL`, default `claude-haiku-5-5`), with a short
  `max_tokens` (tuning). A reply takes about 1 to 2 s, which is fine for talking. Talking is never
  allowed in combat; the game server only sends a talk request when the player is beside the person
  and not fighting.
- The model is called with a timeout (`WOW_LLM_TIMEOUT`, default 20 s). If it fails, the player gets
  `living.npc_busy` and the message is not counted. The count is given back on a failed call.

## Pieces

- `backend/db/migrations/015_living_world.sql`: the tables `entitlements`, `entitlement_grants`,
  `living_usage`, `living_missions` and `living_memory`, and the functions `wow_grant_entitlement`,
  `wow_living_spend`, `wow_living_refund`, `wow_living_offer`, `wow_living_finish`,
  `wow_living_memory` and `wow_living_remember`.
- `backend/app/living.py`: loads the data, builds the prompt, parses and validates the proposal,
  and holds the model client (`AnthropicTalker`, standard library HTTPS, key from `WOW_LLM_API_KEY`).
- Routes (service token, called by game servers):
  - `POST /v1/living/talk`
  - `POST /v1/living/missions/{id}`, with `accepted`, `done` or `failed`
- Admin route:
  - `POST /v1/admin/players/{pid}/entitlements`
- `data/living/npcs.json`, `data/living/tuning.json`; strings `living.*` in `localization/strings.csv`.

## Voices (2026-10-31)

The owner chose real cloud voices: a natural Arabic voice, different for each person.

- **Typing by voice:** the device's own dictation, free, with Arabic, into the talk window: Win+H on Windows, the microphone key on a phone's keyboard. Nothing to build for it.
- **The person speaks:** the backend has their line spoken by a text-to-speech service once and keeps the recording. The same line in the same voice is never paid for twice. The services are set in the environment:
  - `WOW_TTS_PROVIDER` = `google` (Cloud Text-to-Speech) or `elevenlabs`;
  - `WOW_TTS_KEY`;
  - `WOW_TTS_TIMEOUT`.

  Without them the people only write.
- **The voices** are data: `data/living/npcs.json` `voices`.
- **The game's own lines** (2026-11-23: the story's radio lines and briefings, the soldiers' shouts) use the same service and key once, ahead of time: `python3 -I tools/audio/bake_voice.py` (`--list` to see them: 48 lines, 1653 characters, under 5 cents at Chirp 3 HD's price), each speaker's voice in `data/voice/voices.json`, then import them into the project.
  - Google: per language, for example `ar-XA-Chirp3-HD-Charon` / `en-US-Chirp3-HD-Charon` (Saeed), `-Iapetus` (Mansour), `-Fenrir` (Dhafer). Google lists 30 Arabic Chirp 3 HD voices.
  - ElevenLabs: a voice id from the owner's voice library, empty until chosen. It has Saudi, Egyptian and Gulf voices, the most natural, and the dearest.
- **The path:**
  1. The talk reply carries a line id.
  2. The game server asks `GET /v1/living/voice/{id}`. The first time, the backend has it spoken at 16 kHz and packs it as IMA ADPCM, a quarter of 16-bit PCM (`backend/app/adpcm.py`, stream "WVA1").
  3. The game server sends it to the player alone, one part of 1,536 bytes a tick. An RPC's array may hold 2,048, and a burst would fill the reliable buffer.
  4. The player's machine puts the parts in order (`Wow::Voice::Gather`), decodes them (`Wow::Voice::Decode`, tested against a file the backend made), and plays the line at the person, fading like any near sound.
- **Privacy:** only the person's words go to the voice service, never the player's.
- **Cost** at Google's Chirp 3 HD price ($30 a million characters, the first million a month free): a reply is about 150 characters, so 60 lines a day by one player is at most about 9,000 characters, about 27 cents. Repeated lines are free.
- **What the owner does:**
  1. make an account with Google Cloud (enable Text-to-Speech, make an API key restricted to it) or with ElevenLabs (choose a voice per person and put its id in `npcs.json`);
  2. put the key in the server's environment, never in the game;
  3. run `python3 backend/db/migrate.py` (schema 16).

  Making accounts and entering keys is the owner's to do.

## Missions in steps (2026-10-31)

A mission a person offers is a small story of **1 to 5 steps**, each with a line of the story, built from the game's pieces. Example: ask Mansour what he saw → go to the oasis → clear the raiders there → bring the spice back to the village → tell Saeed.

- **Step kinds:**
  - `delivery`, `escort`, `hunt`, `clear`: only those the person offers;
  - `goto`: a job point, F there;
  - `talk`: a person, Use at them.
- **The person sent to:** they know who sent the player and why (`player_sent_by`, `why_sent`, given to the model with the player's next line to them).
- **The backend** (`validate_mission`):
  - keeps only known fields;
  - leaves out a step it cannot play, as well as an escort past the first and steps past `max_steps` (5);
  - the reward cap is the kept steps' caps added up (`caps.goto`, `caps.talk` are small), and the experience likewise.
  - The older one-step form still reads.
- **The game server** (`Wow::Living::Run`, tested):
  - plays the steps in order;
  - the deadline is their in-game hours added up (`LivingStepHours` for goto and talk);
  - a step whose job point, post or person is not in the level gives the mission up at once, nothing paid;
  - the steps are saved between servers (`living_steps`).
- **The HUD:**
  - the mission line shows the step, for example «(2/5)»;
  - the marker points at the job point, the post or the person;
  - the offered card shows the title, the brief, each step with its line, and the reward.

## The story goes on, and giving a mission up (2026-10-31)

- **The story goes on:** each person is told the last three missions they gave this player (title, number of steps, under way, done or failed; `living_history`). So a story can go on from one the player finished (what came of it, who was behind it). A failed one may be held against the player. While one of theirs is under way, they do not offer another.
- **Giving a mission up:** a button on the character sheet (Tab), shown only while there is a mission. The first press asks again; a second within 4 s gives it up. Nothing is paid, and the backend is told `failed`.
- **A talk request is never sent twice by the game server** (it is not queued). A line the player says again is a new line and counts as one.
, 2026-10-31; not compiled yet)

- **The person:** `AWowLivingNpc` (World/WowLivingNpc.*), placed in a Life level with `Npc` (the backend id) and `Home` (a job point). Use (F) near them opens the talk window.
- **The talk window** (UI/WowHUD.cpp `MakeTalk`):
  - the person's name and the last lines;
  - "..." while waiting;
  - the mission offered with **Take it / No thanks**;
  - a line to type (Enter sends, Escape closes);
  - a note that the mode is paid.
- **The server** (`AWowLifeGameMode::LivingSay`) checks the rules' `Wow::Living::CanTalk`:
  - near the person (3 m);
  - not in a fight (10 s since firing or being hurt);
  - not too fast (2 s between lines);
  - a saved character, not a guest.

  It cuts the line (`ClampLine`, 300 characters) and sends it with facts: the place, the hour, the weather, and the player's current mission. The answer goes back to the player.
- **The mission** (`Wow::Living::Run`, tested) is played with the game's own pieces, one at a time, with a deadline in in-game hours:
  - **delivery:** take the parcel at one job point and hand it over at another (F at the point);
  - **hunt:** so many of an animal (a kill now names its hunter);
  - **clear:** raiders spawned at a place hold it, and the player brings them down there;
  - **escort:** the player starts that caravan at its post and brings it in. The caravan's own pay comes on top of the person's reward.
- **Saved between servers** with the character (`LifeSave` key `living`).
- **On the HUD:** a line with the mission's step and the hours left, and a marker to the job point or post.
- **Paid by the backend:** the server queues `accepted`, `done` or `failed` through the outbox, in order. The backend pays `done` once, by the mission's id.
- **Trying without a model:** set `WOW_LIVING_DEV=1` on the backend with no `WOW_LLM_API_KEY`. A stand-in greets the player and offers each person's first kind of job when asked for work. Everything after it (checks, caps, payment) is the real path. Never use it in production.

## Trying it in Godot (2026-10-31)

- One command on the Mac: `sh tools/living_try.sh` (its own PostgreSQL, the backend with the stand-in model unless `WOW_LLM_API_KEY` is set, then the game). In Life mode, walk to Saeed in the village, E, and type.
- **The people:** Saeed (village), Mansour (oasis), Dhafer (camp) are the test bed's Rocketbox avatars (`SoldierModel`, unarmed) in their dress: Saeed a brown bisht over a thobe with a ghutra, Mansour a black bisht over a white thobe, Dhafer a shemagh. They turn to the player and move their hands while talking. Picture: `tools/living_people_shot.gd`.
- **Voices:** when the backend has `WOW_TTS_PROVIDER` and `WOW_TTS_KEY`, each answer carries a line id; the game fetches `/v1/living/voice/{id}`, decodes the WVA1 stream (`core/living/living_voice.gd`, tested against the same fixture as the Unreal rules) and plays it from the person (a 3D sound). With no voice service the people only write.
- **The steps the test bed plays:** delivery, goto and talk (walking to the place, E at the person). Escort, hunt and clear need the Unreal client.

## The words as they are written (2026-10-31)

- **Why:** a person's answer took the whole model call (one to a few seconds) before anything showed. Now the words start showing while the model is still writing. The idea came from the owner (a post on Firebase AI Logic's streaming). Calling the model from the client, as that product does, is not used: the server must stay the one that checks missions and pays.
- **Backend:** `/v1/living/talk` with `"stream": true` answers in NDJSON lines:
  - `{"say": words so far}` as often as whole new words come;
  - then `{"done": ...}`: the same answer as without streaming, the one that counts;
  - or `{"error": "living.npc_busy"}`, with the count given back.
- **How the words are read:** `living.SayReader` reads the `say` field out of the model's JSON as it arrives (escapes included). `living.talk_stream` gives out only whole words, cut at the reply's length, and only while they pass the blocked-word check; after a failure nothing more goes out. `living.finish` checks the whole answer exactly as before (mission, caps, memory).
- **Model:** `AnthropicTalker.stream` reads the Messages API's server-sent events. `DevTalker` streams its fixed answer in small pieces.
- **Godot:**
  - `LivingLink.talk_stream` reads the stream with `HTTPClient`, piece by piece (`HTTPRequest` waits for the whole body);
  - the talk window shows the words live (`LivingTalkPanel.set_live`), then the checked answer as its line.
- **Tests:**
  - `test_say_reader_reads_the_words_as_they_come`;
  - `test_dev_talker_streams_the_same_answer`;
  - `test_stream_gives_words_then_the_checked_answer`;
  - `test_stream_never_sends_a_blocked_word`;
  - `test_stream_failure_given_back`;
  - the Godot end to end now talks streamed: `"streamed":3,"streamed_last":"عندي شغل لك."`.
- **Unreal:** not yet. Its client still asks without `stream` and gets the whole answer, as before.

## What is not done

1. The Unreal code has not been compiled (no Unreal here). Its first build on the Mac is the test. An independent review found compile errors and logic mistakes, all fixed before the commit.
2. The Godot test bed's voice playback has not been heard: the decoder is tested, the service is not reachable here.
3. A real model call has not been made from here. The owner needs `WOW_LLM_API_KEY` in the server's environment, never in the client.
4. The voices have not been heard yet: no service key here. The services' answers are read as documented (Google's WAV header; ElevenLabs' raw 16-bit PCM, with a WAV header also understood).
5. Store purchases and receipt checks: a blocker until the stores are set up.
