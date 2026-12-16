# Launch checklist (App Store and Google Play)

The owner, 2026-11-08: 100 players a match from day one, the launch later than Wednesday 2026-11-11 if that is
what it takes (his phone: about 25 fps at Medium with 8 players; out of a 100-player match at 2.2 GB).

Status as of 2026-11-07. "Owner" items need his accounts, keys or decisions; nothing here creates an account.

## Owner only (nothing can be built round these)

- [ ] **Apple Developer Program** account (paid, yearly), the Team ID, and the app's record in App Store Connect.
- [ ] **Google Play Console** account. If it is a *personal* account created after 2023-11-13, Google asks for a closed
      test with at least 12 testers opted in for 14 days in a row before production access. Started Wednesday, that
      is about three weeks to the public. An *organisation* account is exempt.
- [ ] The final app id (it cannot change after publishing; now `org.worldofwarriors.testbed`).
- [ ] The Android upload keystore: generated and kept by him, never in the repository.
- [ ] A public URL for the privacy policy (`docs/store/privacy_policy_*.md` are drafts for him and a lawyer to read).
- [ ] The server (Wednesday): a Linux x86_64 machine, UDP port open.
- [ ] Store questionnaires: age rating, Data safety (Play), privacy labels (Apple). Answers drafted in `docs/store/`.

## Store rules this build must meet

- Google Play: AAB, not APK; target API 36 (required for new apps since 2026-08-31). Needs the Gradle build.
- Apple Guideline 1.2 (user-generated content): voice chat needs a way to report and block players, and filtering.
  Either build them or ship with voice chat off.
- PROJECT_NOTES.md rule 7, no real brand names: the weapons shown are named Falcon, Tiger... (`data/weapons/catalog.json`);
  "AK47" etc. are only the model files' names. Their "like" line ("AK pattern, 7.62") is a description; check where shown.

## Game

- [x] Snapshots: 5.7 KB to 1.1 KB per client at 8 players (`BriefState`, ENet compression). A client of a
      100-player match receives 13 KB/s and sends 5.6 KB/s: about 22 MB for a 20-minute match.
- [x] Server tick, 48 players mid-fight on a dedicated server on this 2015 Mac: about 55 ms to about 13 ms.
- [x] More players: up to 48 on a server; teams of 24 in an operation, 8 in the rest (bots fill).
- [x] Bigger fighting area in an operation: 640 m square (was 360): 3,674 open houses in the twelve cities (was 938),
      every one with things in it; models only near the player; sent in batches.
- [x] Loading time: the server's build of an operation area on this Mac, Cairo 30.8 -> 7.7 s, Amman 31.4 -> 4.7 s,
      Damascus 5.0 -> 2.7 s (2026-11-07: houses' ways to the streets, `WAY_TRIES`); Dubai's client 4.9 -> 2.5 s.
      Still to see: loading on the phone (36 s on Abu Dhabi before these).
- [ ] Client frame rate with 100 players on a real phone (not measured: the phone is not connected; 32 fps on this
      Mac with `FarCrowd`).
- [ ] Open bug: first-person arms missing in the live game (the other session's; a launch blocker).
- [ ] The owner, Nov 8: "the player's movement is not natural, even when he falls to the ground shot" (the other
      session's: SoldierModel's moves, the knocked pose, Ragdoll.fall at death).
- [ ] **100 players on a phone: the other players' models are the blocker** (the other session's: SoldierModel,
      NetPlayer's drawing). A client of a 100-player team match on this Mac (Baghdad, `--wow-client-cost=1`):
      with the 99 others hidden (`--wow-others-hidden`) 33 fps and 344 draw calls, the city drawn; with them shown,
      the client did not reach its measurement in 220 s. Needed: a far model (a few hundred triangles, no
      skeleton or a frozen pose) beyond some 40-60 m, the full one only near, as PUBG's; no RigCopy for the far.
      On my side: others beyond 90 m are not animated on a client (`ANIMATE_FAR`), and beyond 70 m drawn as one
      crowd of plain figures (`FarCrowd`): the 100-player client then ran at 32 fps on this Mac. Still wanted from
      the other session: a lighter near model (the full one within 70 m).
- [ ] The owner, Nov 9: graphics and movement matter most; "the texture of houses and things is weak". Done on the
      buildings' side: 2K textures on computers at High+, rain streaks and contact shadows on walls. For the other
      session (light and sky, `env/`): shade is nearly black at noon (Riyadh, Ultra, `docs/shots/
      wall_streaks_before_after.png` and the look tool's views): sky and bounce light in shade, as desert towns are.
- [ ] Memory: the phone held 2.2 GB in a 100-player match on Baghdad. Vehicles, building models and minimaps now
      compressed on the GPU (textures 694 -> 521 MB on the Mac); the soldier's and weapons' textures (the other
      session's) still uncompressed.
- [ ] Frame rate on the owner's phone (TECNO KJ6), an operation on Abu Dhabi, 4 v 4 played on the phone, his
      settings (graphics 3, render 0.85, no shadows): 12-16 fps, frames of 67 ms (SurfaceFlinger); loading 36 s.

## Store pictures (`assets/store/`, from the owner's own art made with Gemini, `ui/owner_art.gd`)

- [x] `icon_1024.png` (App Store, no transparency) and `icon_512.png` (Play): his emblem on its dark ground; the
      game's icon now (`config/icon`; it was a placeholder tower). The owner may choose the helmet
      (`assets/ui/art/app_icon.png`) instead.
- [x] `feature_1024x500.png` (Play's feature graphic): his loading picture with the emblem.
- [ ] Screenshots of play (phone and tablet sizes), from the phone.

## Builds

- [x] Dedicated server (Linux x86_64): preset "Linux Server", `tools/server/run_servers.sh`, `docs/SERVER.md`. Run in a
      Debian container: Riyadh operation listening 10 s after start; a client in a second container joined
      ("peer joined (48 players)") and stayed.
- [x] Play joins the official server (`data/online/servers.json`; host set Wednesday), else plays on the device.
- [x] Android AAB builds (`docs/BUILD_STORES.md`): 504 MB, base 28 MB, the data in an install-time asset pack. Needs
      the owner's upload key for the release one.
- [x] iOS Xcode project: exports, and compiles for iPhone without signing (`** BUILD SUCCEEDED **`). Then his Team ID,
      Archive, upload.
