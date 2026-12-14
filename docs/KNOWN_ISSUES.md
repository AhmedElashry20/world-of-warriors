# Known issues

## Hijazi district (Jeddah)

- First-sight hitches of about 0.6–1.3 s remain on a cold run (no shader cache) at three or four spots: (19,84), (76,-52), (75,-67), (-29,-107). The pre-match warm-up does not cover whatever compiles there; cause not found yet. Cloud only, NOT VERIFIED on a phone.
- Draw-call counts in spot views swing by about 120 between runs because of an unnamed `@Node3D@/@MeshInstance3D@` group (~22k primitives) that appears in some runs and not others (time-dependent spawn, possibly loot). Not Hijazi code; compare like for like.
- All numbers above come from the cloud software renderer; phone FPS still needed.
