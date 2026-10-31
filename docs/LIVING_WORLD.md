# Living World (العالم الحي): talk to people, get missions built for you

A **paid** game mode (decision of 2026-10-31, `docs/DECISIONS.md`). The player talks freely, typed
for now and voice later, to people in the Life-mode world. A language model on the **server** gives
each person a voice, a memory and a view of the world, and can propose a mission built from what was
said. The server decides everything that matters: whether the mission is possible, where it happens,
what it pays. The model only writes words and fills in a proposal form.

Status: the **backend prototype** exists (schema 15, `backend/app/living.py`, the `/v1/living/*`
routes, tests with a stand-in model). There is no in-game talk window yet, in either Godot or Unreal,
and a real model has not been called from here: the cloud session has no API key and no route to the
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

## In the game (Unreal, 2026-10-31; not compiled yet)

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

## What is not done

1. The Unreal code has not been compiled (no Unreal here). Its first build on the Mac is the test. An independent review found compile errors and logic mistakes, all fixed before the commit.
2. No talk window in the Godot test bed: the test bed has no backend connection.
3. A real model call has not been made from here. The owner needs `WOW_LLM_API_KEY` in the server's environment, never in the client.
4. Voice (speech to text and text to speech, Arabic) is a later step.
5. Store purchases and receipt checks: a blocker until the stores are set up.
6. A retried talk request is counted again. Its reply is not cached by request id yet.
7. There is no button to give up a running mission; it fails at its deadline.
