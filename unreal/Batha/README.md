# Batha Android trial

Separate UE 5.5 source prototype. No dependency on the older client. Run Blender 4.3 from the repository root with
`blender -b --factory-startup --python-exit-code 1 -P unreal/Batha/Tools/district.py`.
Run `python3 unreal/Batha/Tools/check.py`. Open Batha.uproject after regeneration. WASD or left stick moves, full forward stick or Shift runs, arrow keys or right stick turn. The walker is an original rigid primitive proxy, not a final character. The 20 peers share its controller limits and follow a closed two-lane route. No interiors or open doors.

Use an empty output directory and run `python3 /path/to/unreal/Batha/Tools/package.py /path/to/RunUAT.sh` with a configured Android UE toolchain. The development APKs replace one another on the phone. No signing or publication. Verify the effective device profile, lighting and movement before profiling. Default map is the engine Entry map. Verify it cooks with the installed engine.

The 500 m square is centred on (440,0) in the Riyadh source plane. West carriageway route starts at (397.73,-116.65). X east, Y south, one source metre equals 100 Unreal units. Street ends and facades are simplified. Cars and trees are synthetic. No runtime performance is implied by geometry counts. Compare the same handset, resolution, viewpoint, light, HUD and actor count. Capture empty street separately from 20 walkers. Record cold startup to first interactive frame separately from setup_ms. Use stat unit and stat RHI with screen captures. No result without a device.

Map data © OpenStreetMap contributors https://openstreetmap.org/copyright and Microsoft Global ML Building Footprints, ODbL 1.0. Derived district data can be regenerated from data/maps/riyadh.json under the same licence. Include attribution in the shipped UI before distribution. All other geometry is generated locally from primitives. Engine assets require the applicable Unreal licence.

## Route regression

![Al Batha geometry plan](Patrol.svg)

The input builder creates Content/Trial on first use. Run Tools/check.py before opening the editor. Tools/package.py runs this check automatically. Regenerate the plan with python3 Tools/route_figure.py. This is a diagram of the input data. It does not measure runtime navigation or rendering. The route uses one direction of travel per lane, and samples the twenty starts at equal distances around the circuit. Static box sweeps use a 0.70 m margin, with a separate spawn check. Check dynamic contacts, turning and the player camera on a device.
