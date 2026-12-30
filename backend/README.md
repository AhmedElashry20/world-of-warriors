# World of Warriors — backend

The service the dedicated game servers record lasting things in (PROJECT_NOTES.md section 5): players,
characters, the economy ledger, the audit log. Game clients never call that part; they talk to a game
server, which decides and records. A second listener, for the clients, does two things only: it says who
a player is and finds them a match ("Two doors" below).

| Path | What |
|---|---|
| `db/migrations/001_init.sql` | Schema (PostgreSQL 16) and `wow_apply_transaction()`, the ledger: unique transaction ids, all-or-nothing, no negatives, row locks in a fixed order, every attempt audited. Same rules as `unreal/Source/WorldOfWarriors/Rules/WowEconomy`. |
| `db/migrations/002_roles.sql` | The `wow_app` role: reads everything, opens empty accounts, saves characters; money and items change only through the ledger function; the audit log is append-only. |
| `db/migrations/003_xp_events.sql` … `013_training_operation.sql` | Experience events (3); Life mode's items (4), shop accounts (5), purchase checks (6), one game server per character (7, claims), stalls that buy and the shops' purses (8), a character's state between servers (9), story missions done (10), skills trained and the day's practice (11), free points spent (12), Tactics trained by operations (13). |
| `db/migrate.py` | Applies the migrations in order, each once, each in one transaction (`schema_migrations`). |
| `app/main.py` | The HTTP API, version 1 (Starlette). Bearer tokens (service, admin) compared in constant time, a rate limit, a 64 KB body limit, strict input checks. |
| `app/db.py` | Database adapters: `PsqlDatabase` (the psql client, variables only, no SQL built from values) and `PsycopgDatabase` (production, pooled). |
| `app/rules.py` | Name and attribute rules, the same as the game's. |
| `app/front.py` | The clients' door: accounts and finding a match ("Two doors"). |
| `app/identity.py`, `app/signing.py`, `app/web.py` | The providers' signed sign-ins; our own passes and tickets; what both doors share (bodies, limits, addresses). |
| `app/match.py`, `app/match_config.json` | The matchmaker, in memory, and what can be asked of it (regions, cities, modes). |
| `app/serve.py` | Runs the two doors together. |
| `ops/local.py` | The whole backend on one developer's machine, for tests. |
| `ops/supervisor.py`, `ops/echo.py` | A game machine's keeper of matches, and what the game measures its way there with. |
| `ops/backup.py` | Backup, its check, and the restore. |
| `Dockerfile`, `ops/Dockerfile` | The two images: the backend, and a game machine. |
| `SECURITY.md`, `.env.example` | What could be done to us and the test for each; every setting, without values. |
| `tests/` | pytest over a throwaway PostgreSQL cluster (started and removed by the tests). |

## API (v1)

| Method and path | Who | What |
|---|---|---|
| `GET /v1/health` | anyone | `{"ok": true}` when the database answers |
| `POST /v1/players` `{external_id}` | service | find or create the player for an identity-service id |
| `POST /v1/characters` `{player_id, name, attributes}` | service | create a character (rules checked) and its account `char:<id>` |
| `GET /v1/characters/{id}` | service | read |
| `PUT /v1/characters/{id}` `{version, free_points, attributes}` | service | spend free points (attributes only go up, by exactly the points spent: else 422 `bad_points`); 409 `stale_version` if someone saved first. Level, xp and skills are never saved here (a `skills` field is ignored: skills only grow by training events) |
| `POST /v1/characters/{id}/xp` `{id, xp, reason}` | service | experience, once per event id (`wow_add_xp`): levels up by the game's rules (round(100 × level^1.5) per level, one point each, level 60 at most); 200 `applied` / `duplicate`, 404 unknown character, 422 malformed or an id already used for another character |
| `POST /v1/characters/{id}/skill` `{id, activity, intensity, day, gains}` | service | a skill training, once per event id (`wow_add_skill`): each gain 0–5 added to its skill (held to 100; only the skills the activity trains, `training_activities`; an id already used for another character: 422), the activity's practice kept for its latest day (read back as `practice` with the character); 200 `applied` / `duplicate`, 404 unknown character, 422 malformed |
| `POST /v1/characters/{id}/points` `{id, attribute}` | service | one free point into an attribute, once per event id (`wow_spend_point`, no version needed): 200 `applied` / `duplicate`; 409 `no_points` / `at_cap` (20); 404 unknown character; 422 malformed or an id used for another character |
| `POST /v1/economy/transactions` | service | one ledger transaction; 200 `applied` / `duplicate`, 409 refused by the state (`insufficient_money`, ...), 422 malformed |
| `GET /v1/accounts/{id}` | service | balance and items |
| `POST /v1/characters/{id}/session` `{server, ttl}` | service | claim the character for a game server (or renew): 200 `claimed` (with `previous`, the last holder), 409 `held` by another server |
| `POST /v1/characters/{id}/session/release` `{server}` | service | release the claim (it lapses now; the row is kept as the last holder) |
| `GET /v1/characters/{id}/life` | service | a Life character's state between servers (`state` text, `version`; version 0: none yet) |
| `PUT /v1/characters/{id}/life` `{server, version, state}` | service | save it, only by the claim's holder, over the version read: 200 `saved`, 409 `stale` / `not_holder`, 422 malformed |
| `GET /v1/characters/{id}/story` | service | the story missions done |
| `POST /v1/characters/{id}/story` `{mission}` | service | a mission won, once (200 `done` / `already`) |
| `POST /v1/admin/players/{id}/ban` `{banned, reason}` | admin | ban / unban, with a reason, in the audit log |

