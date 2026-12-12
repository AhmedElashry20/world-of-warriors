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

## Oracle Cloud (or any fresh Linux machine), on the machine itself

The server pack alone, no export template, so it works on ARM (Ampere) machines too:

    godot --headless --path . --export-pack "Linux Server" builds/server/world_of_warriors_server.pck

(About 78 MB: the Linux Server preset leaves out every picture, sound, font and video, which a server
never loads; tried 2026-12-12, nine servers loaded with no script error and a client joined.) Then on the
machine:

    curl -fsSL https://raw.githubusercontent.com/AhmedElashry20/world-of-warriors/main/tools/server/oracle_setup.sh -o setup.sh
    sudo bash setup.sh <the .pck's path on the machine, or an https link to it>

It installs Godot's own runtime for the CPU, opens the UDP ports in the machine's firewall (iptables or
firewalld), and runs the servers as `world-of-warriors.service`. In the Oracle console the subnet's
Security List needs an ingress rule too: source 0.0.0.0/0, UDP, ports 7801-7851. Under 4 GB of memory
only the first two servers run.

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
    include_filter="localization/*.translation, data/maps/*.json, data/maps_grow/*.json, data/story/*.json, data/online/*.json, data/world/*.json"
    exclude_filter="tests/*, tools/*, docs/*, reference/*, builds/*, unity/*, unreal/*, refs/*, backend/*, *.jpg, *.jpeg, *.png, *.webp, *.hdr, *.exr, *.wav, *.ogg, *.mp3, *.mp4, *.ogv, *.ttf, *.otf"
    export_path="builds/server/world_of_warriors_server.x86_64"   binary_format/embed_pck=false

The phone presets' include_filter needs `data/online/*.json` too (the server list).
