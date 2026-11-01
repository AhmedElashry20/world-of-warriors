
## 2026-11-01 — The engine stays Godot (Unreal, Unity and Godot's Forward+ all crash on this Mac's Metal)

- **Tried on this Mac** (a 2015 MacBook Pro, macOS 15 through OpenCore Legacy Patcher):
  - Unreal 4.27 and 4.26, after 5.8 refused it;
  - Unity 6 (6000.0.85f1);
  - Godot's own Forward+ renderer.
- **Every Metal path crashes:** in OCLP's `MetalOld.dylib`, or in macOS's `MTLCompilerService`.
- **Only OpenGL runs:**
  - Godot's Compatibility renderer, which the game uses;
  - Unity with `-force-glcore`.
- **A Riyadh street built in Unity from the same map data** (branch `unity-start`, `docs/shots/godot_vs_unity_street_*.png`) looked worse than Godot's. Moving engines would cost months for no gain on this Mac.
- **The owner:** "work on what you see is best". So **Godot stays.** The game's logic, maps and models carry over to any renderer. Godot's Forward+ (the high-end look) runs on players' newer PCs and Macs.
- **For high-end graphics to be seen and tuned while developing,** a newer machine is needed: an Apple-silicon Mac or an RTX PC (or a cloud PC). Unreal 5 is also an option then.