## Two doors

The backend is one program with two listeners:

| Listener | Who may reach it | What it serves |
|---|---|---|
| **Service API** (`backend.app.main`, port 8080) | our game servers only: a private network or this machine | everything under "API (v1)" above, plus the match routes marked *service* below |
| **Client API** (`backend.app.front`, port 8081) | the game on anybody's device, behind HTTPS | the account and match routes marked *client* below, nothing else |

A client's word is never taken for anything that matters: it cannot name a player, a character or a
server to anyone. It proves who it is to the client API, is given a server and a signed ticket, and
shows the ticket to that server; the server asks the service API who the ticket is for.

Every reply that is not a success is `{"error": "<code>"}`; the codes are string-table keys where a
player sees them (`online.err_*`). Times are whole seconds, ids are lower-case UUIDs.

### Accounts (client)

No form, no name, no e-mail, no birthday, no password. The device makes a secret (32 random bytes,
base64url, 43 characters), keeps it in its own secure storage, and shows it to sign in. The backend
keeps only the secret's hash.

| Method and path | Body | Answer |
|---|---|---|
| `POST /v1/auth/device` | `{secret, platform, lang}` | 200 (or 201 the first time) `{token, expires_in, account}`: finds the device's account, or makes one with a soldier of its own (a number for a name). The same secret twice is the same account, so a lost reply is asked again. `platform`: `mac` `windows` `ios` `android` `ps5` `xbox` |
| `POST /v1/auth/nonce` | `{}` | `{nonce, expires_in}`: put its SHA-256 (hex) in an Apple or Google sign-in as the `nonce` |
| `POST /v1/auth/identity` | `{provider, token, nonce, secret, platform}` | sign in on a new device with an identity already tied; the device's secret is added to that account. 404 `online.err_not_linked` when no account has it |
| `POST /v1/auth/move` | `{code, secret, platform, replace}` | the code from the old device: this device's secret now opens that account. 409 `online.err_device_in_use` when this device already has an account of its own and `replace` is not `true` (the game asks the player first: that account is then erased if nothing else opens it) |
| `GET /v1/account` | | `{id, created, guest, links, devices, characters, age}` |
| `GET /v1/account/data` | | everything kept about the player, as JSON (their right to a copy) |
| `POST /v1/account/links` | `{provider, token, nonce}` | tie `epic` `apple` `google` `psn` or `xbox`. 409 `online.err_link_taken` when another account has it |
| `POST /v1/account/links/{provider}/remove` | `{}` | untie; 409 `online.err_last_key` when nothing else would open the account |
| `POST /v1/account/move-code` | `{}` | `{code, expires_in}`: ten characters, once, ten minutes |
| `POST /v1/account/age` | `{band}` | `child` (under 13), `teen` (13 to 17) or `adult`; asked once, only before voice or chat; until then the player counts as a child: no voice, no chat, no purchases |
| `POST /v1/account/characters/{id}/name` | `{name}` | rename one's soldier (the game's name rules; once in 30 days after the first) |
| `POST /v1/account/delete` | `{confirm: "delete"}` | the account and its data, erased now |

