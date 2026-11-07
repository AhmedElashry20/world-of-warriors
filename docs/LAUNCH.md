# Launch checklist (goal: Wednesday 2026-11-11, App Store and Google Play)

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
- CLAUDE.md rule 7: no real weapon or vehicle brand names (the list weapons are named AK47, MP5, M700, Tec9...).

## Game

- [x] Snapshots: 5.7 KB to 1.1 KB per client at 8 players (`BriefState`, ENet compression).
- [x] Server tick, 48 players mid-fight on a dedicated server on this 2015 Mac: about 55 ms to about 13 ms.
- [ ] More players per match; bigger fighting areas.
- [ ] Client frame rate with 48 players on a real phone (not measured: the phone is not connected).
- [ ] Open bug: first-person arms missing in the live game (the other session's; a launch blocker).

## Builds

- [ ] Dedicated server (Linux x86_64) and how to run it.
- [ ] Android AAB, signed by the owner's key.
- [ ] iOS Xcode project, archived with the owner's Team ID.
