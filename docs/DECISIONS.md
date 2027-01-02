# Decisions

Newest last. Each entry: date, decision, reason.

## 2026-10-18 — Godot 4 as the systems test bed, Unreal Engine 5 as the final client

Unreal Engine 5 cannot run usefully on the owner's Mac (GPU supports Metal 2 only; Vulkan/MoltenVK needs
Metal 3.2). The owner chose Godot 4 to start. Game rules live in engine-neutral classes under `core/` with
headless tests, so they can be ported to Unreal C++ and checked against the same numbers. Photoreal art
(MetaHuman, Lumen, Nanite), vehicles and realistic weapons wait for the Unreal client.

## 2026-10-18 — Compatibility (OpenGL) renderer

The Forward+ renderer crashes on this GPU (MoltenVK rejects `metal3.2`). `gl_compatibility` is used for
desktop and mobile. Lighting is tuned for it; it will be revisited on stronger hardware.

## 2026-10-18 — Browser prototype is the reference for rule numbers

`reference/world-of-warriors-prototype.html` and `PROJECT_NOTES.md` section 4 define the starting numbers. Earlier
Godot values (attributes 35–65, three skills, different needs and terrain rates) were chosen before these
documents arrived and are being aligned to section 4. All tunables stay in `data/balance.tres`.

## 2026-10-18 — No Git LFS yet

`git-lfs` is not installed on this machine (the Homebrew install hung). The repo has no large binaries
except the reference prototype; LFS will be set up before licensed art is added.

## 2026-10-18 — Rule alignment details

- **Skill XP for now comes from training.** The prototype awards XP from missions and combat, which do
  not exist here yet. Each training bout gives 4 XP so levelling can be tested; this will move to
  missions in Milestone D.
- **Daily practice soft limit kept.** On top of the spec's diminishing-returns formula, repeating one
  activity on the same in-game day gives less (anti-grind). It can be disabled with
  `daily_soft_limit` set very high.
- **Aging uses whole years** (the last birthday), so the body factor changes once a year.
- **Save schema v3.** Old 35–65 attributes scale as value / 50 × 6 (50 → 6), ranged → Marksmanship,
  defense → Tactics, Fitness starts at 50, earned levels become unspent attribute points.
- **Packed earth became "gravel track"** to match the spec's surface list.
- **Raw meat** always adds 25 fatigue and no longer costs health (spec: "eating raw adds fatigue").

## 2026-10-20 — Online range: server-authoritative movement from the first line

Phase 1 (an FPS player that moves and shoots in a small map) is built online-first in a new scene,
`scenes/range/`, separate from the single-player test world. The owner asked that the old survival
systems (needs, sleep, injury, saves) are **not** moved to the server in this phase; that is its own
phase once the network base is stable.

- Transport: Godot ENet high-level multiplayer. Dedicated (`--wow-server`, headless), listen host
  (`--wow-host`) or client (`--wow-join=IP`). Port 7777, 16 players, protocol version checked on join.
- Clients send only `NetInput` frames (move, look, buttons) with the last 3 repeated for loss. The
  server validates and clamps every frame, and spends at most one frame per tick per player
  (15 ticks may be banked after a stall), so extra frames cannot buy speed.
- Server simulates at 60 Hz and sends full snapshots at 30 Hz. The owning client predicts and
  replays unacknowledged inputs; other players are drawn 100 ms in the past, interpolated.
- Movement rules are shared pure functions (`core/net/fps_movement.gd`). Reconciliation must run
  inside a physics tick: `move_and_slide()` outside one uses the render delta and the replay drifts
  (seen as 0.1–3.4 m corrections before the fix, 0.000 m after).
- Players do not collide with each other yet (layer 2 is reserved for hit checks).
- Two windows on the same Mac are the agreed test setup.

## 2026-10-20 — Graphics default is Medium

Measured in the range with a host window (1280×720, vsync off) and a client window open on the
R9 M370X: Low ~300 fps, Medium ~180–207 fps (worst frame 8–10 ms, no frame over 18 ms),
High ~123–167 fps with rare spikes. Medium leaves about 3× the frame time needed for 60 fps, room for
weapons and effects. High: MSAA 2× + glow. Medium: shadows to 50 m. Low: no shadows, 75% 3D scale.

## 2026-10-20 — Git LFS on, first CC0 art in the range (step 1.5)

- git-lfs 3.8.0 installed from the official release (checksum verified) into `~/.local/bin`,
  enabled for this repo only (`git lfs install --local`). Tracked: jpg, png, hdr, exr, wav, ogg, glb.
- Range art: Poly Haven CC0 HDRI (Goegap) + two 2K PBR sets (ground, concrete). The sun light is
  aimed from the HDRI's measured sun position, so shadows match the sky picture.
- Frame rate after the change (host 1280×720 vsync off + client window): Low ~205 fps,
  Medium ~117 fps (worst 10.6 ms, 0 frames over 18 ms), High ~96 fps. Medium stays the default
  (about 2× the frame time needed for 60 fps).

## 2026-10-20 — Mixamo licence review (not used yet)

