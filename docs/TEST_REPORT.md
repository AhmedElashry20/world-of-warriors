# Test report

Commands (from the repository root; `godot` is `/Applications/Godot.app/Contents/MacOS/Godot`):

```
godot --headless --path . --script res://tests/run_tests.gd       # unit
godot --headless --path . --script res://tests/run_net_tests.gd   # server + 2 clients over ENet
godot --headless --path . --script res://tests/run_bot_tests.gd   # server + bot + client
```

## 2026-10-22 (commit 8b07a55)

| Suite | Result |
|---|---|
| Unit | `67 tests, 0 failed assertions` |
| Network | `27 checks, 0 failed`, `NET TEST PASS` |
| Bots | `6 checks, 0 failed`, `BOT TEST PASS` (6 of 6 runs after the open-ground fix) |

Visual checks run with screenshots: town views (`tools/town_showcase.gd`), range views
(`tools/range_showcase.gd`), a scripted fight (`tools/fight_showcase.gd`), dress
(`tools/dress_preview.gd`), ragdolls (`tools/ragdoll_preview.gd`), touch controls
(`--wow-touch`).

Not verified: anything on a phone (no build yet), two real players on two machines (only two
windows on this Mac), memory use.
