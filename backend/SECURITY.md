# What could be done to us, and what stops it

The online part of the game: the clients' door, the game servers' door, the game servers and their
machines (README.md, "Two doors"). Each line names the test that tries it. Tests are in `tests/`, run by
`python -m pytest backend/tests -q`; "online test" is `unreal/Tools/online_test.sh`, which plays with two
real game servers.

The rule everything stands on: **a player's device only asks.** It never says who it is by an id, what it
did, what it earned or where it hit; the game server decides that, and only a game server can write it down.

## A player's account

| What somebody tries | What stops it | Tried by |
|---|---|---|
| Sign in as somebody else by their id | No request takes an id for who is asking. The device shows its secret (32 random bytes) and gets a pass signed by us, for an hour | `test_a_pass_is_needed_and_only_ours` |
| Make a pass, or change one | HMAC-SHA256 over kind, time and content; the key is 32 characters at least, or nothing starts | `test_a_pass_is_needed_and_only_ours`, `test_the_keys_must_be_long` |
| Read the database (a stolen backup) and sign in as the players | Only the secrets' SHA-256 are kept, and the secrets are random, not words | `test_the_secret_is_not_kept` |
| Guess a move code | Ten characters, for ten minutes, once; ten tries from an address, then about one a minute | `test_move_codes_are_not_guessed`, `test_a_code_runs_out_and_a_new_one_ends_the_last` |
| Use a move code twice, or two devices at once | The code is spent in one statement in the database | `test_moved_to_another_device_by_a_code_used_once` |
| Show a sign-in token that is forged, for another game, out of date, or signed by a method of their choosing | Signature by the provider's own published key; we choose RS256; audience, issuer and time are checked | `test_a_bad_token`, `test_the_algorithm_is_ours_to_choose` |
| Take a real token off the wire and use it again | Each is taken once; Apple's and Google's also carry a one-time number of ours | `test_a_providers_token_is_taken_once`, `test_a_nonce_ties_a_token_to_this_sign_in` |
| Tie one sign-in to many accounts | One account each, held by the database | `test_a_sign_in_belongs_to_one_account` |
| Come back clean after a ban, by deleting the account and starting again | The device and the sign-ins of a banned account stay barred, as hashes, with nothing else of the player | `test_a_banned_player_does_not_come_back_clean` |
| Make accounts by the thousand | 40 at once from an address, then three a minute | `test_accounts_are_not_made_by_the_thousand` |

## A match

| What somebody tries | What stops it | Tried by |
|---|---|---|
| Connect to a game server without being sent there | Nobody is let in before the server has asked us about the ticket | online test (no ticket, a made-up one) |
| Make a ticket, or change its server, player or time | Signed by us; for one server, one player, one minute | `test_a_ticket_cannot_be_made_or_changed`, `test_a_ticket_is_for_its_server_and_its_minute` |
| Use a ticket twice, or give it away | Taken once, in the database, so also after the backend starts again | `test_a_ticket_used_is_used_even_after_a_restart`, online test |
| Send a result, experience or money of one's own | There is no such request on the clients' door, and its database role can touch no table | `test_a_result_cannot_be_forged_from_a_players_device`, `test_the_front_role_can_touch_no_table`, `test_the_game_servers_part_is_not_on_the_clients_door` |
| Record the same result twice | Every result has an id, applied once | `test_same_id_at_once_applies_once`, `test_xp_events_once_and_level_up` |
| Lie about the ping, the controls or the mode | Ping only orders the regions; unknown values are refused; the server's own word on the controls counts over the client's | `test_what_a_client_says_is_held`, `test_the_servers_word_on_controls_counts_over_the_clients` |
| Hold many places at once | One search for each account; a place nobody takes comes back | `test_one_search_at_a_time_and_only_ones_own`, `test_a_seat_nobody_took_comes_back` |
| Play the same soldier in two places | One server holds a soldier (`test_two_servers_claim_at_once`); on one server a second connection of the same soldier ends the first (`AWowGameMode::PostLogin`) | the first part only |
| Get into somebody's room | A code of six characters, given only by its owner; an account may try one every five seconds, out of nearly nine hundred million | `test_a_room_is_private_and_its_own`, `test_a_flood_of_searches_from_one_account` |

## The service itself

