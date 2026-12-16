# Body-only comparison

Source: Soldier Full Tactical Gear by [DanlyVostok](https://sketchfab.com/1799danly), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See CREDITS.md for original changes. Here the eight body surfaces are isolated, albedo is repacked, and the eye and lens meshes are excluded in both samples.

Run from a checkout with Git LFS content, Blender 4.x and Godot 4.7 or later on a graphical desktop. Use a new absolute folder outside the repository. GODOT can point to the editor executable.

    bash tools/mobile_high/compare_body.sh /tmp/nimr-comparison

Compare before.png and body.png, and inspect draws.json. A median of 30 visible viewport counters after 10 settling frames is recorded, subtracting the same empty view. Identical front three-quarter orthographic camera, one light, no shadows. This excludes the rest of the game and is not a handset frame measurement. Do not publish the GLBs as test reports. Stop if the pose, texture, triangle total or body coverage differs. No changes to deployed game assets.

This experiment covers albedo only. Normal, AO, roughness, metallic, material-specific shader settings, hidden kit variants, city overrides, rig weights and motion still need production verification.