Reviewed before any use, as the owner asked. Adobe's own FAQ page (helpx.adobe.com/creative-cloud/
faq/mixamo-faq.html) refused automated access (HTTP 403), so the text below comes from copies of
that FAQ quoted on Adobe's community forum (2022) and a 2026 third-party guide. **The owner should
read the current Adobe terms once (https://www.adobe.com/legal/terms.html) before we import any
Mixamo file.**

What the FAQ says:
- Characters and animations are royalty free for personal, commercial and non-profit projects,
  explicitly including video games and DLC. Credit is welcome but not required.
- The one prohibition: **do not distribute the raw character or animation files** (no asset packs,
  no engine "blueprints" that ship the raw files, no asset-store sales).
- Files downloaded for a team may be used by all members of that project team, but not given to
  customers or non-team members.
- Mixamo content may not be used to train machine-learning models.
- Adobe keeps the rights to its content; we keep the rights to our game.
- Downloading needs an Adobe ID (the owner's account). The service is free but described in 2026 as
  unmaintained, so it could change or close.

Rules for this project if we use it:
1. Raw Mixamo FBX files never go into a public repository or a public download. If this repository
   is ever made public, raw Mixamo files stay out of it (separate private storage, imported only
   into builds).
2. Only animations baked into the shipped game build; no asset exports or mod kits with raw files.
3. Every Mixamo file is listed in `docs/ASSETS.md` with the date it was downloaded.
4. No use in any AI/ML training.

Sources: https://community.adobe.com/questions-696/mixamo-faq-licensing-royalties-ownership-eula-and-tos-589400 ,
https://app.cinevva.com/guides/free-character-animations-rigging

## 2026-10-20 — One rifle, server-decided hits (phase 1, step 2)

- One weapon only (automatic rifle, `data/weapons/rifle.tres`) until the owner approves the feel.
  Numbers: 25 damage (x2 headshot, 70% beyond 70 m), 750 rpm, 30 + 120 rounds, reload 2.1 s
  (2.6 s from empty), ADS 0.22 s. Range players have 100 HP (80 + 4 x Endurance 5).
- The weapon is part of the input-driven simulation (`core/net/weapon_sim.gd`), so the server and
  the predicting client step identical state. Spread uses a seed both know (peer, input seq, shot
  number), so predicted tracers land where the server's bullets go.
- Recoil is an aim offset computed on both sides (not a change to the player's look), so a modified
  client cannot remove it. Fired shots also kick the camera and the viewmodel (presentation only).
- Hits: the server rewinds other players to the tick the shooter was viewing (sent in each input,
  clamped to 0.5 s) and tests analytic hitboxes (`core/net/hitscan.gd`: head sphere + body
  capsule). It confirms hits to the shooter (hit marker) and broadcasts shot effects to others.
- Firing or aiming cancels sprint; no shots while sprinting, for 0.15 s after, or while reloading.
- No dynamic muzzle light: an OmniLight3D cost a ~145 ms stall on the first shot on this GPU
  (Compatibility renderer), also when warmed up or left on dimly. Flash sprite only for now.
- ENet peer timeout raised to 15–30 s: first launches can freeze for seconds while shaders compile,
  which dropped a client right after joining in 2 of ~6 two-window runs.
- Sounds are synthesised by our own script (no third-party audio) until licensed recordings exist.

## 2026-10-21 — Visual pass (owner priority): range, lighting

- New features are paused until the visuals are acceptable. The four fixes from the last review
  (fire-rate guard, capture-click shot, shader warm-up screen + muzzle light, real CC0 sounds) are
  queued, not started.
- Range: deterministic heightmap terrain (same on server and clients; prediction depends on it),
  Poly Haven CC0 props with simple collision (box, cylinder, convex hull, or exact mesh for the
  fort), plants and generated grass without collision.
- Imported Poly Haven textures must be set to VRAM compression with mipmaps: a headless import
  leaves them lossless without mipmaps (276 MB of textures; 100 MB after the fix).
- Lighting: AgX tonemapping, aerial-perspective fog with sun scatter and a low dust layer,
  a mild teal/amber grade, softer shadows with a closer first split.
- Weapon and FPS arms will come from Sketchfab (CC-BY) once the owner provides an API token; the
  soldiers from Microsoft Rocketbox (MIT, military avatars) with IK to hold the rifle.
- Frame-rate numbers on this Mac now vary a lot with background load: during the pass a model
  training script (~190% CPU), a Colima VM (~150% CPU) and Unreal's ZenDashboard were running and
  macOS reported CPU_Speed_Limit = 64. Solo host on Medium: 110–118 fps average, with occasional
  stalls of 30–80 ms that also appeared with parts of the scene removed.

## 2026-10-21 — The town and its people (owner: "build the cities and characters")

- Setting assumed until the owner sends reference images: a walled central-Arabian (Najdi-style)
  mud-brick town. Houses are generated in code (`scenes/maps/najdi_house.gd`): plastered walls on a
  stone footing, cornice, stepped crenellations, small framed windows, plank doors, rain spouts,
  outside stairs to some roofs. Poly Haven CC0 plaster, sandstone, planks, dirt and hessian
  textures; market goods are Poly Haven models.
- The town is built from a fixed seed so server and clients get identical collision (unit test
  `test_town_is_deterministic`). Geometry is batched per 40 m chunk and material (`MeshBatch`).
- Clients no longer pick the map: the server sends it in a welcome message after connecting, the
  client builds it, then says hello (protocol 3). `--wow-map=town` or "Host the town" in the menu.
- Townspeople are server-simulated (server authority) and sent at 10 Hz. They walk with steering
  (gradual speed changes, rounded corners, personal pace, separation from each other and players)
  and do things: shop at stalls, sit on benches, talk in pairs taking turns, look around, wait.
  Clips are Rocketbox mocap (MIT); each person keeps their own walk, idle and gesture clips and
  starts at a random phase so a crowd is not in step; walk rate is matched to ground speed (the
  clip's own travel speed is measured on load) so feet do not slide.
- Animation is stepped every frame within 20 m, every 2nd frame to 45 m, every 4th beyond.
  An earlier version stepped every 2nd–6th frame for everyone to save CPU; the owner saw the
  choppiness, so near people now animate every frame.
- Civilian clothing is Rocketbox casual wear (placeholder). Traditional dress (thobe, shemagh,
  abaya) needs new character assets; the owner's reference images will decide the look.

## 2026-10-21 — Setting: the Arab world; asset sources

- The owner confirmed the game is set in the Arab world. Towns, dress and props follow that.
- Free sources the owner pointed to: Poly Haven (already used, CC0) and ambientCG (CC0 textures
  and materials). Weapons and FPS arms: Sketchfab, CC-BY only, credited. Downloading from
  Sketchfab needs the owner's account (signed in) or API token; Claude does not create accounts
  or enter passwords.
- Chosen first: "Animated FPS hands (rifle animation pack)" by ccransh (CC-BY; arms by bumstrum,
  rifle by doomsentinel, all to be credited). "Heavy Assault Rifle" was rejected: it is a sci-fi
  design, not realistic.

## 2026-10-21 — Real rifle and first-person arms; credits file

- First-person and third-person rifle: "Adaptive Combat Rifle" (doomsentinel, CC-BY). Arms: "FP
  arms" (DJMaesen, CC-BY, 2024 version). Arms stay under the camera; two-bone IK and a grip
  modifier (`scenes/range/grip_pose.gd`) put the hands on the pistol grip and handguard.
- A licence check found that a popular CC-BY pack reused non-commercial arms; it was rejected.
  Rule kept: check upstream sources of derivative packs before use.
- `CREDITS.md` lists every downloaded asset (name, author, link, licence, our changes); the fetch
  scripts regenerate it after each download. It will feed the in-game credits screen.
- The Sketchfab API token lives in `~/.config/wow/sketchfab_token` (mode 600), never in the repo.

## 2026-10-21 — Traditional dress built in code over Rocketbox (owner: "continue as you see fit")

- No licence-clear rigged models of Gulf dress that share our skeleton were found, so the dress is
  generated at run time (`Garment`) over the Rocketbox avatars, keeping their MIT motion clips:
  the clothed part of the body surface becomes the robe (smoothed, pushed out), a skirt of rings
  weighted between pelvis and legs hangs to the ankles, and a head cloth is fitted to the skull.
- Everything is merged into the avatar's own mesh (one skinned instance, LODs regenerated): a
  first version with separate parts cost the town square about 16 fps; merged, about 2.
- Town looks: men in thobes (mostly white, some winter colours) with a white ghutra or a red
  shemagh and black agal; women in a black abaya and tarha. Chosen per person index, so every
  client shows the same clothes without extra network data.
- Texture imports: textures under `assets/textures/` and `assets/characters/` are VRAM-compressed
  with mipmaps (`tools/assets/fix_texture_imports.py`); a headless import had left them lossless
  with no mipmaps (distant shimmer, ~3x video memory).
- Reference folders `refs/` and `docs/` carry a `.gdignore` so Godot does not import them.

## 2026-10-22 — Town frame rate: what costs, and the fixes

- Measured part by part (`tools/town_showcase.gd --wow-town-profile`, and macOS `sample` on the
  running game). On this Mac's AMD OpenGL driver every skinned surface is skinned with transform
  feedback, and each `glEndTransformFeedback` submits a GPU command buffer: about a fifth of the
  frame in the square. Freezing the townspeople's animation gave the same frame rate as hiding them.
- Each dressed townsperson is now **one skinned surface** (`dressed.gdshader` picks skin, face,
  hair, cloth or shemagh by UV2.x; cloth colours in vertex colours), instead of five or six.
- Near townspeople still animate every frame (the owner saw choppiness when they did not).
- Buildings: indexed geometry, no faces that can never be seen (bottoms on the ground or a wall,
  window backs inside the wall), no windows on walls shared with a neighbour; each chunk casts its
  shadow from one shadow-only surface instead of one per material. Market goods are one MultiMesh
  per kind.
- Not done: the experimental separate render thread (crashed at start); GPU skinning in our own
  shader (the bone matrices would have to be computed in GDScript each frame).

## 2026-10-22 — Bots, ragdolls, faked muzzle light

- Opponents are server bots fed input frames like players (negative ids), so they need no new
  network code and play under the same rules; 5 on the range by default, none in the town (life
  mode) unless `--wow-bots=N`.
- Deaths are client-side ragdolls (presentation only; the server keeps the body where it fell).
- The muzzle "light" stays faked (overlay on the first-person meshes plus an additive pool on the
  ground): a real OmniLight3D still stalls this GPU.

## 2026-10-22 — Owner briefs: WOW_AAA_UPGRADE.md, Master Directive, North Africa blueprint

- The three briefs are merged into one staged plan (`docs/IMPLEMENTATION_PLAN.md`); audit
  documents in `docs/*_AUDIT.md`, `ASSET_INVENTORY.md`, `TEST_REPORT.md`, `CHANGELOG_GRAPHICS.md`.
- Target platform: mobile first (owner: Android and iPhone; WOW brief: mid-range Android), then
  PC. On this Mac the renderer stays Compatibility (Forward+ and Mobile do not start on its GPU).
- Code goes into the game and is tested, rather than whole files pasted into chat.
- New areas follow the North Africa / Egypt brief next to the Najdi town: a Cairo-style popular
  quarter first (stage 4), then the Maghreb coast, port, Atlas and Sahara.
- Work per stage on a branch `stage-N-...`, merged to `main` when the tests pass.

## 2026-10-22 — Owner decisions for the vertical slice (do not ask again)

- Platforms: Android (mid-range phones) first, then Windows PC.
- Art direction: stylized-realistic, between Free Fire and PUBG: readable, warm, not photoreal.
- First vertical slice: Team Deathmatch, 4v4 with bots filling empty slots, on one old-town/souq
  map at the desert edge (grown from the Najdi town).
- Camera: first person by default. Budget: zero. Git: a branch per stage, commit when verified.

## 2026-10-22 — Stage 1: light presets and quality tiers

- `res://env/main_env.tres` is the one base environment (written by `tools/make_env.gd` from
  `TimeOfDay.base_environment()`, then tunable in the Inspector); `env/time_of_day.gd` adds a
  sky and sun per time: morning, noon, sunset, night (Poly Haven CC0 skies; sun positions
  measured with `tools/hdri_sun.gd`). The server chooses (`--wow-time=`) and sends it in the
  welcome (protocol 4), so all players share the light.
- Night stays readable (exposure 1.6, moonlight from the brightest part of the sky) rather than
  realistic darkness, per the stylized-realistic, readable direction.
- `env/quality.gd`: Low/Medium/High/Ultra in one table (render scale, shadow distance and splits,
  shadow atlas, MSAA, glow, heat haze, LOD, view distance) plus a player render-scale setting.
- Not available in the Compatibility renderer and not faked: SDFGI, SSAO, SSIL, SSR, volumetric
  fog, TAA, FSR2. LightmapGI for the Mobile renderer is a stage 10 item for the phone build.

## 2026-10-22 — Stage 2: materials and terrain

- `tools/fetch_textures.py` fetches CC0 sets from Poly Haven (MD5-checked) and ambientCG (official
  API zip, only colour/normal/roughness/AO kept) into `assets/textures/<id>/` and rebuilds
  CREDITS.md. New: dry_riverbed_rock, brown_mud_dry, rusty_metal_02, corrugated_iron (Poly Haven),
  ThatchedRoof001A (ambientCG); AO maps added to 7 existing sets.
- Walls use `scenes/maps/building.gdshader`: one projected sample per map (cheap on phones), a dust
  band above the stone footing, sand on faces looking up, a tint per house, AO at half strength
  (full AO made shaded walls too dark). Normal maps are two-channel compressed, so the shader
  rebuilds z (without it the walls went dark).
- Terrain: dry rock on slopes above 2.5 m (edge hills only; dunes stay sand). Its effect on the
  current maps is small: their edge hills are low; bigger rocky ridges belong to the world stage.
- Stall awnings alternate hessian, palm-frond thatch (arish) and corrugated iron.
- Terrain3D: deferred to the open-world stage (the slice map is a town; our heightmap terrain is
  enough); Decal nodes are not used (bullet holes are pooled quads already).

## 2026-10-22 — Stage 3: slide, prone, lean, vault

- All four run in the shared simulation (`NetPlayer.simulate`, rules in `core/net/fps_movement.gd`)
  on the server and in client prediction; their state travels in snapshots (protocol 5:
  stance, slide time, lean, vault) and in the lag-compensation history (stance, yaw, lean).
- Slide: crouch from a sprint, 0.8 s at 1.15x speed bleeding off at 1.6/s, ends below 2.6 m/s or
  when crouch is let go. Prone (Z toggle): 0.9 m/s, eye 0.42 m, spread x0.7; the hitbox lies
  along the facing direction, centred on the body. Lean (Q/E, also D-pad): eye and head 0.35 m
  sideways, not while sprinting or sliding. Vault/mantle: jump at an obstacle 0.45-1.35 m high
  within 1.2 m (also while still rising from a jump); 0.42 s, no shooting meanwhile.
- No prone or lean animation clips exist in the Rocketbox set (Mixamo needs the owner's Adobe
  account): the third-person model lies down / tilts as a whole, with the rifle kept level.
  Tactical sprint and the third-person camera are left for later.
- Fixed on the way: a crouching soldier raised his arms over his head (the rifle pivot stayed
  at standing height).

## 2026-10-22 — Team deathmatch rules and order of stages

- Team deathmatch is built before the rest of stage 4 (sidearm, switching): fights had no goal,
  which the audit ranked among the weakest areas, and the owner's vertical slice is TDM 4 v 4 with
  bots in the town. Branch `stage-7-tdm` starts from `stage-4-weapons` (recorded sounds); stage 4
  continues afterwards.
- Rules are data (`data/modes/tdm.tres`): 4 per team, first to 30 kills, 8 minutes, 5 s warm-up,
  10 s results, 3 s respawn, no friendly fire. Suicides and team kills score nothing.
- Players join the team with fewer humans; bots fill the rest and are always named as bots.
- Teammates are marked in blue with their name; enemies get no marker (they are found by
  sight and sound). Team colours on uniforms are still to do.
- Free-for-all on the range stays the default mode; the protocol is now 6 (match mode in the
  welcome, match state in snapshots).

## 2026-10-29 — Decisions the owner left to me

- **Graphics on a phone:** medium (tier 1) with auto quality stays the default. On his phone tier 3 gives about 10 fps, medium about 24. His own saved choice is left as it is.
- **The opening scene:** shown at every launch after the splash, skipped with a tap (as the console games' openings).
- **Combat operation size:** 20 players with bots on a phone, to come (now 4 against 4). 100 is out of reach on his phone.
- **New districts:** from the country OpenStreetMap extracts he downloaded. One district of about a square kilometre per city, not his riyadh_pipeline's 60 km cities (tens of GB, terrain downloads, not phone-sized).
  - Not from the Israel-and-Palestine extract: places of a live war, in a war game.
- **Amman's Al-Balad** (2026-10-29) is the first district I chose from his extracts: limestone souqs by the Roman theatre, 1.0 × 0.9 km.
- **Deira, Dubai** (2026-10-29), from his GCC extract: the gold and spice souqs by the creek.
  - Kuwait's Al-Mubarakiya was tried first and not kept: 164 buildings, with the seat of government (Seif Palace), a court and 17 mosques in it.

## 2026-10-29 — Graphics step 1: a clear sky and thin haze; no heat haze

- **The owner's order** (the look): light first, then speed, buildings, ground, screen. He also asked for a before/after picture from the same place at each step.
- **The skies are now nearly their own colour.** The noon sky had been greyed (saturation 0.55, haze 0.65), and it read as the buildings' colour.
- **The haze is about a third of what it was**, so far walls show:
  - fog density 0.0016-0.0025, down from 0.0045-0.0055;
  - height fog 0.015, down from 0.04;
  - the fog's share of the sky 0.2, down from 0.45;
  - aerial perspective 0.5, down from 0.7.
- `tests/unit/test_graphics.gd` now checks the new look; it checked the old pale sky.
- **Heat haze: off on every tier.** Under gl_compatibility its screen copy, with glow on, drew a white patch at the lower right on High and Highest. Glow stays; the shimmer was barely seen.
- **SSAO:** not available under gl_compatibility (Forward+ only, which this Mac cannot run). Still to do.

## 2026-10-30 — Sleep in a shared world (Life mode, Unreal)

The single-player test bed sleeps by moving the world's clock to the morning. In a world shared by many players the clock cannot stop or jump for one of them. Decision:
- A night's sleep is a short lie-down in a tent: `SleepRealSeconds`, 30 s.
- The body lies there, visible and vulnerable; damage wakes it, and then the night does not count.
- When the lie-down ends, the night's effects are applied to that body: `Needs::Sleep` for the hours until the wake hour (fatigue to 0, stamina full, the night's needs at the sleep rate).
- It is allowed when tired or at night (`Needs::CanSleep`, unchanged).
- The world's calendar keeps going for everyone.

The numbers are in the balance data asset, to be tuned once it is played.

## 2026-10-30 — Logging out of the shared world (Life mode, Unreal)

A logout must not be a way out of a fight, of thirst or of a long walk. Decision:
- The body stays in the world for 30 s (`LingerSeconds`), uncontrolled and killable. Killed meanwhile, it is an ordinary death: the 20% money penalty, and the player comes back evacuated.
- Reconnecting within that time takes the same body back, where it stands, as it is.
- After that, the body goes; its health, hunger, thirst, fatigue and gear are kept and given to the next body (at the base).
- **Known limit:** this state lives in the memory of the server the player left. Joining another Life server, or the server restarting, gives the starting state (the items are still the backend's). Moving the body's state to the backend comes with the character save (a later milestone).

## 2026-10-30 — Shops in Life mode (Unreal)

- A stall sells one offer (so many of an item for a price: `data/life/shops.json`). The backend's ledger is the bank: a purchase is a `purchase` transaction with its own id (`buy:<guid>`), sent by the game server in the character's money lane (after its pay), retried until the backend has it.
- The goods are handed over only when the backend has applied it (or answers "duplicate": applied before a lost reply). Refused: not enough money, nothing sold. Given up after the retries: the character's items are read from the backend again.
- One purchase waiting per character. Its items read waits for its purchases too.
- The traders' goods come from their stores: no stock is kept in the backend yet (the money goes to the shop's account, `shop:camp`, `shop:village`, `shop:oasis`, made by migration 005). Stock and restocking come with trading between players.
- The game does not show the money yet (the backend holds it); a refusal says when there is not enough.
- The ledger checks that a purchase is one (migration 006): its money nets to 0, exactly one shop is paid, and goods go only to the account that pays.

## 2026-10-30 — One server at a time per character

- On one server, the newest connection of a character wins: the older one leaves (its body kept for the new one to take back) and is kicked ("joined again from somewhere else").
- Across servers, the backend holds a claim (schema 7, `character_sessions`): a Life server claims the character when its player joins (60 s, renewed every 20 s while the player or the body a logout left is there) and releases it when the character is gone. Another server's claim is refused while it holds: that server removes the new body without keeping anything and kicks the player ("playing on another server").
- A crashed server's claims lapse on their own after 60 s. The backend unreachable is not a refusal: play goes on and the claim is asked again.
- The server's name in the claims is the machine and the instance (`-WowInstance=`, else the port), the same across restarts.
- (Schema 8) The stalls also buy from players (a `sale`: the goods to the shop, the shop's money to the seller, checked like a purchase). The goods leave the body as the sale is sent and come back if the backend refuses it. Each shop has a purse of 50,000 to start, paid in the ledger.
- (Revised before release) A release leaves the claim as a lapsed row, so the claim answer names the server that held it last (`previous`): a server that was not the last holder drops its kept copy of the character. A server keeps its claim while what the character did there is still on its way to the backend. The service token is trusted with claims (any service can release one by naming its server); releases and refusals are audited.
- (Revised) A sale sends no goods to the shop (no stock: a stall never fills); the ledger allows goods to arrive only at the paying shop and never more than leave.

## 2026-10-30 — A Life character's state follows it between servers

- What is not money or items (the ledger's) is kept by the backend as the game server writes it (schema 9, `character_life`, text from `Wow::LifeSave`): the body's health and needs, the flask, the armour, the kit, the day's takes, the parcel and the day's job and escort counts.
- Only the server holding the character's claim may save it, each save over the version it read (a stale one is refused). A server reads it once it holds the claim, before the items are read and before any save; it saves every 60 s while the character is there and at once when it leaves or dies, and keeps the claim until that save is in.
- The state of a body that died is saved as dead: the next body, on any server, is looked after at the base.
- A running escort is not saved (it ends with the server). A server that stops loses at most the last minute of state (its claims lapse; the ledger loses nothing).
- This replaces the single-server limit recorded under "Logging out of the shared world".

## 2026-10-31 — Weather, and the ground and the wind in Unreal movement

- The weather is made from the clock, as the wind is (`Wow::Weather`, Rules/WowWeather.h): the calendar is cut into 30-minute periods, each clear, dusty (22%) or a sandstorm (8%) by a hash of the world's seed and the period's number, blended over 2 minutes. Nothing is sent but the seed (`AWowGameState::WeatherSeed`).
- Seeds: Life mode 7 (one world: the same sky on every server, by the shared calendar); the combat operation a fresh seed per map; the team modes, Domination, Hardpoint and Story 0 (always clear: the same air for both sides). `-WowWeather=clear|dusty|storm` (development builds) holds one.
- The dust shortens the bots' sight (a full storm: 30%), holds the wind up to 14 m/s, makes thirst 1.3 times faster and thickens the map's own height fog (to 0.06). Players' sight is the fog itself.
- Unreal movement now has the ground and the wind (PROJECT_NOTES.md section 4, as the Godot test bed's player): the surface under the feet (its physical material's surface type), the slope along the move and the wind multiply the gait's speed; the effort tires the body, costs a sprint more stamina and slows stamina's return. No material, or a surface the rules give no going (metal, concrete): neutral, as a road.
- For client prediction each move carries the calendar time its air was taken at (custom network move data, replayed from the saved move); the server takes it within 1 s behind to 0.5 s ahead of its own clock. Without this the gusts (9 s period) made the owner and the server disagree on speed and corrected walkers in the wind every second or two (measured by the review with the rules' wind: 24–149 corrections in 90 s at 50–200 ms clock skew). Known: inside that window a modified client could pick its gust (a few percent of speed for a moment).

## 2026-10-31 — Skills train on the server, recorded as events

- Skills grow only from their own activity, on the game server (Wow::Progression::Train): sprinting and hard going (the test bed's meters, Rules/WowTraining.h), a jump that was paid for with stamina, a fist blow that lands, and a new activity, `aimed_hit` (marksmanship 0.25), a shot that lands. Hits train only on game or on a living, awake, controlled soldier of the other side (Life mode: raiders, never players), so friends cannot farm each other. Bots do not train.
- The backend records training as idempotent events (schema 11, `wow_add_skill`), like experience: the server sums each character's training per activity and sends one event every 30 s (and when the day turns, when one event would pass 10 of intensity or 5 of a gain, when the player leaves, when the server stops). The training's experience is a `wow_add_xp` event with the same id. Each activity may only raise its own skills (`training_activities` in the database).
- A character save no longer writes skills, and the application role cannot (as with level and xp).
- The day's practice (the daily soft limit) is kept by the backend per activity for its latest day and read back with the character, so it holds across servers; training counts the world calendar's day in every mode (`AWowGameMode::WorldDay`, the Life calendar's epoch moved there). A day is a game day (24 real minutes), as in the test bed.
- An event id used for one character is refused for another (skills and, from this schema, experience): its outbox must not take another's event for its own.
- Known: training held for the 30 s flush is lost if the server crashes.

## 2026-10-31 — The character sheet; spending points as events

- Tab (the pad's view button) opens the character sheet in the Unreal client: level and age, experience, points to spend, attributes with "+", skills, combat proficiency (with the note that it is not a chance of winning). The mouse is freed, the look holds and the weapons rest while it is open; the legs still walk.
- A point is spent on the server (`Wow::Progression::SpendPoint`) and sent as an idempotent event (schema 12, `wow_spend_point`), not as a versioned character save: training changes the version every few seconds and would make such saves stale.
- The record a server keeps of a character follows the body by name only: skills (the higher), the day's practice, the further level and experience with the points those levels gave (`Wow::Training::Merge`), and each point spent applied to it by its attribute. Attributes are never inferred from a body (a body may still be the default one). After a match the records are read again only once everything the server sent for that character has been answered, and a copy read while something new was sent is read again.
- `Balance::MaxFreePoints` (60) bounds unspent points in the rules, as the backend's column does.
- Known: a gamepad cannot press the sheet's buttons yet (no focus navigation); a point the backend refused stays on the body until its next body.

## 2026-10-31 — Closing gaps between section 4 and the Unreal code (an audit)

- An audit of PROJECT_NOTES.md section 4 against the Unreal code found rules that existed but were not applied. Closed tonight: the injury cap (natural healing now stops at 30% and stays: injured at or below it, in the rules and the test bed), bots passing sightings to their side and losing heart when a friend falls, aging, Tactics training, night for bots, day and night on the map, and Marksmanship, Reflexes and fatigue on the spread.
- Aging in the online world follows the world calendar for everyone, played or not (the world is persistent and shared). Its year is `Balance::WorldDaysPerYear` = 1800 world days (30 real days), not the test bed's 365 (which only counts played time): at 365 every account would reach the physical decline in two real months. The owner may tune it.
- Tactics trains by "operation": a caravan brought through a raid (a paid slot of the day), a story mission won the first time (only when the missions done were read).
- The spread: `Vitals::AimFactor` — Marksmanship 0..100 takes the cone from 1.25 to 0.75 of the weapon's, each Reflexes point over 5 tightens it 1.5% (0.85..1.1), full fatigue widens it 30% (in steps of 5 fatigue so the shooter's machine and the server agree). The section 4 wording ("spread grows with ... fatigue; shrinks with ... Marksmanship, Reflexes") is now true on the Unreal side.
- Day and night (Life mode, the client): the map's first Movable directional light follows `Wow::Weather::Sun` — the sun from 5:30 to 19:00 (up to 70°), out in the twilight, the moon (25° up, opposite) at 4% at night; dust halves the light. Life's bots see less at night (`Needs::IsNight`). Other modes keep the level's light and bots' daylight.

## 2026-10-31 — Gear weighs; Reflexes and Agility do their part

- The carry load counts the gear (PROJECT_NOTES.md section 4: capacity 20 + 1.5 × Strength kg, −35% speed over it): each weapon by its class and its rounds (`data/weapons/weights.json`: an assault rifle 3.6 kg and 12 g a round, a light machine gun 7.8 kg, a pistol 0.9 kg ...), grenades 0.45, a smoke 0.5, a flash 0.4, a bandage 0.05, a first-aid kit 0.4, a vest 6 (a carrier with light plates), a helmet 1.4. A usual start (rifle, pistol, throwables, bandages, vest and helmet, clothes, flask, food) is about 20 kg against 27.5–29 kg: a heavy parcel or a second big gun now slows a soldier. The first long gun with no rounds left is not counted (a stripped start carries none); a second one always is.
- Walking over loot takes nothing that would overload the body (USE still takes it). The HUD says when the body is overloaded; the sheet shows load / capacity.
- Reflexes shorten the fist's cooldown (`Vitals::StrikeTimeFactor`), Agility sets the jump's height (`Vitals::JumpFactor`), as the test bed's numbers.

## 2026-10-31 — Wounds: limbs, bleeding, a limp, a shaking arm

- A body hit is in the torso, an arm or a leg (the head stays the weapon's headshot): below the hips a leg; round the side within 35° of it an arm (the outer edges from the front, most of the flank from the side, as a real body); else the torso. An arm takes 80% of the damage, a leg 85%; only the torso and head are armoured (vest, helmet).
- A hit of 10 or more (through the armour) opens a bleeding wound: 0.25 health a second in the torso, 0.18 in a limb, at most 1.5; one bleeding 0.2 or less clots slowly (0.002 a second), a worse one bleeds until bound. A bleeding body does not heal by itself. A hit of 15 or more in a leg hurts the leg (80% speed: a limp), in an arm the arm (a 30% wider cone), until a first-aid kit.
- A bandage stops the bleeding (and is used for it even at full health); a kit stops it and mends the limbs. Bots treat themselves when not fighting or falling back.
- A bleed-out is credited to whoever last wounded the body (within 3 minutes, cleared by a treatment), so the kill and the score are theirs.
- Wounds travel with a Life character (`Wow::LifeSave` keys bleed, leg, arm; a text without them reads as none) and through a logout.
- (Same night) Falls: landing faster than 8 m/s (about a 3 m drop) costs 12 health a m/s more; faster than 10 m/s (about 5 m) also breaks a leg (hurt until a kit). A parachute lands at 5.5 m/s (safe); a jump lands at its own 3.2 m/s.

## 2026-10-31 — The wind carries bullets

- Long-range drift (PROJECT_NOTES.md section 3): a bullet drifts `DriftK` × crosswind × distance² metres downwind (Didion's lag-time form, the lag growing with the square of the range): a rifle round (1e-6) about 0.9 m at 300 m in a 10 m/s crosswind, a centimetre at 30 m; pistol and submachine-gun rounds (2.5e-6, 2e-6) and buckshot (3e-6) more, marksman and sniper rounds (0.7e-6, 0.5e-6) less (`data/weapons/weights.json`). The hit test follows the bullet's own curved way, in segments of about 150 m (a straight line when it would never stray 15 cm over the weapon's range: buckshot, a pistol in calm air): it meets what the curved bullet meets whatever lies behind, so holding over or into the wind works. The wind is the clock-made one at the shot's view tick, so the shooter's machine draws the same way for its own tracers. Bots allow for both at the target's distance, as well as their skill lets them judge it.
- And bullets fall: 0.5 g (d/v)² below the barrel's line, the sights set to meet the line of sight at the class's zero (rifles and sniper rifles 100 m, submachine guns 50, pistols and shotguns 25; `muzzle_mps` and `zero_m` in `data/weapons/weights.json`): a rifle at 900 m/s is 36 cm low at 300 m, a sniper's round 1.3 m low at 500 m (aim over); up or down a slope less (the rifleman's rule: gravity across the line of sight). Flight at the muzzle's speed (no drag) makes a long shot drop a little less than a real one. No range dial on the scopes: instead a scope shows the range to what is under the cross and the hold for it (2026-10-31, below).

## 2026-10-31 — Shops' purses come back up each day

- Each world day a Life server brings every shop's purse (what it pays players for goods) back up to `Balance::ShopPurseFloor` (20,000), with a reward whose id is the shop and the day: whichever server sends it first, once (the others' are duplicates). Money enters the economy there as it does for jobs and escorts; a shop above the floor gets nothing. The purses can no longer run dry for good.

<!-- Merged from unreal-prep (the owner's Mac, 2026-10-31): -->

## 2026-10-30 — The Unreal Engine 5 client starts now; it cannot run on this Mac (re-checked)

- **The owner's decision:** start the Unreal Engine 5 version for real, aiming at S.T.A.L.K.E.R. 2's look and movement.
- **The split:**
  - the cloud Claude builds `unreal/` on branch `unreal-start` (the project, graphics config, the rules in engine-neutral C++ tested with g++);
  - this side: this check, `docs/UNREAL_SETUP.md`, Git LFS for Unreal's files, and the movement feel in Godot until a machine is ready.
  - Nothing is merged into `main` until the owner says «ادمج».
- **Checked again, 2026-10-30. Nothing installed for it; Unreal 5.8 was already on the Mac** (`/Users/Shared/Epic Games/UE_5.8`, 43 GB):
  - The Mac: MacBookPro11,5, Intel Core i7-4870HQ, AMD Radeon R9 M370X 2 GB (Metal 2), Intel Iris Pro, 16 GB, macOS 15.6.1 (24G90).
  - The editor's log of a launch today (`~/Library/Logs/Unreal Engine/Editor/Unreal.log`, 2026-10-30 03:35 UTC) ends at the start of the Metal renderer: `LogMac: FPlatformMisc::RequestExit(1, FMetalDynamicRHI::FMetalDynamicRHI.UnsupportedIntelMac)`. The launch of 2026-10-19 ended the same way.
  - Epic's macOS requirements page (Unreal Engine 5.8 documentation) gives Apple Silicon as the processor: M3 recommended, "M1 or M2 depending on rendering features" the minimum, 16 GB (32 GB recommended), macOS Sonoma 14.0 for 5.6-5.7 and Sonoma 14.5 for 5.8.
  - The page does not name Metal 3. The refusal is of Intel Macs as such, whatever the GPU's Metal version.
- **So:** Unreal (5.7 or 5.8) needs a Windows PC with an RTX 3060-class GPU or better, or a cloud GPU machine. The ways and the owner's own steps are in `docs/UNREAL_SETUP.md`. The Godot test bed keeps going here meanwhile.

## 2026-10-31 — Rain, and the feel of the first-person view

- Weather gains rain (`Wow::Weather::Kind::Rain`, 6% of periods, taken from the clear share so the storms and dust of every seed stay where they were). The sky now carries `Rain` (blended as the dust) and `Wet` (the ground soaks in 5 minutes of rain and dries over 20 minutes after it, never longer than a period). `-WowWeather=rain` holds it.
- Rain's effects (balance fields `WeatherRain*`): the bots see 65% as far, hear footsteps at 60% of the range (rain covers steps; shots are as loud), thirst runs at 0.75 (cool air; `Needs::Tick` now takes a scale from 0.5 to 3, before 1 to 3), the fog thickens to 0.03, the sun dims under the clouds as in dust. The client draws a rain effect round the camera and sets a parameter collection (`Wet`, `Rain`, `Dust`) the materials read to darken and shine the wet ground. The look-reference videos the owner sent (wet Paris streets) are what this aims at; art and materials come with the PC.
- First-person feel (`Wow::View::Hands`, presentation only): the arms lag a turn and spring back, bob in a figure of eight with the steps (less crouched, little aimed), lower in a sprint; the camera rolls a little with each step and into a sidestep (a roll never moves the screen's centre). Aimed, the breath sways the owner's own look (faster and wider winded and tired); the server takes it as any look, so it is the player's real aim, never added on the server. The camera's position is never moved by the feel (shots leave from the eye: PROJECT_NOTES.md, camera never changes hit detection). A first-person arms mesh component (`AWowCharacter::Arms`, owner only) waits for licensed arms.

## 2026-10-31 — Compass, the scope's reading, night-vision goggles

- A compass strip at the top of the Unreal HUD, as the test bed's (headings clockwise from north, -Z; the mode's objectives at their bearing). Enemies heard firing show on it as red bars at their bearing (within 90 m, for 2.5 s; a red edge when beyond the strip), as in the test bed.
- A marksman's scope reads like a laser rangefinder and a ballistic table together: the range to what is under the cross (rounded to 5 m) and the hold in milliradians, up/down for the drop past the zero and left/right for the wind as the server will take it for a shot now (the same bullet's way the hit test uses, so it holds on a slope too). The player still aims by hand: the reading tells them where, the server decides the hit. Chosen over a dial that turns the sights (simpler, and the owner's reference shows a reading).
- Night-vision goggles are an item (`item.nvg`, 0.6 kg, at most one carried, enforced by the rules and the backend's max_stack), sold at the camp's stall for 900. Worn with N on the server's say (carried and alive); taking them off is automatic when they are gone or the body dies. They change only the owner's picture (amplified for the scene's light, green, grainy, washed out by day): the bots' sight and every rule are untouched, so faking them gains nothing. Whether they are worn is not saved (put them on again after a login). Outside Life mode the scene counts as daylight (no clock), so they are of no use there yet.

## 2026-10-31 — Two branches until the new Mac

- The owner's Mac session works on `unreal-prep` (the Godot test bed, in a loop); the cloud session works on `unreal-start` (the Unreal rules and code). Until the owner has the new Mac (Apple silicon, able to run Unreal), the cloud session merges `unreal-prep` into `unreal-start` at the start of each step, keeping both work logs whole. `main` is untouched until the owner says to merge.

## 2026-10-31 — Living World: a paid mode where people talk and build missions

- **The owner's decision:** people in the world the player talks to freely, through a language model, who can build a mission from the conversation; its own mode, and **a paid feature** («خليها ميزة مدفوعة»). Design: `docs/LIVING_WORLD.md`.
- **The model writes, the server decides:** the model runs on the backend only (key `WOW_LLM_API_KEY` from the environment; default model `claude-haiku-5-5`, small and fast, configurable). It answers with words and, at most, a proposal in a fixed form of four kinds the game already runs (delivery, escort, hunt, clear). The server keeps only the known fields, checks the places, routes and animals against game data, and clamps the reward to a cap per kind and level (`data/living/tuning.json`). Money and experience are paid once, on `done`, by the mission's id, through the ledger. The model has no way to give anything.
- **Paid:** an entitlement per player with an expiry, granted by a one-use id (an audited admin grant now; store receipts later, a blocker until the stores exist). Paying players still have a daily message limit per character (60 to start), which caps the model cost. The count is taken before the model call and given back when the call fails.
- **Not kept:** the player's raw words. Only a short memory per character and person, which the model writes and which is cut to 600 characters.

## 2026-10-31 — Real districts reach Unreal as glTF tiles

- Like the reference video (a real neighbourhood laid out first, art over it), the 11 districts already made from OpenStreetMap (`data/maps/`) are turned into glTF 2.0 tiles. Unreal imports glTF itself (Interchange), so there is no custom importer to keep in C++, and the same file opens anywhere (Godot, Blender) for checking. The tiles are 256 m, one per World Partition cell. Material names are stable keys, mapped to real materials in one table.
- Google's 3D tiles and imagery stay a look-only reference: their terms do not allow putting them in a game. The geometry comes only from ODbL data.

## 2026-10-31 — The Unreal city starts from the test bed's styled drawing

- Two ways into Unreal, kept both:
  - the plain blockout tiles (`district_to_gltf.py`: fast, small, the layout only);
  - the full styled district (`export_cities.sh`): the Godot test bed's 4,200-line city builder already draws each style (Najdi forts, Cairene domes and minarets, Hijazi rawasheen, Gulf wind towers), so its output is exported as is rather than rebuilt.
- Both are a starting point: the photoreal art (MetaHuman-era materials, Megascans, modular kits) replaces their surfaces in Unreal by material name. The data is ODbL, and the geometry is our own code's.

## 2026-10-31 — Living World in the game server: how missions from a conversation are played

- **Pieces:** a mission from a conversation uses the game's own pieces (job points, the animals, raiders, the caravan escorts). The rules are engine-neutral and tested (`Wow::Living`), so the same logic can be checked without the engine.
- **Escort:** accepting does not start the caravan, because the player may be far from its route and would lose it in seconds. The player starts that escort at its post within `LivingEscortHours`. The caravan's own pay is kept; the person's reward comes on top, since the escort counts against the day's starts anyway.
- **Clear:** raiders are spawned at the place and hold it. Only the player who was asked counts their kills. If they are gone (a restart, a logout, someone else killed them), the ones still to bring down come back. If the server's raider cap is full, the server tries again a second later rather than failing.
- **Language:** the person answers in the language of the player's line (Arabic letters mean Arabic).
- **Trial stand-in:** `WOW_LIVING_DEV=1` makes the backend use one for trying the mode without a model. It never pays more than the real caps, because its proposals go through the same checks.

## 2026-10-31 — The Living World's people speak with cloud voices

- **The owner's choice:** real cloud voices («أصوات سحابية واقعية»), rather than the device's voice (Unreal's experimental TextToSpeech plugin has no language or voice choice) or no voice.
- **Speech to text:** the device's own dictation into the talk window (Win+H, a phone keyboard's microphone): free, with Arabic, nothing to build.
- **Text to speech, on the backend, one service at a time:**
  - Google Cloud Text-to-Speech (Chirp 3 HD: 30 Arabic voices, $30 a million characters, a million a month free);
  - ElevenLabs (Saudi, Egyptian and Gulf voices, the most natural, dearer).
  - Built for both; the owner picks one with his own account.
- **Each line is spoken once and kept** (schema 16), so a repeated line is free.
- **On the way to the player, IMA ADPCM** (a quarter of the size, a few lines of code at each end, tested across Python and C++), one small part a tick, so neither the RPC size limit nor the reliable buffer is reached.

## 2026-10-31 — Missions from a conversation come in steps

- **The owner asked for it:** talking to a person should build a whole mission. A mission is now 1 to 5 steps, each from the pieces the game runs, plus `goto` (a place) and `talk` (a person), each with a line of the story.
- **What the model may write:** the title, the brief and the lines; any order of steps.
- **What the server decides:**
  - each step is checked on its own, and a step it cannot play is left out rather than throwing away the whole story;
  - one escort at most;
  - the reward cap is the kept steps' caps added up;
  - the steps' hours, added up, are the deadline.
- **A talk step** is done by coming to the person (Use), and that person is told who sent the player and why.

## 2026-10-31 — Holding the breath through a scope (the test bed)

- Through a scope the owner's aim drifts in a slow figure of eight. The sprint key held while standing still holds the breath: steadier (12% of the drift) for 4 s. Then a 2 s gasp, wider (2.4x), and the key must be let go before the breath is held again. The breath comes back at 0.7 s a second.
- Like Unreal's breath sway, it moves only this machine's look: the server takes it as any look, so no rule and no hit test changes, and faking it gains nothing a mouse could not.
- Held, the sprint key is not sent as a sprint. The phone has no key for it yet: there the scope drifts without the hint.


## 2026-11-01 — Unreal Engine 4.27.2 on the owner's Mac

- The owner: «انا بنزل النسخه ٤.٢٧.٢ دي الي هنشتغل عليها». Unreal Engine 4.27.2 runs on his Mac's Metal 2 GPU, where Unreal 5 does not run well. Work moves there now instead of waiting for a new machine.
- What 4.27 lacks against the 5.x plan (PROJECT_NOTES.md section 3):
  - no Lumen: dynamic shading from distance-field ambient occlusion and shadows, a recaptured sky light, screen-space reflections;
  - no Nanite or virtual shadow maps: LODs and cascaded shadows;
  - no TSR: temporal AA;
  - no World Partition: level streaming / World Composition for the big map;
  - no Interchange: the glTF importer plugin;
  - MetaHuman: only the versions made for 4.26/4.27, if still offered;
  - Chaos vehicles: the 4.27 binary is PhysX, so vehicles are PhysX's or a later step.
- One code base for both: the code is kept readable by 4.27 and 5.x (unreal/README.md, "First run on the owner's Mac"); the 5.x render settings are kept in a comment.
- Not compiled here: the first build on the Mac is the test. Its errors come back as logs to fix.

## 2026-11-01 — Gear in three levels, a syringe and pills (the test bed)

- The owner: the helmet, the vest and the backpack "from 3 levels, from the weakest to the strongest"; "if the blood is low, the cure is a syringe that raises it, with its picture and its sound"; "pills, boosters he takes any time, that raise his energy".
- **Vest and helmet levels:** each level takes a bigger share of a hit and wears more slowly.
  - Vest: 25 / 35 / 50% off a body hit, worn by 15 / 12 / 9 a hit.
  - Helmet: 20 / 30 / 45% off a headshot, worn by 30 / 25 / 18.
  - Level 2 keeps the numbers the vest and helmet had: the vest's 35% of PROJECT_NOTES.md.
  - A higher level is always taken over a lower one, however worn. At the same level, only one in better condition is taken. The one worn is left at the player's feet (PUBG's).
- **Backpack levels:** a bigger one carries more of each thing (Loadout.PACK_EXTRA); without one the counts are as before.
- **Finding them:** about 55% of the vests, helmets and backpacks found are level 1, 33% level 2 and 12% level 3.
- **Syringe:** HEAL takes a syringe first. It takes 5 s and brings the player up to full health (bandages and kits stop at 75). It is the rarest find.
- **Pills:** BOOST (J, or the capsule button on a phone) takes them at any health, in 2 s. Each one adds 40 energy (0-100, PUBG's boost bar).
  - The energy runs down at 0.6 a second.
  - While there is any, it heals 0.5 a second.
  - Above 60 the run is 6% faster.
- **Where the rules live:** all of it is the server's, in Loadout and NetPlayer, and is sent to the clients in the snapshot. The numbers sit with the vest's and the bandage's, as constants there; they move to Data Tables in the Unreal port.
- **Camera while running:** the eye's bob now peaks at a walk (3 cm) and falls to 1.2 cm running and less sprinting. The sprint's wider view is 3.5%, not 7%. The owner: "the camera steady while running"; the eyes keep the view still on a running body, and the weapon in the hands still shows the run.

## 2026-11-01 — The gear levels in the Unreal rules; spent cases and echoes (round 14)

- **Gear levels in the Unreal rules:** the vest, helmet and backpack levels, the syringe and the pills are now in the Unreal rules with the test bed's numbers:
  - Wow::Armour: VestShares, HelmetShares, the wears, LevelOf, Better;
  - Wow::Loadout: Syringes, Pills, Boost, Backpack, MaxOf, UseTime, StepBoost, BoostSpeedFactor;
  - Wow::Loot: the Kinds Backpack, Syringe and Pills, Item::Level, and the new loot table.
  - New input bit: Input::Boost = 262144, on J.
- **Gear without a level** is read as level 2, the standard vest and helmet of PROJECT_NOTES.md (35%, 30%). This covers armour from before the levels and Life-mode kits, which do not keep a level yet. The test bed does the same (NetPlayer.level_of).
- **A syringe in Unreal** brings the player up to the body's own full health (Loadout::HpMax, set from the vitals), since Unreal's maximum health depends on Endurance. In the test bed full health is always 100.
- **Spent cases:**
  - What was wrong: every bounce of a case played a recording of a whole run of bounces, and the same on sand as on stone.
  - Now: each bounce plays one strike. On stone, tile and metal (and inside a house) the case rings; in sand it gives a dull tick. A shotgun's hull is the same, duller.
- **Gunshot echo:**
  - A shot in the open comes back 0.3-0.55 s later, 15 dB quieter: the far recording, slightly lower, off the hills and walls.
  - Indoors there is no echo; the room's reverb does it. A far shot gets none either, since its recording carries its own tail.
  - The echo plays on a voice of its own, so a burst's echoes run together as one rolling tail and never cut off the shots.

## 2026-11-01 — Tracer rounds and the muzzle's light at night (round 15)

- From the owner's night clip (bright red-orange streaks in the dark).
- **Tracers:** one round in four of each shooter's is a tracer, starting with the first (a magazine loaded 1:4).
  - It burns red-orange with a hot core and a soft glow, 4 m long, at the bullet's speed.
  - The other rounds leave only a faint streak by day, to show where a shot went, and nothing at night, like real ball rounds.
  - Every streak is kept at least about a pixel wide however far off.
- **Muzzle light at night:** the flash's light on the ground spreads 1.8 times as wide and fully bright. The flash seen from other players' guns is 1.6 times bigger. Still no real light: one stalls this GPU.
- **How dark:** each time of day has a darkness (RangeFx.DARKNESS: night 1, sunset 0.45, morning 0.1, noon 0), set by the session.
- **Presentation only:** no rule changes, so nothing to port to the Unreal rules. In Unreal, tracers belong to Niagara (WowFxSubsystem), with a real light on the muzzle.

## 2026-11-01 — Falls hurt in the test bed (the Unreal rules' numbers)

- Now that the houses have upper floors and roofs to jump from, a hard landing hurts in the test bed's online game. It uses the same numbers as the Unreal rules' Wow::Wounds::Fall (Balance FallSafeSpeed 8 m/s, FallDamagePerMps 12):
  - safe up to about a 3.3 m drop;
  - a 6 m drop costs about 34;
  - a 10 m drop about 73;
  - 15 m kills.
- The server applies it from NetPlayer.landed_at, past any armour, named "fall" in the kill feed (its own icon).
- Everyone hears a heavy thud; the one who fell feels a jolt.
- The parachute's landings are slow and never reach the safe speed.
- The Unreal rules also break a leg past FallFractureSpeed. The test bed has no limb wounds yet, so that part is Unreal's only.

## 2026-11-01 — A hurt leg in the test bed (Wow::Wounds's leg, the same numbers)

- **What hurts a leg:**
  - landing faster than 10 m/s (about a 5 m drop: BalanceConfig.fall_fracture_speed, the Unreal rules' FallFractureSpeed);
  - a weapon's hit in the leg of 15 or more (limb_from, LimbFrom).
- **What it does:** a limp at 80% of the pace (wound_leg_speed, WoundLegSpeed), with the limping camera and body the badly hurt already had. A red note above the weapon bar says a first-aid kit mends it.
- **The mend:**
  - HEAL takes a kit for it even at full health, as the Unreal rules' HealChoice does with bLimbHurt;
  - the kit used mends the leg;
  - a respawn clears it.
- **Where it lives:** the server owns it, and it travels in the snapshot.
- **Left out:** no bleeding and no arm wounds in the test bed yet; the Unreal rules have them.

## 2026-11-01 — The gear worn shows on the body by its level (combat operations)

- The owner's levels are now seen on the soldiers, as in PUBG.
- **Helmet:**
  - none: no helmet, and no glasses' lenses, so the face mask shows;
  - level 1: plain steel grey;
  - level 2: NIMR's own;
  - level 3: darker and harder.
- **Vest:**
  - none: the shirt;
  - level 1: a soft black vest without pouches;
  - level 2: NIMR's own carrier;
  - level 3: a sand heavy carrier.
- **Backpack:** none is not drawn; levels 1-3 are about 0.5, 0.6 and 0.72 m.
- **How it is drawn:** the tints go on top of the team's tint, with materials per body (NimrModel.set_kit).
- **Only in combat operations**, where gear is found (NetPlayer.show_kit). The other matches hand out no gear and keep NIMR's full kit as drawn.
- **Limit:** NIMR's helmet and plates are one model's parts, so the levels differ by colour and by what is worn, not by shape. Shapes per level wait for Unreal's art.

## 2026-11-01 — Bleeding in the test bed (Wow::Wounds's numbers)

- **What opens a wound:** a weapon's hit of 10 or more (not the head). It bleeds 0.25 health a second on the torso, 0.18 on a limb, adding up to 1.5. A small wound (0.2 or less) clots by itself at 0.002 a second.
- **What stops it:** a bandage, a first-aid kit or a syringe, as Unreal's Treated(): any healing but pills.
- **HEAL** takes a bandage for it even above 75 health; with none, a kit.
- **No bleeding while knocked down:** that has its own bleeding out.
- **Where it lives:** the server owns it and sends it in the snapshot.
- **What the player sees:** a red note says it ("نزيف: اربطه بضمادة"). A death from it shows a drop in the kill feed.
- **Tests:** the net and op suites switch bleeding off (bleed_from = INF) for their checks that count health exactly. `_bleed_checks` turns it on to check it.

## 2026-11-01 — A hurt arm in the test bed (Wow::Wounds's arm)

- **Arm zone:** a body hit above the legs and at the side of the body is on an arm. Hitscan.on_arm uses Wow::Wounds::ZoneOf's test: within 35° of the side, round the leaning axis.
- **What an arm hit does:**
  - it bleeds at a limb's rate;
  - one of 15 or more hurts the arm: every weapon's cone is 1.3 times as wide (wound_arm_aim, WoundArmAim) until a first-aid kit mends it;
  - HEAL takes the kit even at full health.
- **Where it lives:** in the snapshot. Each body's loadout carries the aim factor, so client prediction aims the same.
- **Left as it was:** the damage itself. The Unreal glue's 0.8 arm and 0.85 leg damage factors are not in the test bed's damage_at.

## 2026-11-01 — Breath in the fight (the online game)

- **Stamina:** a soldier has 100 breath (BalanceConfig.fight_stamina: Life mode's 70 + 6 x 5).
  - Spent: sprinting 16 a second (more on sand; a tactical sprint 1.3x), a jump 8. These are Life mode's own rates.
  - Recovery: back after 1 s, at 12 a second, or 18 with the pills' energy.
- **Run dry:** the sprint key does nothing (a jog) until the breath is back at 25. Below 20 the aim shakes (cone x1.15, with a hurt arm's on top). The player hears hard breathing (two synthesised breaths, one every 1.35 s).
- **On screen:** a thin pale line under the health while the breath is not full, reddish when run dry.
- **Where it lives:** in the snapshot, so the client predicts its own sprint the same way.
- **Why:** the owner's "it must feel like real life". A soldier who sprints all the time is the least real thing in a shooter. 6 s of hard sprint and a few seconds to get it back is close to a loaded soldier's.

## 2026-11-01 — Unity becomes the production client

- **Why:** Unreal 4.27 and 4.26 crash on the owner's 2015 MacBook Pro (OCLP's patched Metal); Unity opens
  and runs there (owner, 2026-11-01).
- **Decision:** the production client is built in Unity (Unity 6 LTS suggested, URP, Netcode for
  GameObjects with a dedicated server). The Godot project stays the rules test bed; the Unreal C++ rules
  stay as a reference for a capable PC later.
- **How:** the game rules are ported to plain C# with no UnityEngine types (`unity/Assets/WorldOfWarriors/Rules`,
  asmdef `noEngineReferences`), the same numbers, with NUnit tests; plan in docs/UNITY_PLAN.md.
- **Verification:** no C# compiler in Claude's sandbox; the tests run in Unity's Test Runner on the owner's
  Mac and in GitHub Actions (`.github/workflows/unity-rules.yml`, `dotnet test unity/RulesCi`).

## 2026-11-01 — Unity dropped; Unreal Engine 5.7 on the M5 Pro (supersedes "Unity becomes the production client")

- **The owner (13:00):** Unity is removed from his Mac; the next machine is an Apple-silicon M5 Pro, and
  the game goes to **Unreal Engine 5.7** there ("STALKER 2 and CoD graphics"). The Godot game stays the
  playable reference until Unreal catches up. Plan: docs/M5_PRO_PLAN.md (also the root DECISIONS.md the
  owner's Mac wrote).
- **Kept, not deleted:** the C# port in `unity/` (all rules, 224/224 NUnit tests in CI) stays as a
  record and a third check of the numbers; no new work goes there. Its workflow keeps running.
- **The Unreal C++ rules** (`unreal/Source/WorldOfWarriors/Rules`) are the port target again; a new
  workflow (`.github/workflows/unreal-rules.yml`) builds and runs their tests on Linux and on an
  Apple-silicon macOS runner with Apple clang, the toolchain of the owner's next (Apple-silicon) Mac.

## 2026-11-12 — Every new system goes to the Unreal rules in the same step

- **The owner:** he will soon buy an Apple-silicon Mac (M5 Pro/Max or M6) and asked that the work be built
  towards Unreal now ("ابني علي unreal") so it is ready when the Mac comes. The engine there stays
  **Unreal Engine 5.7** (2026-11-01 decision, docs/M5_PRO_PLAN.md).
- From now on, a rule or system made in the Godot game is ported to `unreal/Source/WorldOfWarriors/Rules`
  (standard C++, no engine headers) with its test in `unreal/RulesTests` in the same step, built here with
  Apple clang strict (`-Wconversion -Wsign-conversion -Werror`), the toolchain of his next Mac. Where both
  sides make bytes (the network), a fixture written by the Godot side is read by the C++ test, so the two
  stay equal byte for byte.
- What cannot be done on this Mac: open the Unreal editor, Blueprints, materials, Lumen, the Android/iOS
  builds of the Unreal client. Those wait for the new Mac; the rules, data and tests do not.

## 2026-11-27 — The new Mac waits; the look comes first here; the carbine carries its own sight

- **The owner (Nov 27, 01:35):** the new Mac has not come and there is no money for it at present. So the
  Unreal 5 client of docs/M5_PRO_PLAN.md waits with it, and the look he asks for is worked on in this game on
  the present Mac (Godot, `gl_compatibility`; the rules still go to `unreal/` as decided on 2026-11-12).
- **His priorities the same night:** the graphics, the movement and the map "better than the best games on the
  market (PUBG, Call of Duty, GTA)"; of the weapons, "the weapon's look, the sight, the kinds of weapons, where
  they are placed: all of it needs changing"; of the movement, the walk, the run, the jump and the parachute's
  landing; and "understand the other games, reverse-engineer them and apply that to my game's system". Taken as
  docs/REFERENCE_GAMES.md already says: how those games work and their numbers, built here as our own; none of
  their files, models, animations, sounds, names or logos (PROJECT_NOTES.md rule 7). Order: the weapons, then the
  movement, then the graphics and the map; one change a step, pictured before and after.
- **The carbine's sight in the hands is the model's own holographic sight** (it was a tube built by code, and a
  box hood before it, both of which he found poor): an authored, textured part beside which a built one reads
  as a toy, and the same sight the soldiers carry seen from outside. Its glass is cut out clear and its
  maker's mark is gone from the normal map too. What it costs, said to him with the pictures: aimed, its
  housing takes more of the view and its window is smaller than the tube's (the model's own proportions). If
  he wants the window larger: the eye nearer still (`Viewmodel.HOLO_EYE`), or the round sight back for the aim.

## 2026-11-27 — The shotgun stays our own, built by code (rebuilt), until a licensed model is given

- There is no authored shotgun in the repository and none was fetched: a model's licence and its place in
  `docs/ASSETS.md` are the owner's to choose (rule 7), as with the weapons he chose before. So the shotgun
  (`ShotgunModel`, ten of the hundred weapons of his list) is rebuilt by code instead of waiting: its solid
  parts lofted through rounded sections, a generic pump gun of no maker's shape and with no marks.
- **Its pump stands a stroke ahead of the receiver** and comes back to it (it stood against the receiver and
  slid 8.5 cm inside it): the left hand's place on it is 4 cm further forward for it (`"fore"`).
- **Its parts are joined into one mesh a material** in each part that moves as one (12 meshes for 45): the
  cost on the owner's Mac and on a phone is counted in draw calls, and a soldier's weapon is drawn for every
  soldier in view.
- When a licensed model is given, `ShotgunModel.build` is the one place to change (it returns the muzzle, the
  sight, the grip, the pump, the shell and the stock that the hands, the soldiers and the ground take).

## 2026-11-27 — A particle's billboard keeps its size; why particles stood as black discs

- **Found** (`tools/smoke_shot.gd`, the engine's own source and its documentation): a material that turns
  its quad to the eye (`billboard_mode`) drops the size of what it draws unless it is told to keep it
  (`billboard_keep_scale`): a node's scale as much as a particle's. With particles that has two effects,
  on every machine and renderer, not one driver's:
  - a particle's own size never reaches the picture (`scale_amount_*` and its curve do nothing: every
    particle is the quad's size from birth to end);
  - **the particles not born yet are drawn**: the emitter gives them no size and they have the engine's
    default colour, opaque black, so with their size dropped they stand at the emitter's own place at the
    quad's size, as a black disc. They are there through an emitter's first lifetime, until every one has
    been born once, and after every short burst.
- That is the black ball at the muzzle after every shot (the smoke is made for 0.18 s a shot: most of its
  particles are unborn), "black still unlit and off the weapon's layer" as it was noted on the owner's
  phone; the "black disc for a frame" of a blast drawn for the first time; the "particles not yet emitted
  show as black discs" that the airdrop's smoke is preprocessed for; and the "particle scale does not reach
  billboards in this renderer" of the air's dust.
- **Also found:** a `Curve` holds values up to its `max_value`, 1 unless raised: the growth curves set to
  1.6, 2.2 and 3.2 were 1 at their end.
- **Decided:** a material that turns to the eye keeps its size (`billboard_keep_scale = true`), and a
  growth curve raises its `max_value`. Done now for the muzzle's smoke (`Viewmodel.muzzle_smoke`),
  re-tuned since its sizes now reach the picture, and for a phone's plain puffs
  (`Viewmodel.puff_material`). **Not done yet** for the others, one at a time with pictures, because each
  one's look was tuned with its sizes lost and changes when they are kept:
  - **the smoke grenade's cloud** (`SmokeCloud`): its 34 puffs are sized 3 to 6 m on their nodes and are
    drawn a metre across, a scatter of discs one sees through, not a cloud (pictured beside itself with
    the size kept: a wall of smoke). **Done the same day** (the next entry): 13 puffs with their size
    kept, in place of 34;
  - the blasts, the hits' puffs and the feet's dust (`RangeFx`): **done the same day** ("A burst is born
    small", below);
  - the town's smoke columns and fires (`WarDressing`), the air's dust (`AirFx`), the airdrop's smoke
    (`RangeFx.signal_smoke`): **done the same day** ("A column is narrow at its fire", below);
  - still to do: the Life world's campfire and dust (`FX.sprite_mesh` in `scenes/world/fx.gd`, used by
    `campfire.gd` and `test_world.gd` only; the range takes nothing from it but the water's material).
- **Phones keep their puffs** (`Viewmodel._muzzle_puff`) for the muzzle's smoke, with their size kept now:
  each was drawn a metre across, a faint grey veil over the middle of the screen after every shot (their
  0.2 of thickness was set for that; 0.32 now, as a puff a hand or two across). The particles are mended
  by their cause but have not been seen on a phone since: to be tried there before a phone goes back to
  them (`--wow-puffs` is the other way round: puffs on any machine).


## 2026-11-27 — A smoke cloud is a few large sheets; what a sheet turned to the eye needs

The smoke grenade's cloud (`SmokeCloud`) rebuilt with its puffs' size kept (the entry before). What was
found on the way holds for every effect drawn as sheets turned to the eye, and is to be looked for in each
of those still to do (the blasts, the town's column and fire, the air's dust, the airdrop's smoke):

- **Few and large, placed by reckoning.** 13 puffs about 4 m across (6 on the ground, 6 above them, 1 on
  top), not 34: with their size kept each one fills the screen for a player standing in the cloud, and
  what a graphics card pays for is the screen filled (4 to 5 screens of plain blending from inside, 0.3
  from 16 m; 34 of that size would be some fifteen). Where they stand is chosen by what still shows along
  every level line through the cloud (`SmokeCloud.thin_through`, from the puff's own thickness): 1 % at
  the worst within 0.7 of the radius, 3 % at 0.85, a third at the radius itself, where the rule
  (`Range.SMOKE_RADIUS`) stops blocking a bot's sight. The picture now hides what the rule hides.
- **A sheet's box must hold it turned any way** (`ArrayMesh.custom_aabb`, a cube of the sheet's
  diagonal). The engine leaves out of the picture what its box says is out of view, and a sheet's own box
  is flat and faces north whichever way the sheet is turned to the eye. Looking along it, a puff still
  over half the screen was dropped at once (measured: the smoke's veil over the view fell by 0.58 in one
  step of 5 cm). Unseen while the puffs were drawn 1 m across inside boxes of 4 m.
- **A sheet is gone at once when the eye passes it**: walking out of the cloud, its last puff cleared the
  view in one step (0.81 and 0.63 of the view in 5 cm). Each puff now thins as the eye comes up to it
  (the material's distance fade, 0.05 to 0.6 m): 0.13 a step at the most. **Kept short on purpose.**
  Over a longer way (0.3 to 1.8 m was tried) a man standing inside the cloud's last puffs saw out through
  them (0.18 of the view veiled at 0.66 m inside the last sheet, against 0.75) while those outside could
  not see him: smoke one can see out of and not into.
- **A sheet hides only what is behind it.** A man in the cloud's near side, ahead of its last sheets
  (some 2 to 2.5 m from its middle towards the one looking), is seen from that side, though a bot's sight
  to him is blocked out to 3.2 m. Known and left: the same for everyone who looks, and the common way of
  particle smoke.
- **Unshaded smoke takes no light, so its light is painted and given.** Each sheet is lighter at its
  top than at its foot (vertex colours), which gives the cloud a lit top and a shaded underside for
  nothing; and its colour is given by the scene's darkness (`RangeFx.DARKNESS`, the same the tracers and
  muzzle flashes go by): by night a shade in the moon's light, where it stood pale white in the dark.
  Lighting it properly would be per pixel over several screens of blending: not on a phone.
- **Left as it was:** the cloud thins out over its last 4 s while the rule blocks a bot's sight until the
  25 s are up: for those seconds a player sees through what a bot does not.

## 2026-11-27 — A burst is born small; a ring is thrown along the ground; what a burst fills is counted

The range's bursts (`RangeFx`: a grenade's blast, a bullet's hit, the dust of a foot) with their particles'
size kept (the two entries before). Decided, and found on the way:

- **A particle's size is given at its end, and its birth as a share of that** (`RangeFx.swell_curve`).
  Smoke and dust burst out small and swell fast, then slowly; what is thrown and falls keeps its size; a
  spark is born larger and burns down. Until now every particle was drawn at its sheet's full size from
  its first moment to its last, whatever was set: a blast's smoke was 36 sheets of 4 m at once, a hit a
  spray of equal discs.
- **A blast's smoke is thrown out hard and stopped by the air, then let go** (a strong drag for the first
  tenth of its life, none after: `damping_curve`). A steady drag strong enough to stop the burst would
  hold the smoke down for good; the weak one there was let the puffs fly apart, each on its own.
- **Found: the engine flattens a burst's spread about the way it is thrown.** Thrown up, as every "flat"
  burst here was, it is a fan standing in one upright plane, a column when seen edge on; not a ring on
  the ground. The blast's "dust rolling out along the ground" had been that fan since it was written,
  and so had the dust of a landing. A ring is thrown along the ground (a level direction, a spread of
  180 degrees) and kept flat.
- **Smoke and dust are lumpy blots turned each its own way** (`_billow_texture`, a particle's `angle`):
  a round soft disc repeated is a pile of discs. Fire keeps the round glow.
- **The night's light is one thing for all of them** (`RangeFx.NIGHT_LIGHT`, `RangeFx.lit`): the smoke
  grenade's cloud, a blast's smoke and dust, a hit's dust and blood. Fire and sparks give their own light.
- **What a burst costs is counted, not guessed** (`tools/blast_shot.gd`): every sheet drawn alone on black
  as one faint layer added to the last; the picture's brightness is then how many sheets lie on each
  point, and its mean how many times over the screen is filled. One sheet's layer is measured first, for
  **this renderer turns dark colours darker than they are given**: its quick conversions between the
  screen's colours and light's do not undo one another at the dark end (a sixteenth comes out as 0.045,
  a thirty-second as 0.006, a forty-eighth as nothing). To remember when a very dark colour is tuned.
- **A burst is pictured in its own time**: the tool runs the game ten times slower than the clock
  (`Engine.time_scale`), a frame of the software renderer here taking tenths of a second, so "0.1 s
  after the blast" is 0.1 s.
- **Known and left:** a sheet is cut by the ground and by walls in a straight line where it meets them
  (softening that needs the picture's depth, which this renderer does not give a material cheaply).

## 2026-11-27 — A column is narrow at its fire; a marker keeps half its light; a fire's glow on smoke is painted

The last of the range's particles with their size kept (`WarDressing`, `AirFx`, the airdrop's smoke):

- **A column of smoke is narrow at its fire and widens as it climbs** (`WarDressing.puff_growth`: a
  quarter of its width at the foot, all of it at the top). It was written so and never drawn so: every
  puff was the sheet's 13 m from the fire up. Its puffs start up nearly together and nearly straight
  (`RISE`, `RISE_SPREAD`): thrown wider, they had drifted farther apart by the top than they were wide,
  a string of beads.
- **A marker's smoke keeps half the light that other smoke loses by night** (`RangeFx.signal_smoke`):
  an airdrop's red smoke is there to be found. By the night's full tint it would be a dark shape; left
  at its day's colour it glowed.
- **A fire's light on its own smoke is painted** (`WarDressing.smoke_ramp`): the fire's lamp lights the
  ground and the walls about it, not sheets that take no light, so by night the column's foot is given
  the fire's colour and the rest the night's.
- **A particle's sheet is 1 m and its size is the particle's** where a size is given in metres
  (`WarDressing`, `RangeFx.signal_smoke`, the hits' pool): one place to read a size, not a sheet's
  size times a scale.

## 2026-11-27 — A long gun is held out for its receiver to show; the right hand waits for a narrower view; a wall pulls a weapon by its own length

The carbine and the shotgun at the hip (`Viewmodel`, measured with `tools/hold_shot.gd`):

- **Held 8 and 6.5 cm further out and 1.5 cm higher** (`CARBINE_HIP_OFFSET`, `SHOTGUN_HIP_OFFSET`). The
  eye was over the middle of the stock: of the rifle's own length the picture held what is ahead of a
  point 10 cm behind its middle, a front half and a large sight; of the shotgun a plain dark beam. Now
  the rifle is in the picture to 20 cm behind its middle (behind its charging handle) and the shotgun
  to the back of its receiver and 7 cm of its stock's wrist above the weapon bar. Each butt is still
  behind the eye, on the shoulder (2 and 5 cm): nothing floats. What they cover of the screen is within
  a point of what it was.
- **The shoulders lean in after the gun at the hip only** (`hip_shoulders`, `CARBINE_HIP_LEAN`,
  `SHOTGUN_HIP_LEAN`): aimed, the arms are where they were. The lean is a centimetre more than the hold
  went out, the hold being higher too: the left hand's place stays 11 to 13 mm inside the arm's reach,
  as it was (5 mm, and the hand slides back along the barrel with every sway).
- **The right hand is not in the picture at the hip, and at this view it cannot be.** The weapon in the
  hands is drawn in a 64 degree upright view: the picture ends 0.62 m down for every metre ahead. A
  rifle's grip is 22 cm behind its middle and 18 cm under its sight; with the sight where it has to be
  at the hip (under the line of sight and to the right, out of the aim's way) the wrist is 23 cm
  under the line of sight and 18 cm ahead of the eye. It was 1.4 screens under the lower edge and is
  0.5 under it now (the shotgun's: 1.1 and 0.4). To bring it in at this view the rifle would be held
  another 20 cm out, its whole stock ahead of the eye and its muzzle a metre off, or as high as the
  middle of the screen. Shooters that show both hands draw the weapon in a narrower view of its own
  (about 50 degrees upright) from further off, and by itself, so that it cannot go into a wall.
  Here that is every hold, reload, sprint and hand's place done again for four built-in weapons and
  eight models of the list, and a second pass to draw. **Not done: the owner's choice**, and its
  natural place is the Unreal client (how 4.27 gives a weapon its own view is to be read there before
  it is promised).
- **A wall pulls a weapon back by its own length** (`muzzle_reach`, `wall_pull`): the pull starts when
  the wall is 5 cm ahead of the muzzle as the weapon is held at the hip and is all the way 30 cm
  nearer, in a straight line; it follows the wall at once and settles (`WALL_RATE`). Every weapon was
  pulled over the same 0.95 m down to 0.3 m, slowly at first: counted on the weapon's own points
  (`tools/hold_shot.gd`, `walls`), a shotgun 0.75 m from a wall had 16 % of what was seen of it in the
  wall (6 cm deep), at 0.6 m 40 % (10 cm), cut off where it went in; a marksman rifle's muzzle is 0.99 m
  out, beyond where the pull began. Now nothing seen of a weapon is in the wall at any distance from
  beyond its muzzle down to 0.35 m (the body's own width), for ten of the eleven models. A pistol
  stays up until the wall is half a metre off (it was half way down at 0.6 m); a long gun is down
  sooner than a carbine, as it is in a doorway.
- **The wall is looked for along the weapon's own line** (`barrel_line`: from where the barrel's line
  crosses the eye's plane, beside the eye and inside the body's width, to the muzzle, as the weapon
  is drawn), not straight ahead of the eye as it was. The weapon is to the right of the eye and under
  it: a wall across the way at a slant is nearer on that side than at the screen's middle (0.6 m
  from one slanting away to the left, a shotgun was in it to the hands), and a door's post stands
  beside the eye's line, not on it.
- **Aiming at a wall is refused by the same pull**, as before (`aim * (1 - wall)`): a shotgun cannot be
  brought to the eye with a wall nearer than 0.7 m, a carbine nearer than 0.55 m. The pull is measured
  from the hip hold whether aiming or not: measured from the aimed hold (nearer the eye) it let a
  half-aimed rifle into the wall.
- **Presentation only**: shots leave from the eye as the server sees them, wall or no wall.
- **Known and left:** the machine pistol of the list held as a long gun (`smg_02`) is held at arm's
  length, a small gun half a metre off: fully pulled it is still in the picture, and up to 7 cm of it
  is in a wall nearer than 0.4 m (as before). Its hold is its own job. The body seen from outside
  keeps its own measure (`NetPlayer.WALL_REACH_BODY`). The shotgun's wrist now shows at the hip without
  the right hand's thumb over it.

## 2026-11-27 — A weapon not in the hands is on the body; a soldier's fingers close round what he holds; the shotgun's butt is in the shoulder

Seen from outside (another player, a bot, the killcam, one's own back in the third person view):

- **A weapon not in the hands is carried where a soldier carries it** (`CarriedGuns`). It was nowhere:
  a soldier with a rifle had no pistol on him, and one with his pistol out had no rifle. Now the first
  long gun is down the back on the right, a second one (picked up) on the left, and the pistol in a
  holster on the right thigh. Each has its own side whichever is in the hands, so nothing changes
  sides when the other is taken up. With nothing in the hands (falling, under the canopy, down, in a
  seat) all of them are carried.
- **Down the side of the pack, not across the back.** The pack is on the middle of the back, 0.35 m
  wide and as deep: a gun across it would stand a third of a metre behind the spine. A long gun goes
  down the pack's side on its edge, the top against the body and the grip and magazine away from it,
  butt up behind the shoulder and leaning out over it a little, muzzle down; further out beside a
  larger pack and nearer the spine with none (`BACK_OUT`).
- **Each is the weapon's own model, as it lies on the ground**, fixed to a bone at its place with the
  body at rest (`SoldierModel._carry_rest`): the long guns to the upper back, as the pack is, the
  holster to the right thigh, so they lean, crouch and run with him. A model is built the first time
  it is carried in a place and kept: taking a weapon up and putting it away after that shows and
  hides it. Drawn to 80 m (a long gun) and 40 m (the pistol and its holster), throwing no shadow of
  its own, as the weapon in the hands throws none.
- **A soldier's fingers close round what he holds** (`BodyGrip`). The clips leave the hands open and
  flat (24 of the 33 key the fingers, 19 move them, none round a grip): a soldier aiming held his
  rifle between two open palms, the left one's fingers straight up beside the handguard. A pose step
  on the animated body after its clips now bends each finger's three joints towards the palm (the
  bones bend about their own Z, both hands: read off the skeleton), the right forefinger less, along
  the trigger guard; `RigCopy` turns the drawn body's fingers the same way, within the 8 m it copies
  fingers at all. With nothing in the hands they are as the clips leave them.
- **The shotgun seen from outside has its own hold** (`SoldierModel.SHOTGUN_CENTRE` and its hands). It
  was held as the rifle is but 6 cm further back, to bring its pump to where the rifle's handguard is:
  its butt, 4 cm longer behind than the carbine's, went through the shoulder and stood out behind it.
  Its middle is now where the rifle's is, the butt in the shoulder; the right wrist is behind and under
  its pistol grip, which hangs lower than the carbine's; the left wrist is under the pump, 10 cm
  further forward than on the rifle's handguard. Another 6 cm forward was tried: the butt comes to the
  shoulder's front, and the pump goes out of the left arm's reach.
- **A shotgun of the owner's list is the shotgun** in the hands seen from outside, pumped and loaded
  as it is (`NetPlayer`): it was drawn as the carbine.
- **Corrected:** the shotgun has a pistol grip under its receiver as well as a full stock (seen whole
  from its side, `tools/sight_shot.gd`). In the player's own view the right hand's place is on that
  grip, under the picture; nothing is missing from the stock's top. The entry before this one said its
  wrist showed "without the right hand's thumb over it": a wrong reading of the model.
- **Presentation only.** Which weapons a player has, and which is in the hands, is the loadout's
  (`core/net/loadout.gd`, already the server's); this only draws it.
- **Known and left:** the holster is a plain sleeve of three boxes, and no sling or strap is drawn;
  a weapon goes between the hands and the body at once, with no reach to the back or the thigh; a
  pistol of the list taken as the long gun is not put on the back; a light machine gun is still drawn
  as the carbine; lying down or in a seat the gun on the back goes into what is behind it.

## 2026-11-27 — Falling free is a skydiver's box position, not the standing pose tipped over

Seen from outside and from behind in the drop (`SoldierModel.fall`, set by `NetPlayer` as far as it
tips the body belly-down):

- **What was wrong:** the free fall was the standing pose rotated 1.2 rad forward: the arms straight out
  like a cross (the empty hands' "spread"), and the legs in the tactical idle's stance, one foot
  forward and one back, a walking stride on the air. Seen from behind, the way the player sees himself
  falling, it read as a man tripping, not falling.
- **Now the box position** (the stable belly-to-earth position taught to every skydiver, and the
  free-fall pose of the shooters the owner named): the chest arched back (`FALL_ARCH`), the upper arms
  out to the sides with the elbows bent and the hands beside the head (`FALL_RIGHT_HAND`, the elbows
  drawn out by their poles), the legs side by side (the idle without the stride, as lying down uses)
  with the knees bent about 100 degrees and the shins up behind (`FALL_RIGHT_FOOT` by the legs' own
  reach, the knees drawn to the front). It fades in and out with the tip (the canopy opening stands
  him up again).
- **Why reach targets, not a clip:** no licensed clip of a free fall is in the project, and a clip
  would fight the tip NetPlayer gives the body. Four places and two poles on the reach the soldier
  already has for the hands, and one more reach for the legs.
- **Presentation only:** how fast he falls and steers is unchanged (`NetPlayer`, the server's).
- **Known and left:** under the canopy the pose is as it was (the hands on the lines, the legs hanging
  in the idle's stance); there is no flare of the canopy before the ground and no rolling landing;
  the free fall's arms do not move to steer.

## 2026-11-27: the shade's plain fill on the compatibility renderer everywhere

The look tool's door and wall views in Riyadh at noon showed every wall out of the sun near black
(mean sRGB 31,20,9 against a sunlit street at 136,132,129), at tier 0 and tier 1 alike. A probe in
`tools/look_shot.gd` (a fourth word `probe` on `--wow-look-shots`) lit the same view three more ways:
no bounce light (11,10,7), three times the bounce (61,34,13), three times the ambient energy
(31,20,9: no change at all). So the sky's ambient light did not reach the shade on the desktop
either, the same fault the owner's phone showed on Nov 16. The plain shade fill already used on
phones (the fog's and the sky's colour, `SHADE_ENERGY` 1.0) is now used on the compatibility
renderer everywhere (`TimeOfDay.plain_shade_on(method, mobile)`), the only renderer this game runs
on. After: door wall 54,35,17, wall 57,38,19, sunlit street 145,140,134; same draw calls and frame
rate. Still wrong: the shade is too orange-brown and still darker than a real noon wall in shade.

## 2026-11-27: the parachute's flare

Under the canopy the body came down at a steady 3.5 m/s (7 with the stick forward) right into the
ground and stopped dead: no flare, the canopy level to the last frame. Now, from `FLARE_HEIGHT`
(5 m) over whatever is below, the sink eases to `FLARE_SINK` (1 m/s, at up to `FLARE_BRAKE`
14 m/s²), the speed across to `FLARE_ACROSS` (45 %), and the canopy pitches back up to
`FLARE_PITCH` (0.35 rad) as it does when both brakes are pulled. The step runs in
`NetPlayer.step` (the server's and the client's prediction alike, from the height under the
body); the canopy's pitch is drawn on every peer from the same height. Measured with
`tools/drop_shot.gd` in Cairo: 1.5 m over the ground 3.50 -> 1.74 m/s down, touchdown 3.50 ->
1.02 m/s. Still missing: the body hangs stiff under the canopy, no legs forward in the flare and
no knees bending or roll on touchdown.

## 2026-11-27: noon's shade brighter and cooler (per preset)

With the plain fill on (the entry above), a wall in shade at Riyadh noon still read 54,35,17 against
a sunlit street at 145: about 1:14 in linear light, where a real noon wall in shade is nearer 1:4
(the bright ground and the whole sky light it), and orange-brown. The fill is now data per preset:
`"shade"` (strength, SHADE_ENERGY 1.0 when absent) and `"shade_sky"` (how far its colour leans
from the fog's to the sky's blue, 0.5 when absent). `noon` and `noon_city` take 2.5 and 0.75. After:
door wall 77,54,33, wall 85,61,39, sunlit street 151,149,144, cover 136,125,112 (from 127); same draw
calls and frame rate. The other times of day are unchanged. Still wrong: the dark grime band at the
foot of the walls reads as a black stripe, and the facade texture repeats.

## 2026-11-27: the body through the parachute's flare

Under the canopy the body hung to the ground in the standing pose: the hands over the shoulders on
the lines and the legs in the tactical stance's stride, one forward, one back (knee 37 deg, feet
0.48 m apart). Through the flare (`SoldierModel.flare`, set from NetPlayer's eased flare, which
every peer works out from the same height) the hands now pull the lines down to the hips
(`FLARE_RIGHT_HAND`) and the legs' own reach (the free fall's TwoBoneIK3D, `legs_pose(fall, flare)`
picks whichever is further on) puts the feet together a little ahead with the knees bent
(`FLARE_RIGHT_FOOT`, `FLARE_RIGHT_KNEE_POLE`): knee 54 deg, feet 0.18 m apart. On the ground the
flare eases out over 0.4 s, so the knees give under the landing. Still missing: higher up under
the canopy the legs keep the walking stride, and there is no roll on a fast landing.

## 2026-11-27: the dust at the foot of the walls, light, not soot

With the shade brighter, the band at the foot of every wall in shade read as a near-black stripe:
in the Riyadh door view, right of the door, 49 sRGB at the foot against 66 above (0.74). The
band multiplied the plaster by `grime_color` 0.62, 0.5, 0.38 (and a contact shadow of 0.35 in the
last half metre), soot rather than the sandy dust a desert town's walls carry. Now 0.82, 0.72, 0.58
and 0.2: the foot reads 58 against 66 (0.87), still a dusty band, no longer a stripe. Same draw
calls, frame rate unchanged.

## 2026-11-27: hanging in the harness under the canopy

Higher up under the canopy the legs kept the tactical stance's stride (knee 37 deg, feet 0.48 m
apart, one 0.31 m behind the other), as if walking on the air. Now, while the hands are on the
canopy's lines (`_on_lines`, from the replicated chute state), the legs' own reach hangs them side
by side under the hips with the knees a little bent (`HANG_RIGHT_FOOT`, `HANG_RIGHT_KNEE_POLE`):
knee 30 deg, feet 0.22 m apart. It eases in as the canopy opens (0.4 s) and hands over to the
flare's landing legs by the flare's amount (`legs_pose(fall, flare, hang)`). Still missing: no roll
on a fast landing; the arms stay straight up on the lines (no steering pulls left and right).

## 2026-11-27: a second look at the plaster against its repeat

The walls read one plaster texture by world position every `metres` (2-2.2 m), so a long wall was
the same 2 m pattern over and over (its cracks and stains in rows). `building.gdshader` now reads
the plaster a second time, turned 37 degrees and at 0.73 of the scale, and blends it in through
slow patches of the wear noise (`second_look` 0.8). Measured on the textures themselves
(`tools/tile_repeat.py`, the shader's formula on the CPU with the real wear noise): tile-to-tile
correlation along a 12-tile wall 1.000 -> 0.352 (grey_plaster_03) and 0.431 (clay_plaster). Two
more texture reads per wall pixel; same draw calls. The normal and AO maps still repeat (the
relief's light and dark), and the brick patches keep their own 3 m repeat.

## 2026-11-27: steering pulls under the canopy, the canopy turned about the risers

Under the canopy the hands stayed up on the lines and the canopy level whichever way it went.
Now the line on the side of a turn is pulled down (`SoldierModel.steer`, `STEER_PULL` 0.4 m) and
the canopy banks into it (`NetPlayer.CANOPY_BANK` 0.22 rad), from `NetPlayer.steer_pull`: the
body's drift sideways (a full pull at CHUTE_SPEED) and its turning (a full pull at 1.2 rad/s),
both from what every peer sees (`_move_seen`, `_yaw_seen`), eased. Measured (soldier_preview,
drop=chute steer=1): the right hand 1.84 -> 1.47 m up, the left still at 1.83. The canopy (and
the flare's pitch, from the block before) now turns about where its lines meet over the
shoulders (`CANOPY_PIVOT`, 1.55 m): turned about the feet it carried the lines' ends 0.3-0.5 m off
the body. Still missing: the body does not swing out under a banked canopy; no roll on landing.
(A net suite run once failed "the passenger goes where the car goes (0.2 m)"; it passed on the
rerun and touches nothing here: a timing flake to watch.)

## 2026-11-27: the relief and AO take the plaster's second look too

After the albedo's second look, the plaster's relief (normal map) and AO still repeated every
2-2.2 m: on a sunlit facade the light and dark of its cracks lay in rows. They now read the same
turned, rescaled second sample by the same wear-noise share; the turned relief's slopes are turned
back by the transpose of the turn, so the light still falls the right way. Measured with
`tools/tile_repeat.py`: tile-to-tile correlation of the normal map 1.000 -> 0.386 / 0.388 and of
the AO 1.000 -> 0.379 / 0.403 (grey_plaster_03 / clay_plaster). Two more texture reads (four in
all for the second look). In shade the change is hardly seen (the flat fill shows little relief):
0.1-0.3 % of the door and wall views' pixels moved by more than 6/255, 4.7 % of the sunlit street.
Still repeating: the brick patches' own 3 m texture.

## 2026-11-27: the body swings out on its lines in a turn

With the canopy banked into a turn (the block before), the body still hung plumb under it. Now it
rolls with the canopy, `BODY_SWING` 0.22 rad at a full pull, about the risers (`body_swing(pull)`:
the roll and the feet's shift that keep the shoulders where the lines meet), so in a right turn
the feet swing out 0.34 m to the left and the head leans into the turn; drawn from the eased pull
every peer already works out. Still missing: no roll on a fast landing. The net suite's "the
passenger goes where the car goes" failed again once (the car moved 0.1 m in its second of
driving) and passed on the rerun: a flake in the car's start, now seen twice today; to look at.

## 2026-11-27: each house its own fallen-plaster patches; the net suite's flakes

The patches where plaster has fallen off (and the bricks under them) were read from one wear
noise by world position, so every house had the same patches at the same place, again every
`wear_metres` (11 m) along a street. The noise is now read from a place set by each house's own
tint (vertex colour; `_building_tint` differs per house), and the brick texture shifted with it.
Measured on the noise itself (40 pairs of city tints): the correlation of two houses' patch
layouts at the same place 1.00 -> 0.08. No extra texture reads.

The net suite's "the passenger goes where the car goes" failed twice today (the car moved 0.1-
0.2 m in its second of driving) and passed on reruns. Five runs in a row did not repeat it; the
check now says where the car is, its speed and whatever is within 5 m ahead of it, so the next
failure shows whether something blocks the car. One of those five runs failed another check
once: "its tracer comes down on the ground 35.3 m out, short of B (60.0 m)". Both are left open.

## 2026-11-27: a hard landing pitches forward with a hand down

A landing from any height was taken by the knees alone, the body upright (tools/land_shot.gd, a
5 m drop at 10 m/s: deep in the knees, the chest leaning back). From `LAND_HARD` (7 m/s down, all
of it 3 m/s past, `hard_landing`) the body now pitches forward `LAND_LEAN` (0.35 rad) and the left
hand goes down on the ground ahead (`LAND_HAND`, through the same brace the prone drop uses),
over the landing's own `land_curve` (down at once, back up by 0.6 s): a three-point landing. It
is drawn from the fall every peer sees (the drawn body's own drop, `_fall_seen`), not a new state.
A jump's landing and the flared parachute's touchdown (about 1 m/s) are below it. Still missing:
a real forward roll on the hardest falls, and the fall's damage is not shown in the body.

## 2026-11-27: a leg-breaking landing stays down

A landing fast enough to break a leg (`cfg.fall_fracture_speed`, 10 m/s: a drop of about 5 m, the
Unreal rules' fracture) was drawn as any hard landing: down and back up by 0.6 s, as if nothing
broke (tools/land_shot.gd, a 6 m drop at 10.7 m/s: standing again at 0.5 s). Now the body stays
crumpled on its knees, pitched forward with the hand down, `LAND_BROKEN_HOLD` (1.1 s) and comes up
over `LAND_BROKEN_RISE` (0.7 s) onto the limp the broken leg already gives (`broken_curve`, from
the fall every peer sees). The damage and the fracture themselves are the server's, unchanged.
The match suite's "a team's UAV sends its bot to see its nearest enemy" failed once (state 0) and
passed on two reruns: a third rare flake today, with the net suite's two.

## 2026-11-27: the three rare test failures

- Net suite, the tracer: "its tracer comes down on the ground 35.3 m out, short of B". The lane
  was chosen clear along the line of sight and 3 m above it, but the slowed bullet falls 1.8 m
  below that line, and the four technicals are parked somewhere else every match (Range.
  `_place_vehicles`, vehicles on the world's physics layer): one parked in the lane under the line
  took the tracer on its roof. The lane must now also be clear 0.5 m above the ground.
- Net suite, the passenger: the car moved 0.1-0.2 m in its second of driving, twice today. Most
  likely the same cause (a technical parked ahead of the car; the check now names what is within 5
  m ahead, and its runs since read "clear"); the car section now moves every other vehicle within
  60 m of the car 150 m off first. This checks the car, not them.
- Match suite, the UAV: "state 0, 1 UAV reports": the UAV told one bot, not the one checked. A
  dead bot is told nothing; once in some twenty runs it had been killed by then (inferred: the
  check now prints whether the bot is alive, its target and the distances). The check now waits
  for the bot to be alive and gives it full health first.
These are fixes to the tests' setup, not to the game: the game was right each time. Proved by runs
in a row: net 4 of 4 and match 4 + 16 earlier of 20 with 0 failed; the failures were rare (about 1
in 6 to 1 in 20), so a longer record is still wanted.

## 2026-11-27: the open houses' walls face out

Riyadh's street view showed a house's parapet, rain spouts and upper windows floating in the air
with the sky under them (a third of the patch under the parapet sky-blue, in every picture taken
today). A ray from the camera met solid wall there (`tools/look_shot.gd` probe: Riyadh building 269
at 44 m): the walls were there, not drawn. `_extrude_open` (the houses one can walk into) wound
its outer walls from p to q, the way `_extrude`'s faced inward until Oct 31 (its comment): from
outside the street saw only the inside faces, up to the ceiling, lit as rooms, and above them
nothing; from inside, the outer plaster. Its walls are now wound as `_extrude`'s
(`CityMap.open_wall`), the inside faces the other way. Collision is two-sided and unchanged.
After: the sky-blue share under the parapet 0.31 -> 0.01, in the street view and from 16 m.

## 2026-11-27: inside the open houses, the rooms seen as rooms

Pictures from inside Riyadh's open house 269 (new look_shot probe views, eye 1.6 m, facing its
north wall with the doorway and its south wall): before this afternoon's wall winding fix the
rooms showed the outer plaster (dark, the street's lighting); after it, the inside faces, lit as a
room (the view's mean 73,55,38 -> 128,102,74). The street's fallen-plaster patches still showed on
every room's walls, bricks and all; `bare` and its rim in building.gdshader now take the vertex
alpha (outside 1, inside 0), as the streaks and the dust already did: the room walls plain
plaster (detail contrast on the north wall 4.5 -> 2.3).

## 2026-11-27: the falcon (docs/IDEAS.md 1), first playable

- X (NetInput.FALCON) releases it where the look meets the world (the ground under it when the
  look is at the sky), within 120 m. It flies out at 22 m/s, then circles 28 m up, 12 m round,
  soaring at 11 m/s (at 22 m/s a 12 m circle asked a 76 degree bank) for 20 s; it may go again
  90 s after it went. Numbers are a first guess, to tune by playing.
- The server alone decides what it sees: every second round its circle, the enemies standing
  within 40 m of the point with a clear line from the bird to their chest (no roof, no wall, no
  smoke). Their places go only to the owner's side (`rpc_id` to those peers; the other side is
  never sent them) and to that side's bots that are not fighting (as a UAV's sweep).
- Everyone gets one message per falcon (who, from, to, the server tick); the flight is a function
  of time, so each client flies it with no more traffic. A client flies it at its view time
  (the server's tick minus the interpolation delay, as it shows the players), so a shot aimed
  where the client sees it is judged by the server where it was at that time: first try, it
  missed by 1.0 m (the bird flown at the client's own now); with the view time, B's first shot
  brought it down.
- A bullet within 0.6 m of its middle brings it down (one hit). Only the other side's bullets.
- Drawn as a simple procedural bird (FalconModel: long pointed swept wings, dark brown above,
  pale below, beating on the way out, soaring and banked round the circle). Its cry is made in
  code (no recording, nothing to license).
- Not yet: a touch button for the phone, bots releasing it, a falcon's shadow on the ground,
  a better model (Unreal).

## 2026-11-27: the falcon on the phone, and the bots' falcon

- Phone: a falcon button beside the pills (TouchControls "falcon", drawn as a falcon seen from
  below); while it rests the bird is dim and an orange ring fills back round over the 90 s.
- Bots: going to see where an enemy was heard or reported, 25 m off or more, a bot sends its
  falcon ahead (the same press as a player's, looking at the place; the server decides). First one
  8-40 s into its life, then the rest and 5-30 s more. Its reports go to its side's bots (as a
  player's). Like a player's, it goes where the look meets the world: in the bot test a wall 19 m
  short of the place, and the place was still under its watch (40 m).

## 2026-11-27: the haboob (docs/IDEAS.md 2), first slice

- Once a match, 180-420 s after the server starts (nobody knows when; --wow-haboob=S forces S,
  --wow-no-haboob none; test worlds get none unless asked), a wall of sand crosses the play area
  from a random side at 10 m/s (a real haboob comes at 30-50 km/h). Its front starts 60 s out
  from the map's edge (seen and heard a minute ahead), the map stays in it 60 s after it has
  crossed, then it clears over 30 s. First numbers, to tune by playing.
- HaboobSim (core/net) is a function of the time since its start: one message (way, start point,
  span, server tick) and every client places the front alike; a client times it at its view
  time, as the players and the falcon. Joiners are sent the one on its way.
- Inside: sight 15 m (the fog at 0.2: 95% dust at 15 m) for players; for bots the server scales
  their sight to 15 of their 75 m and their hearing to 0.3 (AiSenses); the falcon sees nothing
  through it. The world's sounds go through a low-pass (1.4 kHz) and -8 dB on SFX (an amplifier:
  the bus volume is the player's setting); its roar (brown noise and gusts, made in code) grows
  from the first sight of it. The minimap shows its front as it comes and dims inside.
- The wall is a 4000 x 350 m quad with a noise shader (heaps along its top, dark folds and foot),
  its own haze instead of the scene's fog: under the thin desert fog it read as a pale overcast,
  not a wall. As it nears the light goes orange and dim before the air thickens: at 12% of the
  dust a minute ahead, the near houses were washed pale.
- Not yet: the sun disc and sky behind the wall are not darkened; no sand blown along the ground;
  a bot outside looking in sees as far as outside (only its own place counts).

## 2026-11-27: the haboob's gusts, its sand and its sky

- Gusts: HaboobSim.gust(t), two slow waves (7.3 s and 3.1 s), thin the dust by up to 40%:
  sight opens to about 39 m in a full gust and closes to 15 m, the same moment on the server, every
  client and for the bots (it is in density_at). The sounds' muffling is full by two thirds of the
  thick of it, so a gust lets a little through.
- Inside: sand streaming past low along the wind (420 thin crossed streaks, CPU particles: the
  phones and the compatibility renderer alike) and dust clouds driven through (36 soft quads),
  both as thick as the air; the sky's light down to 45% as it comes over.

## 2026-11-27: the heirloom (docs/IDEAS.md 4), first slice

- From 45 (BalanceConfig.retire_age) a warrior may retire (his character sheet: "Retire and train
  your heir", a second press to be sure). His record becomes an heirloom: name, years served,
  kills, matches, level, the in-game year, his marksmanship and tactics, and the long gun the
  lobby starts him with. Retiring again gives the same record (its id is his).
- His heir is made on the creation screen as any new warrior (18, the same rules), told whose
  heir he is: +10% of what his teacher gained over the start in marksmanship and tactics, at most
  +5 each (heir_skill_share, heir_skill_max), the engraved weapon (the lobby starts him with it),
  the heirlooms his teacher had, and the line before him (at most 12 of each). He takes it once.
- Engraving: "name · years served · kills · year", shown on the sheet (Heirlooms) and under the
  weapon in the lobby's loadout. Kills and matches are now counted on the character from the
  server's match results.
- Saves: schema v4 (migration v3 -> v4: serving, nothing handed down); every heirloom checked
  when loaded (names by NameRules, skills capped, one copy per id).
- The online character is still the local one (as the match experience is): Lineage is pure
  rules on CharacterData, ready for the backend that will own characters; until then a client's
  record of its kills is its own.

## 2026-11-27: the caravan (docs/IDEAS.md 5), first slice

- Free play on a town or a city (not a team match), once, 60-180 s after the server starts
  (--wow-caravan=S, --wow-no-caravan; none in test worlds unless asked for): four loaded camels at
  a camel's walk (1.6 m/s, 4.5 m apart) along the streets from a street point to the furthest one
  in the play area, with three guard bots beside them.
- The guards fight only who has attacked the caravan (hurt a guard, or touched the lead camel
  while it is guarded); a guard down stays down. Its guards down, whoever reaches its lead camel
  (3 m) stops it: its cargo is his (250 experience) and he is hunted: for 60 s the server sends
  everyone his place every second (red on every minimap). Those within 30 m of the lead camel
  when it arrives, not its enemies, are paid for the escort (150).
- Payments are server decisions with a transaction id per caravan, player and kind
  ("caravan:<id>:<kind>:<peer>"): the server pays each once, and the character keeps the ids it
  has taken (CharacterData.take_payment, the last 200), so a payment told twice is taken once.
- CaravanSim (core/net): the road every 4 m on the ground, the lead's distance along it walked by
  the server; clients are told the road once and its place every 2 s (and at once when it
  arrives or is raided), and walk it on between.
- Camels are simple procedural models for now (pacing legs, a load and bags), no collision.

## 2026-11-27: the caravan's camels solid, its guards at their posts, its sounds

- Each camel is solid on the server and every client (an AnimatableBody3D on the world layer: a
  capsule along its body, a box for its legs so no one walks under it), moved with the caravan's
  place each tick. Bullets stop in it too (cover, and the flesh impact). A player running at its
  side stops against it (net test: 0.88 m from its middle line).
- Guards go straight to their post beside their camel (2.5 m out), hurrying when more than 4 m
  behind, with no waiting there (on patrol they waited 2-5 s at each post and fell behind).
- The camel model: a dromedary's proportions (a 1.9 m barrel on legs as long with knees, a deep
  chest, the hump at 2.3 m, a neck that dips then rises, a saddle frame of wood over a blanket);
  legs pace with the knee bending as each comes forward. The lead camel's bells ring with its
  steps; each camel grunts every 9-22 s. Both sounds made in code (nothing to license).

## 2026-11-27: the town that remembers (docs/IDEAS.md 6), first slice

- Each 100 m quarter of a town or city keeps a standing, -100 to +100, starting at 20 (calm).
  In free play (not a team match) a player's shot there costs 0.4, a killing 6, a caravan's guard
  10, a raided caravan 30; a caravan brought in safely gives 15; a quarter quiet for a minute
  mends 2 a minute up to 40. Moods: hostile at -50 or less, wary at -15 or less, friendly at 40 or
  more, else calm. First numbers, to tune by playing.
- The standing is the world's (everyone's deeds together), owned by the server: it changes it,
  sends the changes every 2 s (everything to a player joining), and keeps it with the world in
  user://world/districts_<map>.json (versioned, written to a new file then swapped; checked when
  read: another map's or a newer version's is not read, values capped). Tests' worlds do not
  load or save it (--wow-districts to ask for it).
- Effects now: townsfolk keep out of hostile quarters (their stalls and benches too, and they do
  not linger there) and stroll where it is most peaceful; entering a quarter whose mood is not
  calm (or calm again) the HUD says so with the place's name; the minimap colours hostile and
  wary quarters red and friendly ones green.
- Not yet: shutters and shut doors, a busier market in friendly quarters, a memory per player.

## 2026-11-27: the camels made more natural (the owner: "the camels in the picture are not natural")

- No free, licensed, rigged and animated dromedary was found (the free ones are static and need a
  Sketchfab login; the rigged, animated ones are paid, 8-50 USD: the owner's decision). Until then
  the camel is built from smooth lofted shapes (Loft: runs of elliptical cross-sections, smooth
  normals, closed ends) instead of balls and rods: a barrel body with a deep chest, one hump, the
  neck dropping forward and curving up to the head, a muzzle, ears and eyes, legs thin below the
  knee and broad at the thigh, soft pads; a blanket draped over the hump, a low wooden frame, a
  soft sack either side; a deeper tan coat (the pale one read white in the noon sun); gentler
  knees (0.42 rad) and swing (0.26), the head nodding with the step.

## 2026-11-27: navigating by the stars (docs/IDEAS.md 7), first slice

- At night (the night presets) in free play, without a compass, a player more than 25 m from the
  nearest street lamp starts to lose his place, fully at 50 m (SkyNav.lost; a town's lit middle
  counts as a lamp 60 m round; the open desert has none). Lost, the minimap keeps the streets
  round the last place he was sure of, north up, with no arrow (a dashed ring and a "?"), and the
  compass band and the place name fade out; the HUD says it once, and again when he is back in
  the light. Team matches are not touched.
- The sky to find the way by (NightSky, clear nights only): the pole star, a bright point with a
  glow over north, 25 degrees up (Riyadh's latitude), not moving; the moon where the night's
  light comes from, so its shadows agree. SkyNav also places any star and a full moon by the
  in-game hour (east at 18:00, south 65 degrees up at midnight, west at 06:00) for later.
- A compass (item.compass, 0.15 kg, in the character's inventory) keeps the place and the band.

## 2026-11-27: the town that remembers, on its shops

- The shops' roller shutters (the modern Gulf cities: Olaya, Jeddah's Hamra, Abu Dhabi) now
  follow their quarter's mood: of each hundred bays, all are shut where the quarter has turned
  hostile, 70 where it is wary, 40 where it is calm (as before), 12 where it is friendly. Every bay
  a shutter can cover is kept (CityMap.shutter_bays) and one multimesh a model holds them all, the
  shut ones first (visible_instance_count): set_shutters rewrites them when the memory changes
  (clients when told, the host when it sends).

## 2026-11-27: a compass to find; the caravan's driver

- In free play on a town or a city the server lays 3 compasses (KIND_COMPASS) in open houses
  (the map's own order, the same each time), lying until taken. USE takes one; a player who has
  one leaves the rest. The server tells his client, which puts item.compass on his character for
  good (saved): at night he does not lose his way.
- The caravan has a driver: a man of the town in its dress (Townsfolk's look), walking at the
  lead camel's head on its left, its halter rope in his hand; drawn on the clients only.

## 2026-11-27: "higher than GTA 6": compare and close the gaps this engine can close

- The owner asked for graphics above GTA 6. Honest bound: GTA 6 is a ray-traced, hand-built
  photoreal world on current consoles; this test bed is Godot gl_compatibility on a Metal-2 Mac
  (no SSAO, SSR, GI or volumetrics here), and photoreal art is Unreal's job (section 0). What we
  do here: compare our pictures with what makes that class of city look alive, and each block
  close the biggest gap the compatibility renderer can close, with a before/after picture.
- First gap: the windows were black glass. Now every pane has a room behind it drawn by the glass
  shader (interior mapping, as the big city games do): the ray from the eye is followed into a box
  a little wider than the window (floor under the sill, back wall 3 to 5 m in, ceiling with a
  lamp, a sofa's back and a picture by the window's number, darker inward and in the corners),
  drawn as the glass's own light by day and dark at night (the lit ones are lit_windows'). The
  pane's size in metres rides in its UV2 (CityMap._opening_at); estimating it from screen
  derivatives was tried first and shimmered.

## 2026-11-27: ambient occlusion from the depth buffer (graphics block 2)

- The owner: "you can do better with what there is". The look pictures showed the walls standing
  on the ground as if pasted on, nothing shaded where things meet. The compatibility renderer has
  no SSAO, so the game draws its own: env/ssao.gdshader on a quad fastened to the player's
  camera (AoOverlay), reading the depth buffer: 8 samples on High, 12 on Highest, off on Low and
  Medium (Quality.TIERS "ao"; `perf_off` "ao" turns it off to measure its cost).
- Drawn as black at the occlusion's opacity: blend_mul under gl_compatibility took the whole view
  nearly to black even multiplying by white. One spiral of samples for every pixel (turned per
  pixel it cross-hatched every outline, and there is no blur pass); occluders counted only within
  one to two radii in depth (a nearer house's outline darkened the far house along it); faded out
  from 27 to 45 m (beyond that it only drew lines along the far corners); nothing nearer than
  1.2 m (the weapon in hand) counts.

## 2026-11-28: finishing one thing at a time; gunplay first

- The owner, Nov 27: "the game is weak" ... "close them one by one". The order: gunplay, the
  player's movement, the soldiers' look, Riyadh's look, the phone at 30 fps; nothing new until
  these are closed, each closed only with a picture or a clip that shows it.
- tools/gun_clip.gd: the same course every run in Riyadh's lane (a burst from the hip, three aimed
  shots, a reload) under the movie maker, or one still (`,still,name,seconds`).
- Seen in it and fixed: the ambient occlusion (block 2) printed copies of a barrel's outline on the
  wall behind it (a fixed spiral of samples, no blur): occluders now count only within a third of
  the radius in depth of the point (touching it). Bullet marks were 6 cm soft grey smudges, hard
  to see at 8 m: now a 13 cm crater (dark pit, shaded crater walls, a ragged ring of knocked-off
  plaster, chips, a normal map so the sun catches its lip), each its own size.
- The reload's cant (ReloadAnim.TILT) now turns the long guns about their butt (Viewmodel.BUTT,
  36 cm behind the weapon's origin, which is half a metre ahead of the eye) instead of about that
  origin, and lifts them 7 cm instead of 20: turned about the origin and lifted, the stock swung
  up before the eye and filled half the screen through the whole reload (seen in the gun clip).
  Pitch 0.18 -> 0.3 so the magwell still comes up into sight on the phone's wide screen
  (tools/reload_strip.gd at 1280x562: the left hand and magazine in sight at 0.3-0.7).

## 2026-11-28: Riyadh's look, first pass: clouds over the city noon, tufts of many colours

- The cities' noon sky was one flat blue (the downloaded panoramas are pure skies; the sky library
  is not reachable from this workspace to fetch a cloudy one). hazy_sky.gdshader now lays a cloud
  deck over the panorama: a tiling noise (TimeOfDay.cloud_noise, FastNoiseLite, made once) on a
  flat deck, `clouds` of the sky covered (noon_city 0.42; every other preset none), lit from the
  sun's side, darker away from it, a bright rim towards the sun, thinning into the haze. No TIME:
  the sky's light is worked out once.
- Every grass tuft was the one yellow: CityMap.grass_colours gives each its own by where it is
  (the same every run): straw of every shade, a fifth grey-green, some bleached, some dark.

## 2026-11-28: old paving wears in the ground shader, not in new textures
- The owner said the paving looked like one tile repeated. The fix is in `ground.gdshader` (`variety`):
  stone shades, missing and cracked stones, drifts and trodden lanes from the noise the shader already
  samples, so no new texture memory (phones) and no new assets to license. Asphalt and sand keep 0.

## 2026-11-28: generated textures are calibrated, recorded and only used where they fit
- Gemini pictures are exposed like photos for the eye, far brighter than a scanned albedo: every set is
  scaled to the mean brightness of the scanned set it replaces or stands beside (`make_pbr_set.py --match`),
  and a test keeps it within 10 %. Provenance (prompt, source hash, date, account) is in docs/ASSETS.md; the
  visible mark is removed only to make the picture tile, SynthID stays.
- Painted door and shutter panels wait for door UVs rather than being stretched over the world-mapped wood.

## 2026-12-04: movement gaps closed (stage 2)

- Wind reaches the online body. The server owns one wind (`Range._wind_now`, a Wind field stepped by tick,
  held for 120 ticks so a predicting client is wrong only at a change) and sends it with each player's own
  state (after the ack). The body takes it out in the open only (a ray 12 m up from the head finds a roof):
  up to -32 % speed into it, +6 % with it, 1.6 x sprint effort into a full gale. Dust follows the same wind.
- Swimming replaces "put on the bank" (`NetPlayer.swimming`, `BalanceConfig.swim_*`, `drown_damage_per_sec`):
  deep-water polygons of a city (`CityMap.in_deep_water`) count as depth > 1.2 m (the maps have no depth).
  42 % of a run, lying for hit boxes, only the movement and USE buttons, 5 stamina/s (40 % of it treading),
  drowning at 0 stamina costs 10 health/s (our number, PROJECT_NOTES.md gives none): 20 s of breath, then 10 s.
- The roll after a fast landing (6 m/s down or more, 2.5 m/s along the ground, short of the 10 m/s that breaks
  a leg) is presentation only: damage and speeds keep the owner's numbers.
- Stamina effort reads `BalanceConfig.surfaces` and the climb's `uphill_stamina` (was a guessed 1.25).

## 2026-12-29: the Unreal client on 5.9, on an Apple Silicon Mac

- The owner has a new Mac (Apple M3 Max, 36 GB) and Unreal Engine 5.9: `unreal/` moves from 4.27 to 5.9 on
  the branch `unreal-5.9`. 4.27 is no longer kept building.
- Xcode 27.3 is on the Mac, newer than the 26.1.1 Epic recommends. The engine's own `Apple_SDK.json` allows up
  to 27.9 and the project builds with it, so it stays.
- The GitHub repository is public: Epic's template content (the mannequins) may be used in the game but not
  published as source files, so it is never committed here.
- **The soldier's motion is recorded, not remade:** the test bed bends its bodies with code (IK, layers), so each hold's
  poses and gaits are recorded from it as plain clips and played in Unreal. Change one there, run the two scripts again.
- **Lumen without hardware ray tracing:** the game ran out of graphics memory three times when another program (a language
  model, over 20 GB) shared the 36 GB. Software Lumen and a 1500 MB texture pool use less.

## 2026-12-30: unseen means unseen for long enough

- The Unreal story's stealth steps were lost the moment a sentry's eyes met the player: a simulated player lost all five of
  them, three tries out of three, within three seconds of their beginning. A sentry now makes him out little by little
  (`Wow::Ai::Notice`): 0.6 s from close by, up to 5 s at the end of its sight; running shows him sooner, standing still later;
  footsteps alone only turn its head; out of sight he is forgotten in 6 s. From a third on it looks to where he was. The
  screen shows how much and on which side. Full is seen, and the mission is lost as before.
- The sight itself is every bot's own (ranges, cone, night, rain, crouching), and once it has him it fights as every bot
  does: only the first glance changed, and only for the sentries of a step to be done unseen.
- A stealth step's first 3 s count for nothing: they are for reading it and getting down.

## 2026-12-30: cars go up, fruit rolls, and neither is in anyone's way

- The owner asked for parked cars that blow up after ten shots, and for the street's vegetables to spill when a grenade goes
  off by them, without anyone treading on them. The Godot version has neither, so there were no numbers to keep.
- **A car takes ten shots** (`Wow::CarHarm`), whoever fires and with whatever: a shotgun's shell is one shot, not eight. It
  smokes from the fifth and burns from the eighth, so that whoever hides behind it is warned. Its blast is the grenade's
  own (150 at 1.2 m, nothing past 7 m), so no new number of harm came in. A grenade counts for ten shots beside it, for fewer
  further off, and so does one car for the next: a row can go up one after another, but one car alone does not set it off.
- **The server counts and decides**; `AWowGameState::BurntCars` keeps where each stood, so that whoever joins later finds
  them burnt out. The shell stays where the car was and still stops bullets: cover is not lost, only dangerous.
- **The fruit is each machine's own and only seen.** It has no collision: nobody is held up, no bullet stops at it, no bot
  sees it. What lies in a walker's way rolls aside before his foot. The emptied stall keeps its shape for cover.
- **The picture's numbers are one layer over the levels' own** (`Fx/WowPicture.h`, `Config/DefaultGame.ini`), not baked
  into them: seventeen levels need not be saved and sent again (457 MB) each time a number changes.

## 2026-12-30: the picture's levels, and who chooses them

- **Five levels** (low, medium, high, ultra, cinematic) in `Config/DefaultScalability.ini`. The lowest keeps the sun's shadow:
  without it cars and people float, and a player on a weak machine would miss the shadow that gives an enemy away.
- **The game fits itself by its own frame**, not by the engine's benchmark, which gives the same number for everything on
  Metal. In the menu, the first time, it draws at High and 75 % for 3 s, takes the time of the frame and of the graphics card,
  and reckons (`Wow::Machine::Fit`, tested without the engine) the highest level that still gives 60 a second. It is done once;
  the player's own choice is never touched after that, and a button on the page does it again.
- **"Hold the frame rate"** is the engine's dynamic resolution, down to half and no further. It is off until fitting or the
  player turns it on, because a picture that softens by itself should have been asked for.
- `r.Nanite.MaxPixelsPerEdge` is refused by the engine in a level's list, so `UWowUserSettings::ApplyGame` sets it.

## 2026-12-30: lamps on the walls of dark streets

- The maps' own lamps stand where OpenStreetMap or the district's plan has them: far apart, or in no lane at all. Three times
  the light helped only under them, so the light was not the fault: there were too few.
- **Each machine adds the same ones by itself** as the map opens (`AWowStreetLights::FillDarkStreets`): where a street's point
  is dark and a plain wall is near, an arm lamp at 5.2 m, no two nearer than 26 m. 133 to 281 in a city, in 8 to 16 ms, once.
  No level is saved again (LFS), nothing goes over the network.
- **They are only seen**: no collision, no bullet stops at them, no bot reckons with them. They cannot be shot out; if that is
  wanted one day the server must keep them.
- Only the nearest really shine (10 to 48 by the shadows' level). At night the bright parts are drawn in further
  (`NightLights`), or else the ground under a lamp burns out while the lane behind it stays black.

## 2026-12-30: signs, clothes and the weather on them

- **What a sign or a bill shows is a photograph.** The first signs carried little drawings (a glass of tea, a palm); the owner
  saw at once that somebody had drawn them. A board is a photograph beside its name now, a bill is laid out as a printer would,
  a wall's advertisement is a photograph copied in nine flat colours as a painter does it, and the boards' wood and iron are
  scans. Only CC0 and public domain, each looked at, each in docs/ASSETS.md: 42 of them, one sheet of 4096 px, no more memory.
- **Weather is one set of numbers for every material** (`/Game/Fx/MPC_Weather`: wet, rain, dust, `Laid`, wind). `Laid` is the
  sand that has settled: a full storm covers everything in 45 s, hard rain washes it off in 30, feet and brooms in 15 minutes.
  Each machine reckons it from the match's own weather, so nothing is sent.
- **Cloth hung by its upper edge goes where the wind goes**: it hangs in calm, lifts in a gale, and moves less when it is wet.
  It is reckoned at each corner in the shader, not simulated: hundreds of pieces cost nothing on the processor, and the price is
  that they pass through a rail behind them in a storm.
- **Between the houses a fair day's wind counts for 55 %** for what hangs there. The rules' wind, which bends a bullet, is
  untouched. With the full number washing flew on a sunny day as in a storm.
- **A roof keeps things dry**: each shape says how much of a roof is over a part of it (`kit.py`, `shelter`).

## 2026-12-30: people and soldiers in the weather

- **Hair is locks on cards, made by the tailor** (`Tools/people/locks.cpp`), not the avatars' photographed hair: that was pressed
  flat, white where the light had been, and one shape for all. A head's look comes from its avatar and its face's number.
- **One shader for everyone's clothes** (`Shaders/WowPeople.ush`): what is worn says how much it drinks (cloth 1, steel 0), and the
  numbers of `MPC_Weather` do the rest. `Tools/weathered.py` puts it between a master material and its outputs, so the soldier's,
  the weapons' and the faces' importers each call it and none of them knows about weather.
- **Wet cloth throws back about half its light**, a little more where it is dark already. A steeper curve made a wet uniform black.
- **The wind on a shemagh is reckoned from where it is on him at rest**, not from his place in the world: a man who runs would shake
  it to a blur.
- **Under rain clouds by day the eye may open three stops further** than a level allows, and the picture is then kept a third of a
  stop duller and no warmer than 5700 K. At night this fades out, so that a rainy night stays dark.

## 2026-12-31: doors that open, and the rooms behind them

- **A city's doors are one actor** (`AWowDoors`), not a thousand: instanced leaves, one box of collision each, and one byte a door
  over the network, sent only for those that moved. It sleeps while none is swinging.
- **The server opens and shuts them.** What stops a body and a bullet turns at once on every machine; the leaf that is seen swings
  there in 0.35 s. The numbers (reach 1.8 m, nobody within 0.6 m of the middle when it shuts) are the original's.
- **A soldier of the machine's has no more than a player**: he opens a door only on his way through it and with a hand free. The
  street's people open one only on their way into a house or out of it, and it falls shut behind them.
- **Only what the original let one open is hung.** All 7,646 doors of the sixteen districts were measured against the footprints:
  each is on a house, none is within reach of a mosque or a church. Those stay shut.
- **A room's lantern burns by day too.** The rooms have no window, only the door. A few real lights with shadows (2 to 9 by the
  shadows' level) stand in the rooms nearest the eye; with shadows off their reach is cut to 4.8 m, so they do not shine through walls.
- **Glass and hung goods across a doorway are cut out of the meshes** by the importer (`CutDoorways`), once, with the level saved. A
  mask in the shader would have cost every window of the city on every frame.
- **Baghdad's rooms** were drawn into the houses' own meshes. Their cushions, carpets and fans are taken out (`TakePieces`) and the
  kit's put in their places; the wardrobes, televisions and fridges stay, since soldiers take cover behind them.
- **Every doorway has a link in the map of the ground** (`AWowDoors::Thresholds`). That map is drawn in squares, and a doorway that
  lies askew to them came out too narrow: in Baghdad 184 doorways of 878 could not be walked through by the machine's soldiers,
  with nothing standing in them. Finer squares for the whole city would have cost far more than a link a door.

## 2026-12-31: a guard can be watched

- A sentry of a stealth step looked about as a soldier in a fight does: every 1 to 2.6 seconds to another side, chosen by chance.
  Nobody could tell when to go by, and Abu Dhabi's mission (m15) was lost three times out of three.
- He now stands upright with his back to what he guards and looks from side to side (`Wow::Ai::Brain`, `bGuard`): 50 degrees each
  way, 2.6 s to turn, 1.9 s at each end, always the same round. What he sees, how far and how soon he has somebody are as they
  were, and so is how he fights. What catches his eye or ear he still turns to.
- Only the sentries of steps to be done unseen; every other bot is as before. The Godot version has no such round.

## 2026-12-31: what the shops sell, as things

- **The first version's goods before the shops were pictures on boxes**, melted into each block's mesh: 26,000 crates, sacks, robes,
  pots and rolls in eleven districts. Their places, kinds and turns are read out of the exported district
  (`Tools/make_sold_places.py`), the old triangles are taken out of the blocks (3.8 million of them), and our own shapes stand in the
  same places (`Tools/import_sold.py`). The exported files stay as they are.
- **They stop nobody and no bullet.** Whatever bodies the rules have there (`CitySolid`) are left as they were, so cover, paths and
  the numbers of the game are unchanged.
- **Instances, not melted in**: 75 shapes drawn by Nanite, each only as far as it can be made out (60 to 140 m).
- **What a thing stands on is asked of the ground, not of the topmost body**: some of the rules' bodies are not drawn and lie half a
  metre over the paving. Of several floors the one nearest to where the thing was is taken. On the hills (Algiers, Amman) a crate
  half over a doorstep is moved off it, and what lies on another goes with that one; what finds no floor is left out.
- **Robes hang on a rail each row has of its own**, held from the wall or hung from what is above; half the rows face the street, half
  hang close, one behind another. Which robe hangs where comes from the place itself, so every machine and every run has the same.
- **A cloth banner is not tied across a shop's board any more**: it hid the name and hung through the board. 448 of the 732 in ten
  districts were taken down where they hung (`import_streets.py banners`); setting the streets out anew would have moved everything
  else as well, since what the layout reads has changed since those levels were made.

## 2026-12-31: one can look past what stands in a shop's window

- A shop behind the glass is a picture unfolded by its depths, and a picture does not know what is behind a tray or a stool: seen
  from the side their colours were drawn out across the floor. Each shop has **a second picture now, without what stands free in
  it** (`shop_bare.jpg`), and the depths tell where such a thing's face is, where its back is and how much of each point it covers
  (`shop_depth.png`: red, blue, alpha; green is the bare room). `WowShop` follows the eye's ray through both.
- Only what stands or hangs free is marked so (`wares.py`, `Shop.free`), 148 things in fourteen shops; books and perfumes have none.
  Where one free thing hides another, only the nearer is known, so the brass shop's trays and pots stand side by side.
- **The depths are kept unpacked** (four bytes a point, 32 MB on the card, 8 before): packing would round off the steps they are read by.
- Each point starts its steps a little further on than its neighbour and than itself the frame before, so that what falls between
  two steps comes out soft. The number of steps goes by how far the ray runs: 10 to 44.

## 2026-12-31: a shop's goods are thrown about by weight, on each machine for itself

- **Seen only, and nobody's business but the machine's own**, as the stalls' fruit was before: they stop no step, no bullet and no
  sight, so nothing of it is sent, no bot or player gains or loses by it, and two players may see a pot lie a step apart. The server
  tells of the blast (`MulticastBlast`) and of each shot's way (as for the holes in the walls); what those meet is worked out where
  it is seen (`UWowStreetHarm::Spill`, `Grazed`).
- **Not the engine's physics.** A crate or a pot is one stiff body with four corners, or two rims of twelve points, against the
  ground under it and the wall before it: weight, rubbing, a little spring, then it lies still and costs nothing. The engine's own
  would want a body of its own for each of 23,000 things, and what fell would stop walkers. They do not push each other: cartons may
  lie a little one in another.
- **What moves is drawn as instances of the same shapes**, taken out of the level's row and put back into one that may move: at most
  140 at once (`MostTossed`), the oldest go first, with at most 520 loose fruit and 48 heaps.
- **All of it is a table** (`Config/DefaultGame.ini`, `WowStreetHarmSettings`): what a thing falls apart into, how heavy, how round,
  how it sounds, how many bullets knock it over, what runs out of it.
- **A mark lies only on what faces it** (`FxLies` in `Shaders/WowFx.ush`): soot, blood and holes were drawn out in streaks down a
  kerb's side or a post that stood in them.

## 2026-12-31: districts of today are drawn from today's map

- The owner wants cities as they stand now, not old ones. So **new districts are added next to the old towns, and none is taken away**:
  Downtown Dubai, Dubai Marina, Doha's West Bay, Riyadh's King Abdullah Financial District, and the business district of Egypt's New Capital.
- **What stands where is the map's own** (OpenStreetMap, as it was on 31 December 2026): outlines, heights or storeys, colours where given,
  streets and their lanes, footways, water, lawns, trees, metro and monorail. `Tools/modern/plan.py` keeps what is needed in a small
  file per district (`Tools/modern/places/`), `build.py` makes the district from it, `coast.py` the sea and the far towers.
- **What the map does not say is made up, and only that**: what the faces are made of, the ground floors, the furniture of the streets, and
  the height of a building without one. In the financial district of Riyadh those get 8 to 17 storeys. The shapes of seven well-known towers,
  the mosque and the metro station there are made after how they look, not measured.
- **Real place names, no brands**: the names are the map's; every shop's board, advert and car badge is invented.
- **The mosques there are closed** as everywhere, and nothing is sold, parked or fought over inside them. The map draws many of them
  only as a point or a plot of land, so they are asked for by themselves and the building is found by that; other houses on a mosque's
  ground, and blocks that only have a prayer room in them, look as they would but nobody goes in (`hallow` in `Tools/modern/plan.py`).
- **The trains there run by the server's clock** (`AWowTrains`), so everybody sees the same train at the same place and nothing is sent.
  They are seen and heard, but nobody rides them. The lines are some ten metres up and no stairs
  lead there; whoever comes down on one by parachute is not hit by a train, it goes through them.
- **People, pigeons and the modes' places there** are set by the same tools as in the old towns (`import_people.py`, `import_modes.py`), by
  what a district of today has: café tables, benches, bus stops, counters and ways in. The New Capital's people dress as Cairo's.
  Both are run after `import_city.py`, which takes everything out of a level and sets it anew.
- **A shop's room behind its glass is worked out in the shader** (`WowShopRoom` in `Shaders/WowModern.ush`), two depths of goods and people:
  hundreds of shops cost no more than their panes. The halls that can be entered are real rooms.

## 2026-12-31: what the bounced light goes by is laid beside the map

- A district's streets are merged 48 m at a time, and the engine sees such a mesh by thirty-two cards at most: most walls sent no light
  back, and those made a second time had no distance field, so that the sky shone through them into shaded lanes. So **plain unseen
  plates stand just before each wall, roof and ground** (`Tools/lay_light.py`, `UWowLightPlates`), each the colour of what it lies on.
- **They are kept beside the map** (`Content/Data/Light/<map>`), set out when a match begins, and only where light is bounced at all; the
  map itself does not change with them. After anything that changes a district's walls, `lay_light.py` is run again.
- **A mosque's windows, portals and cresting are things now**, set in walls opened for them, in five manners: Damascus, the Maghreb,
  Baghdad, the Gulf, and today's (`Tools/streets/mosque.py`). The first version had drawn one flat shape in every town. The doors stay shut.
- **Roofs that stand open over a lane have a ceiling**: steel, sheet and LED tubes (`Tools/streets/canopy.py`). From below one saw the sky.
- The districts of today have no plates yet: their houses are single meshes, and the engine sees enough of each.

## 2027-01-01: the commander before the plane, and a wider circle

- **A combat operation begins in a hall behind the plane** (`hall()` in `Tools/make_plane.py`), its door thrown open, no longer on the
  ground behind the ramp. The squad runs out to the commander, who stands before the plane and tells them the place and the city by
  name, what the ground there is like (each of the twenty-two maps has words of its own), what the task is, and what the circle does.
  Then they go aboard. The owner asked for it on 1 January 2027.
- **Nobody has to hear him out**: the jump key takes a player to his seat at any time, and once every player sits the commander sends the
  others after him. Hearing all of it takes 26 seconds; the boarding may take 54 at most (it was 24).
- **What he says and when is a rule** (`Wow::Drop::Talk`), worked out by every machine from the plane's own times. He himself is each
  machine's own figure: nobody meets him, hits him or counts him, and the circle does not hurt him.
- **He speaks in writing for now.** His mouth and his hands go with the words, but there is no voice: the project has no recording of
  one. Of the free Arabic voices looked at on 1 January 2027, VoiceTut (Egyptian) is made from a model that may not be used
  commercially (OmniVoice, CC BY-NC), and Chatterbox (MIT) does not say whose voice its ready one is. The clean way is the owner's own
  voice, or an actor's by contract; the lines are the `chief.*` rows of `Tools/op_strings.csv`.
- **The circle closes less at each step**: to 0.65, 0.65, 0.6, 0.6 and 0.55 of what it was, in place of 0.55, 0.6, 0.55, 0.55 and 0.5, so
  that after three steps it is 122 m from its middle to its edge where it was 87. Its waits, its speed's times and its harm are as they were. The owner asked for a
  wider circle twice; the fighting ground itself (680 m across) is still to be made wider.
- **One man caught in the air no longer holds the circle for everybody.** A canopy caught on a wall kicks itself off and after two seconds
  is cut away, and 110 seconds after the plane is empty the circle goes on, whoever still hangs. In a round of 30 December one bot hung
  under his canopy to the end and the circle never moved.

## 2027-01-01: a mate dresses the wound from beside him, and the wounded sees it

- **A bot's buttons are read as the server took them.** The dressing asked for the keys of whoever is at this machine; a bot has none, so
  bots raised a mate in five seconds without moving a hand. `MateDressedBy` now takes either.
- **Who helps kneels at the wounded man's side**, at the waist, on the side nearer to him with room for it (`UWowMedView::SideOf`). Before,
  anywhere within 1.6 m would do, and a bot coming from ahead knelt on his head. A player who holds Use beside him and does not walk is
  taken there; one who walks is left alone. With a wall on both sides, or no way nearer for 0.8 s, it is done from where he stands. The
  rules' reach (1.6 m) and time (5 s) are as they were.
- **The wounded player's view leaves his eye while he is dressed**, and looks over his own body at who does it. From the eye, with a man
  bent over it, there was only cloth to see. It goes back as soon as the other lets go; with less than 0.85 m of room it stays in the eye.
- **Blood is drawn thin and dark.** Wet blood on pale stone in the sun, as strong as it was, looked like paint.

## 2027-01-01: the plane looks for a way between the towers

- The plane flew at 260 m over any town; the districts of today have towers of 385 and 760 m. The round now tries 48 lines over the
  ground at that height and takes the first with nothing in the way of a box as wide as the plane, then again 40 m higher, up to sixteen
  times. By a count made beforehand from the houses' plans, about a quarter of all lines are clear at 260 m over the two districts with
  the tallest, so it nearly always stays low. The line is the server's, as before: everybody flies the same one.

## 2027-01-01: shadows: the lightning's are coarse, the pages stay as they were

- At Ultra among the towers the shadows' page pool overflowed (4096 pages). Raised to 6144 it did not, but on a 36 GB machine with
  another program holding 17 GB of the graphics memory the game stopped: out of memory. The pool is the engine's again, and the
  lightning's lamp, which asked for as many pages as the sun for a blink, takes about a third as fine ones. The run after it, in clear weather, logged no overflow; a storm among the towers was not run again.


## 2027-01-01: the store and the wardrobe

- **The rules and the goods are the Godot game's** (`data/shop.json`, `core/shop.gd`, `core/city_looks.gd`, `scenes/range/outfits.gd`), read
  into `Content/Data/Store` by `Tools/make_data.py` and kept by `Rules/WowWardrobe`: looks only, never power; nothing by chance; no offer
  that runs out; the price on the card is the price. Warrior stars are earned by playing and buy the cities' collection. Elite buys the
  rest, and the two are never traded for one another.
- **Nothing can be bought with money yet.** No store of a phone or a console is connected, so elite is shown as "soon" and
  `Wow::Store::AddElite` is called by nothing. When one is, the backend must count it: what is on the player's own device
  (`Saved/Store/Mine.json`) can be changed by whoever owns the device. Today that can only win him a shirt.
- **The store lives in the menu with the soldier beside it**: what the hand is on, he tries on. Buying asks first and says the price.
- **What a player wears is told to the others as a number for each slot**, and the server takes any number it knows. It does not ask
  whether he owns it, for the reason above; it will have to once money is in it.
- **A look is colours and a print over the garment that is there** (`Shaders/WowWear.ush`, set into the masters by `Tools/dyed.py`), not a
  new garment. Everybody who wears the same shares one material. The seven civilian looks that are whole bodies in the Godot game have
  no body to draw them with in this one: they are not offered here until there is.
- **Bots dress too, in combat operations and free-for-all**, from the looks a player has for nothing or for elite, never from the
  cities' collection: that one shows what somebody has earned. In the team modes the two sides keep their own cloth, bots and players
  alike being told apart by it.

## 2027-01-01: a small first download, and each city fetched from inside the game

- **The first download holds the game, the range and old Riyadh** (the menu's own street); every other city is a pack of its own, asked for on
  the cities' page. The owner asked for it: the game should weigh what others of its kind do.
- **What two cities share stays in the first download** (`Tools/make_packs.py`), so that no pack needs another one and nothing is packed
  twice. That makes the first download larger than the smallest it could be.
- **A pack is the engine's own three files, mounted in the running game** (`Online/WowPacks`), not the engine's chunk downloader, which is a
  beta plug-in of its own with its own list. Sizes and SHA-256 sums come from a list beside the files; a file that does not fit its sum is thrown away
  and asked for again. Only https, except for a trial on this machine.
- **A pack fits only the build it was cooked with.** The list names the build, and each build has its own folder on the server; the old one's files
  must stay there until its players have moved on.
- **Nothing is fetched while others are played with**: a download in the middle of a match costs the match.
- **Every city is in the normal build** (`Tools/package_mac.sh` without `FIRST`), and that is how it stays until the owner has a file
  server: `Docs/PACKS_OWNER.ar.md` says what is needed.

## 2027-01-01: the city past the match's ground

- **Quarters, not scattered boxes** (`Tools/far_quarters.py`): wide roads every 680 m or so, and between them one of four manners of
  building, by what the town has: old lanes, a grid of flats, villas in their yards, estates. Streets, kerbs with parked cars, yards, gardens
  and trees are flat shapes with their kind in the vertices' alpha, so it is all one material and eight draws a city. None of it can be reached.
- **It is made up**, unlike the towers' places and heights and the sea's line, which are the map's. Nobody should take its streets for the real ones.
- **In the districts of today the map's own streets go on past the match's ground**, and the houses along them that the map lacks are put in on
  lots of their own, clear of everything the map does have.
- **Only the shapes change, in place and under the names they had** (`Tools/import_horizon.py`). The levels are not saved again: all of them
  together are 628 MB in git's large files, and the far city is a few MB each.
- **The plain is stretched when a map starts** (`Fx/WowPicture.cpp`), for the same reason: it ended 60 km out, nearer than the horizon is
  from the plane, and the sky's dark underside showed there like a sea. The sea is drawn that far as well.

## 2027-01-01: bigger battles, and bots that play the operation as people do

- **Eight and twelve a side**, chosen in the menu beside two to six. Twenty-four is what the plane's thirty seats and this Mac's frames allow;
  a lobby the size of PUBG's needs a dedicated server and a larger ground, and stays for later. Above six a side a team match is played
  to a score that grows with the sides, or it would be over in two minutes.
- **The fours**: each side goes about in squads of four. A player's own three come with him: they jump after him, land by him and keep near him.
  Any other four has a part of the ground of its own, the two sides' by turns round the middle, and leaves the plane where it passes nearest to it.
  Before this all came down together and ten of twenty-four fell to pistols within seconds.
- **A bot goes for what it can walk to.** One that stood before a gun behind a shut door stood there for the whole round. Now it asks for a way first,
  leaves alone for good what it did not get in three seconds beside it, and does not go for what a mate is fetching. Its strength is
  unchanged: it sees no more than it did, and takes no more than a player finds.
- **The canopy opens again** (`Wow::Drop::OpensAgain`): who came by the plane keeps it on his back, and falling off a roof, with nine metres or more
  under him, Jump opens it. Warzone has it; PUBG does not. It is here because these cities are towers: a man who came down on a roof without
  stairs had no way off it but a deadly one. No number of `data/export` is changed by it.

## 2027-01-01: a square kilometre, and a fire that burns

- **The five districts of today are a kilometre a side** (they were 680 m). The owner asked for a larger zone twice. It is as far as the real map's streets
  were drawn in full, and as much as git's large files take without buying more room.
- **Few people get a part of it, not the whole** (`Wow::Objective::PartOf`): eight or fewer are given 680 m a side, twenty-four all of it, and those between
  a share; another part each round. Four a side on a whole square kilometre would walk for minutes and meet nobody.
- **The loot goes by the ground**: as many things to each 680 m square as before, up to 640. A man finds a gun as soon as he did.
- **Empty plots are not left empty** (`Tools/modern/plots.py`): a wider ground is mostly sand and lawn, and a man crossing it was seen from everywhere.
  They hold what such plots hold in these cities: a builder's store, pipes, spoil, a row of barriers, containers. Nothing of it stands within 18 m of a mosque or
  a church, on a road or before a door. Shrubs hide a man and stop no bullet.
- **Fire is simulated and then played as a film** (`Tools/fx/smoke_sim.cpp`), as the smoke was. Flames drawn by a formula in the shader looked like paper cut-outs, and
  a simulation running in the game would cost many times more on a phone. Gas at a muzzle is not a slow fluid: the same simulation gave mushrooms, so that flash is made of thrown particles.
- **A fire harms** (`Wow::Flames`): 12 health a second while one stands in it, by the server, in bites of half a second. `data/export` has no number for it, as the Godot version had no such fire;
  it was chosen so that a man of full health has six to twelve seconds to get out. The places a car burns at go by where it stands, so every machine draws them where the server counts them.
  Whoever set the car off has the death.
- **A player's own flash is drawn at the barrel every frame**, not where it was fired: his shot throws the barrel up by the next frame.
- **The flash hides a little of what is behind it.** Light that is only added to a wall in the sun cannot be seen.
- **The old flames' two assets are gone from the tree** (`M_StreetFire`, `flames`, both made by this project a few days ago); nothing uses them, and git's history has them.

## 2027-01-02: a man on fire is a thing seen, not a second wound

- **Clothes that burn do no harm of their own** (`Wow::Flames`). Burning on for seconds after leaving the fire would make a step into it a death from a distance, and it has no number in `data/export`.
  The flames on him tell him, and everyone who looks, that he is in it.
- **Every machine works it out for itself** from the fires it draws (`UWowStreetHarm::StepBurning`). The places a car burns at are the same everywhere, so nothing is sent for it.
- **Soot is two numbers on the mesh** (custom primitive data 6 and 7, `Tools/scorched.py`), not a material of his own: soldiers share their materials, and giving each his own would undo that.
- **The player's own flames are at the lower sides of his view.** Drawn on his body they were below the screen's edge; in the middle they would hide whom he aims at.
- **The glow is a thread.** A first try shone over whole patches and looked like a leopard's coat.
- **Players get Shipping builds**, not Development ones: see the start-up fault in `PROGRESS.md`.

## 2027-01-02: the first Android build

- **Vulkan only, and pictures in ASTC only.** Every phone the game is meant for has both; each further format is another whole set of pictures.
- **The data inside the APK**, not beside it: one file to copy and open. A store's download will be made otherwise, with the cities as downloads of their own.
- **The sound mixes belong to no level** (`UWowSoundSubsystem`). The engine's sound device roots a mix while it has it, and a level may not close with a rooted object in it.
- **A rooted object in a closing level is named in the log and let go** (`WorldOfWarriors.cpp`), not left to end a player's game.
- **Settings and fetched cities in the game's own folder** (`bUseExternalFilesDir`). They go when the game is removed; the account's progress will be the server's.
- **An unknown Mali gets the high plan, the known weak ones the low.** The GPU's name decides, and under 5.2 GB of memory it is low whatever the GPU.
- **The words and buttons are drawn at the screen's full size, only the city is smaller** (80 % on the low plan).
- **The menus' large pictures are named in the interface's set, not held by it**, as the cities' maps were already. The cost is a moment when a page is first opened.