| What somebody tries | What stops it | Tried by |
|---|---|---|
| SQL in a name, a code, an id | Values are only ever parameters; the database's functions take typed ones | `test_text_is_never_sql_nor_a_crash` |
| Very long, broken or deeply nested JSON | 64 KB for a game server, 8 KB for a client, counted while it is read | `test_bodies_that_are_too_long_or_not_json` |
| A flood from one address, or one account | A bucket for each; IPv6 counts by /64; at most 100,000 are remembered | `test_a_flood_from_one_address_is_turned_away`, `test_a_flood_of_searches_from_one_account`, `test_the_limits_do_not_grow_without_end` |
| Pretend to be another address | `X-Forwarded-For` is read only from our own proxy | `test_an_address_is_not_taken_from_whoever_says_it` |
| Learn from the errors | A code and nothing else; the reason goes to our log | `test_what_goes_wrong_inside_is_not_told` |
| Send our echo's answers to somebody else (a reflected flood) | The answer is never longer than the question, 64 bytes at most, 40 in ten seconds to an address | `test_the_echo_gives_back_what_came_and_no_more` |
| Put a command into a match's options | Every word of an order is held to a form before it is on a command line; no shell | `test_orders_are_held_to_their_form` |
| Read players' addresses, names or tickets in the logs | No access log; the supervisor takes them out of the game server's | `test_logs_keep_no_personal_data` |
| Damage or lose the database | Daily backups with a checksum; a restore brings the rights back too | `test_backup.py` |

## Children, and what is kept

No name, e-mail, birthday, phone or address is asked for. The age is one of three bands, asked once, only
before voice or chat; until it is said the player counts as a child, for whom there is neither. The age
travels to the game server with the ticket, so a changed client gets nothing by it. A player can read all
that is kept (`GET /v1/account/data`) and erase it from inside the game (`POST /v1/account/delete`);
what stays is the ledger's rows under an id that leads to nobody. A backup still holds an erased account
until it is thrown away, after 14 days; after a restore, whoever erased their account since that backup has
it back, and must be erased again.

## What this does not stop

Said plainly, so nobody counts on it:

- **A really large flood** (gigabits). That is stopped before it reaches us: by the host's own protection,
  and by not telling the backend's address to anybody but the proxy in front of it. No test here can show it.
- **Slow connections held open** on the clients' door: at most 2,000 at once here; the HTTPS proxy in front
  must close the slow ones (`client_header_timeout`, `client_body_timeout` in nginx).
- **A game machine that is broken into.** It holds the service token, which may write results for anybody.
  So: nothing else runs on it, the service door is on a private network, and the token is changed (below).
  Everything it wrote is in the audit log.
- **Aim help and seeing through walls** on a player's own device. The server decides every hit and refuses
  impossible movement, but it cannot see a program that moves the mouse. That needs an anti-cheat service
  (Easy Anti-Cheat comes with Epic Online Services, free) and people who read reports.
- **A stolen phone, unlocked.** The device's secret is on it. The player's way out: sign in on another
  device with a tied account and remove the old one from it.
- **PlayStation and Xbox sign-in** are written against the published forms of the tokens and tested with
  tokens of our own making; no real one has been seen, since that needs their developer accounts.

## Secrets

From the environment only, never in the repository, a build, a log or a command line. `backend/.env.example`
has every name and no value. Make one with `python3 -c "import secrets; print(secrets.token_urlsafe(48))"`.

| Secret | If it gets out | Changing it |
|---|---|---|
| `WOW_SIGNING_KEY` | Anybody can be any player until it is changed | Put the new one there and the old one in `WOW_SIGNING_KEY_OLD`; an hour later take the old one out. If it was stolen, do not keep the old one: everybody signs in again by themselves, without noticing |
| `WOW_SERVICE_TOKEN` | Results, money and items can be written, if the service door can be reached | New value in the backend and on the game machines, then start both again |
| `WOW_ADMIN_TOKEN` | Players can be banned and the numbers read | New value in the backend |
| The database's passwords | Everything | `ALTER ROLE ... PASSWORD`, new value in the backend |
| The players' secrets | One account | Only on their device; we do not have them |

## Before it is opened to the world

- [ ] HTTPS in front of the clients' door, and the service door on a private network only (try both from outside).
- [ ] The database not reachable from outside; its two roles with passwords of their own.
- [ ] `WOW_TRUSTED_PROXIES` is the proxy's address and nothing wider.
- [ ] A backup restored on another machine, by `ops/backup.py restore`, by the person who will have to do it.
- [ ] `/metrics` of the supervisor and `/v1/admin/...` answered to nobody outside.
- [ ] A page with who we are and how to have one's data erased (the app stores ask for its address).