All but the `auth` ones carry `Authorization: Bearer <token>` (one hour; then `auth/device` again).

### Finding a match (client)

| Method and path | Body | Answer |
|---|---|---|
| `GET /v1/match/options` | | `{version_ok, regions: [{id, host, port}], modes: [{id, size}], cities: [id]}` with `?version=<the game's version>`. Ping each region's `host:port` (UDP: up to 64 bytes come back as they were) |
| `POST /v1/match/search` | `{mode, city, version, control, pings: {region: ms}, squad, mixed}` | `{search, state, waited, players, poll_after}`. `city` may be `any`; `control` is `touch` `pad` or `mouse`; `mixed: true` plays with every kind of control |
| `GET /v1/match/search/{search}` | | `state` `waiting`, `starting` (a server is being made ready), `ready` (`{address, port, ticket, expires_in, city, mode, server}`: connect now) or `gone` |
| `POST /v1/match/search/{search}/cancel` | `{}` | |
| `POST /v1/match/squads` / `.../squads/{code}/join` / `.../squads/{code}/leave`, `GET .../squads/{code}` | `{version, control}` | a squad of up to four by a six-character code; its leader searches with `squad`, the others read the squad: `search` is there when the leader has started, and each asks for it themselves (each gets a ticket of their own) |
| `POST /v1/match/rooms` | `{mode, city, version, control, pings, time, size, bots}` | a room of one's own: `{room, state, ...}` as a search |
| `POST /v1/match/rooms/{code}/join` | `{version, control}` | as a search |

The game connects with the ticket in the join URL: `open <address>:<port>?ticket=<ticket>`.

### A game server's side (service)

| Method and path | Body | Answer |
|---|---|---|
| `POST /v1/match/servers` | `{server, address, port, region, version, map, mode, state, players, bots, size, match, tick_ms}` every 5 s | `{ttl, drain}`. `state`: `starting`, `open` (takes players) or `draining`. Silent for 15 s: forgotten. `drain: true`: take nobody new, end after this match |
| `POST /v1/match/servers/{server}/gone` | `{}` | closing now |
| `POST /v1/match/tickets/redeem` | `{server, ticket}` | once per ticket: 200 `{player, character, name, squad, room, control, age}`; 403 `online.err_ticket` (not ours, not for this server, late, or used before), 403 `online.err_banned`. Then the player is let in and `character` is loaded as before |
| `POST /v1/match/hosts` | `{host, address, region, versions, slots, free, cpu, memory}` every 5 s | the supervisor's (`ops/supervisor.py`): `{start: [{match, mode, map, city, version, size, options}], drain}` |

`PreLoginAsync` is where the server redeems (nobody is let in before the answer); a server without
`WOW_BACKEND_URL` lets anyone in as before (a local match). `match` is the order the supervisor started the
process for (`-WowMatch=<id>`), empty for a server that stands on its own.

### In the Unreal client

| File | What |
|---|---|
| `Source/WorldOfWarriors/Online/WowAccountSubsystem.{h,cpp}` | The device's account: its secret (made once, kept in the user's settings folder, readable by them only), signing in, the pass, the account's page actions (links, move code, age, name, copy, delete). `SignIn(Done)`, `HasPass()`, and `Call(Verb, Path, Body, Done)` for every other request to the client API (it adds the pass, signs in again when it has run out, and gives the error's code): the match search and the squads go through it. `WOW_FRONT_URL` (development) or `Online/FrontUrl` in `DefaultGame.ini` says where the client API is; empty: the online part is off. |
| `Source/WorldOfWarriors/Game/WowServerLink.{h,cpp}` | The game server's side: its word every five seconds, taking tickets before anybody is let in (`AWowGameMode::PreLoginAsync`), draining, its metrics. |
| Finding a match on the client (search, squads, rooms, joining) and its screens | the "online" work, on top of `UWowAccountSubsystem::Call` |

## Run the tests

Needs PostgreSQL 16's server programs (`initdb`, `pg_ctl`) and `psql`, Python 3.11+, and the
requirements. The tests make their own cluster in a temporary folder on port 55433.

