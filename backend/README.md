# World of Warriors — backend

The service the dedicated game servers record lasting things in (PROJECT_NOTES.md section 5): players,
characters, the economy ledger, the audit log. Game clients never call it; they talk to a game
server, which decides and records.

| Path | What |
|---|---|
| `db/migrations/001_init.sql` | Schema (PostgreSQL 16) and `wow_apply_transaction()`, the ledger: unique transaction ids, all-or-nothing, no negatives, row locks in a fixed order, every attempt audited. Same rules as `unreal/Source/WorldOfWarriors/Rules/WowEconomy`. |
| `db/migrations/002_roles.sql` | The `wow_app` role: reads everything, opens empty accounts, saves characters; money and items change only through the ledger function; the audit log is append-only. |
| `db/migrations/003_xp_events.sql` … `013_training_operation.sql` | Experience events (3); Life mode's items (4), shop accounts (5), purchase checks (6), one game server per character (7, claims), stalls that buy and the shops' purses (8), a character's state between servers (9), story missions done (10), skills trained and the day's practice (11), free points spent (12), Tactics trained by operations (13). |
| `db/migrate.py` | Applies the migrations in order, each once, each in one transaction (`schema_migrations`). |
| `app/main.py` | The HTTP API, version 1 (Starlette). Bearer tokens (service, admin) compared in constant time, a rate limit, a 64 KB body limit, strict input checks. |
| `app/db.py` | Database adapters: `PsqlDatabase` (the psql client, variables only, no SQL built from values) and `PsycopgDatabase` (production, pooled). |
| `app/rules.py` | Name and attribute rules, the same as the game's. |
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

## Run the tests

Needs PostgreSQL 16's server programs (`initdb`, `pg_ctl`) and `psql`, Python 3.11+, and the
requirements. The tests make their own cluster in a temporary folder on port 55433.

```
pip install -r backend/requirements.txt
python3 -m pytest backend/tests -q
```

## Run it

```
python3 backend/db/migrate.py "postgresql://<owner>@<host>/wow"      # as the database owner
export WOW_DATABASE_URL="postgresql://wow_app@<host>/wow"            # password via PGPASSWORD / secret manager
export WOW_SERVICE_TOKEN=...   WOW_ADMIN_TOKEN=...                   # 32+ characters each, from the secret manager
uvicorn backend.app.main:app --host 0.0.0.0 --port 8080              # behind HTTPS termination
```

## Backups

```
python3 backend/ops/backup.py dump   "postgresql://<owner>@<host>/wow" /var/backups/wow --keep-days 14   # daily
python3 backend/ops/backup.py verify /var/backups/wow/wow-<newest>.dump "postgresql://<owner>@<host>/wow_scratch"  # weekly
```

- `dump` writes a compressed `pg_dump`, its SHA-256 and the row counts at that moment, and removes dumps older than 14 days (never the newest).
- Copy the folder off the database host (object storage with versioning).
- `verify` checks the checksum, restores into an emptied scratch database and compares the row counts.
- After restoring onto a new server, run `psql -f backend/db/migrations/002_roles.sql` there: dumps carry no roles or grants.
- Tested: a dump of a database with money, stock and history restores with every row, and the restored ledger still refuses a replayed transaction. A damaged file is caught. Pruning keeps the newest.

## Not done yet

- Scheduling the backups on the real host (cron or a systemd timer) and the off-host copy: that needs the server.
- Signing in players through the identity service (Epic Online Services or equivalent): the game
  server verifies the player's token and passes the identity id here.
- Redis: not needed yet (PROJECT_NOTES.md: only if needed).
