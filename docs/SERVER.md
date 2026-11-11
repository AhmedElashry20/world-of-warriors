# The game's servers

One machine runs one server process for each map and mode in `data/online/servers.json`, each on its own UDP port
(7801-7851 now). The game joins the one for the chosen map and mode, or the same mode on another map; with no `host`
set in that file, or no answer, the match is played on the device with bots.

## Build

    godot --headless --path . --export-release "Linux Server" builds/server/world_of_warriors_server.x86_64

Gives the program and its `.pck` beside it. Copy both, with `tools/server/run_servers.sh` and
`data/online/servers.json`, to the server (e.g. `/opt/world-of-warriors/`).

## Run

    sh run_servers.sh servers.json        # all of them, each started again if it stops
    ./world_of_warriors_server.x86_64 --headless -- --wow-server --wow-map=riyadh --wow-match=op --wow-port=7801

As a service: `tools/server/world-of-warriors.service` (systemd). Logs: `logs/<map>_<match>.log`.
The script is plain `sh` (no Python): `servers.json` keeps one server per line for it. Tried 2026-11-10 in a
Debian container: two servers listening (7801, 7811); the Riyadh one killed (exit 137) was started again 5 s later
and listened again, the other untouched.

## Deploy (from the Mac)

    sh tools/server/deploy.sh user@host --dry-run    # what it will do
    sh tools/server/deploy.sh user@host              # copy, install the service, start, show "listening"

    sh tools/server/set_host.sh <server's IP or name>   # into data/online/servers.json, checked; then new builds

The account needs sudo. It makes a user `wow`, puts everything in `/opt/world-of-warriors`, opens the UDP ports
with ufw when ufw is there, and (re)starts `world-of-warriors.service`. Then the host's address goes in
`data/online/servers.json` ("host") and a new build of the game goes out.

## The machine

- Linux x86_64. Each process uses about one CPU core: 100 players took about 20 ms of each 16.7 ms tick on this
  2015 Mac (a current server CPU is about twice as fast); nine processes: 8 cores or more.
- Memory: a process held 176-213 MB in a Linux container (Riyadh, an operation): nine, about 2.5 GB; 4 GB or more.
- The UDP ports in `servers.json` open in the firewall.
- When it is known, its address goes in `data/online/servers.json` ("host"), and a new build of the game goes out.

## The export preset (export_presets.cfg is kept out of git: it holds the signing settings)

    [preset.2]  name="Linux Server"  platform="Linux"  dedicated_server=false  custom_features="dedicated"
    include_filter="localization/*.translation, data/maps/*.json, data/story/*.json, data/online/*.json, data/world/*.json"
    exclude_filter="tests/*, tools/*, docs/*, reference/*, builds/*, *_2k.jpg, *_2k.png, *_2k.hdr, *.mp4, *.ogv"
    export_path="builds/server/world_of_warriors_server.x86_64"   binary_format/embed_pck=false

The phone presets' include_filter needs `data/online/*.json` too (the server list).