```
pip install -r backend/requirements.txt
python3 -m pytest backend/tests -q
```

The way from a device's first sign-in to a match on a real server and its experience in the database is
`unreal/Tools/online_test.sh` (it needs the Unreal editor target built): with servers that stand ready,
or with `MACHINE=1` through `ops/supervisor.py`, which starts them.

## Run it

On a developer's machine, everything at once, with fresh secrets and a database in a folder:

```
python -m backend.ops.local /tmp/wow-local            # prints "ready"; the settings are in /tmp/wow-local/local.env
```

On a server, every setting from the environment (`.env.example` has them all):

```
python3 backend/db/migrate.py "postgresql://<owner>@<host>/wow"      # as the database owner, before each new version starts
python3 -m backend.app.serve                                         # both doors; or the image: backend/Dockerfile
```

- The service's door (8080) is on the private network with the game machines, the clients' (8081) behind an
  HTTPS proxy, whose address goes in `WOW_TRUSTED_PROXIES`.
- **One process, not several:** the matchmaker's searches, squads and rooms are in its memory. After a
  restart the servers and machines are known again within five seconds, and a player who was searching is
  asked to search again; accounts, tickets already used and everything earned are in the database. One
  process answers for far more players than the first years need (`test_a_thousand_players_and_their_machines`).
- `uvicorn backend.app.main:app` still runs the service's door by itself, without the matchmaker.

### A game machine

```
python3 -m backend.ops.supervisor --builds /srv/wow/builds --slots 8 --echo 7700 --metrics 127.0.0.1:9400
```

or the image, `backend/ops/Dockerfile`. `unreal/Tools/build_server.sh` puts a version of the game into the
builds folder. To the outside: UDP 7700 and one UDP port for each slot from 7800; nothing else.

**A new version, with nobody thrown out:**

1. Put the new build beside the old one: `builds/<new version>/`. The machine offers both.
2. Let players have the new game. Each is sent to a server of their own version.
3. When few are left on the old one, put an empty file `retired` in its folder: no new match starts on it.
4. When its last match has ended, delete the folder.

To stop a machine: SIGTERM. It takes no new match, lets those being played end (16 minutes at most) and
stops. To empty one from afar: `POST /v1/admin/match/drain {"name": "<machine, server, version or region>", "on": true}`.

### How much one machine carries

@@CARRIES@@
## Backups

```
python3 backend/ops/backup.py dump    "postgresql://<owner>@<host>/wow" /var/backups/wow --keep-days 14   # daily
python3 backend/ops/backup.py verify  /var/backups/wow/wow-<newest>.dump "postgresql://<owner>@<host>/wow_scratch"  # weekly
python3 backend/ops/backup.py restore /var/backups/wow/wow-<newest>.dump "postgresql://<owner>@<new host>/wow"      # the day it is needed
```

- `dump` writes a compressed `pg_dump`, its SHA-256 and the row counts at that moment, and removes dumps older than 14 days (never the newest).
- Copy the folder off the database host (object storage with versioning).
- `verify` checks the checksum, restores into an emptied scratch database and compares the row counts.
- `restore` goes into a new, empty database and nowhere else, makes the two roles if they are missing, and brings back every right with the rows. Then set the roles' passwords and start the backend.
- Done once from end to end on 2026-12-29: a backend with 40 players, a backup, a new PostgreSQL 16.16 server with nothing on it, the restore (0.14 s), and the same devices signed in to the same accounts, names, levels and experience.
- Also tested: the restored ledger still refuses a replayed transaction, a damaged file is caught, pruning keeps the newest.

## Not done yet

- Real servers: nothing is rented or open to the internet, so HTTPS, the private network, the daily backup's
  schedule and its copy off the host are written here and not set up.
- The Linux server: `unreal/Tools/build_server.sh` needs the engine's source, which the owner downloads
  (it is accepting Epic's licence). Until then a "server" is the editor's program with `-server`.
- The images were not built: there is no container program on the machine this was written on. What they
  hold was run from a folder with the same files.
- Epic, PlayStation and Xbox sign-in with a real token: it needs the owner's product at Epic Online
  Services. The names of the token's parts (`iss`, `act.eat`) are from Epic's published
  form; check them against the first real one.
- Redis: not needed yet (PROJECT_NOTES.md: only if needed).
