
## Baghdad (baghdadi district): phase 3, realistic environment (2026-12-14)

Measured on the low tier (`--wow-gfx=0`), gl_compatibility under xvfb, 23 fixed views (tools/spot_shots.gd).
Draw calls and primitives are the renderer's own counts. Render ms (`WOW_SPOT_MS=1`) comes from a
software renderer in the cloud: it moves ±20% between identical runs, so it is no phone figure.

| Item | Status | Evidence |
|---|---|---|
| Lanes kept open: Microsoft's house footprints moved off OSM lanes (tools/maps/baghdad_lanes.py) | IMPLEMENTED | street line inside houses 5,065 m → 61 m; 2,680 footprints moved back, 347 small ones on a lane removed; Baghdad city tests 37/37 |
| Quay and bridges' steel cut into 250 m pieces (culled from view and shadow on their own) | IMPLEMENTED | primitives 2-12% lower in every view (Mutanabbi 897k → 834k, Al-Rasheed 455k → 402k, Shuhada bridge 587k → 525k); draw calls within ±5 in most views |
| Qishla and Mustansiriya arches: brick surround 0.3 m out of the wall, shade lighter at the foot | IMPLEMENTED | renders qishla / mustansiriya; the Qishla view 420k → 464k primitives with them (still under its 487k before this phase) |
| Buildings give way to their far proxies at 150 m instead of 260 m on the low tier (BaghdadiStyle.detail_reach; HLOD by the existing proxies) | IMPLEMENTED | 26 views: 153 → 144 draw calls on average, primitives -1%; renders unchanged by eye; single views vary ±15 draw calls between identical runs |
| Render ms per view in spot shots (`WOW_SPOT_MS=1`) | IMPLEMENTED | shared tool, prints `SPOT <view> render_ms cpu= gpu=` |
| Cover down Al-Rasheed: checkpoint barriers across one lane (a chicane), vendors' goods at the kerb (our fruit stand and seller's table models), a neighbourhood generator; all solid on the server too (BaghdadiStyle.street_cover) | IMPLEMENTED | physics probe at crouch height (tools/tmp, not committed): longest stretch with nothing to hide behind 50 m → 27 m, stretches over 30 m 5 → 0, ground with nothing solid within 4 m 73% → 65%; standing sightline median 107 → 121 m (not cut) |
| Mutanabbi's stalls solid (tables, piles, new bookcases 1.3 m high); sheets only by doorways | IMPLEMENTED | longest open stretch 67 m → 22 m; 123 stalls as before, 70 of them solid; doorway test 708/708 |
| Cost of the cover | IMPLEMENTED | 15 views: 160.7 → 159.8 draw calls, primitives -0.3%, render ms +0.6% (noise) |
| Bots using the new cover in a match | NOT VERIFIED | the bots' cover search reads the physics, so it should find them; not watched in a match |
| On the owner's phone (Tecno, low tier) | NOT VERIFIED | needs an APK from the lead |

| Open houses' outer walls as occluders, the doorway left open (CityMap._occluder_open; Baghdad only for now) | IMPLEMENTED | 5 views from inside rooms: 155 → 111 draw calls on average (122-179 → 97-134), primitives 658k → 561k, render ms 172 → 139; Mutanabbi 190 → 158, its books 197 → 138; street views 157.5 → 148.4 draw calls on average, primitives -4% |
| Baghdad rooms (styles/baghdadi_home.gd): cement tiles, oil paint to 1.1 m, ceiling fan, wardrobe / TV stand and set / fridge / glass cabinet (solid, server too), doshak on the walls left, a red carpet | IMPLEMENTED | 708 houses, 2,655 pieces (2 dropped where two outlines overlap); one mesh of two surfaces a 20 m square, drawn to 34 m, no shadows; render interiors_before_after.jpg |
| Furniture clear of every bot place, loot place and way in | IMPLEMENTED | new city test: 0 of 11,266 points within a player's width of a piece |
| Bots fighting round the indoor furniture | NOT VERIFIED | not watched in a match |
| Rasheed's shops inside | IN PROGRESS | seen, not enterable: shelves of goods behind every Baghdad shop's glass (the openings shader's shop_goods), 46 bays with the shutter half up; entering them is AWAITING OWNER APPROVAL (proposal with the lead) |
| Baghdad upper floors (two-storey open houses): a bedroom (double bed, wardrobe, dressing table with mirror; solid, server too), tiles round the stair's opening, paint under the window sills, a fan | IMPLEMENTED | 569 pieces upstairs; none in front of a window, on the stairs or their landings, or on the bots' places and ways on that floor; 5 upstairs views 115.6 → 118.6 draw calls, primitives 569k → 596k; render upstairs_roofs_before_after.jpg |
| Baghdad roofs (BaghdadiHome.roofs): washing lines with clothes, the air cooler on most houses (solid), a bed to sleep out on now and then | IMPLEMENTED | 826 lines (6,236 pieces of washing), 1,112 coolers, 117 beds; none on a roof place, way, stair head or opening; 87 meshes (one a 100 m square, no shadows, 200 m on the low tier); street views 139.7 → ~145 draw calls, roof views +5 to +10, plane views unchanged (121 → 121); build +0.5-0.7 s |
| Bots using the coolers and roof washing as cover | NOT VERIFIED | in 4-minute matches of 30 bots (tools, not committed) their cover picks never chose one of Baghdad's pieces (0 of 8-16 picks) |
| Bots round Baghdad's furniture | TESTING | 30 bots x 4 min, five runs: a bot pressed against a piece unsticks within about 4 s (longest 15 samples of 0.25 s); pieces on the straight walk to a pickup, or with a corner outside every building, are now dropped (3 more pieces); the longest stuck bots (25-56 s) stood on open ground with nothing near (shared bot logic, reported to the lead) |
| Baghdad shops half open (BaghdadiStyle.raised_shutters): roller shutter half up (slats, bottom bar, guides, box) over 46 shop bays on Al-Rasheed and Mutanabbi; goods on shelves behind every shop pane | IMPLEMENTED | only bays whose shutter comes down in a hostile quarter alone (so no shut shutter stands in front of one); one mesh, ~2k triangles, no collision, no shadow; 13 Rasheed/Mutanabbi/shop views: draw calls +0 to +1, primitives +2k; render shops_half_open_before_after.jpg |
| Baghdad's far city leaner (BaghdadiStyle.lean_proxies): the proxies' outlines without corners under 0.3 m off a straight wall, and walls back to back with a neighbour as tall left out | IMPLEMENTED | proxy triangles 288,860 -> 240,840 (-17%), corners 68,720 -> 57,820, 2,201 walls hidden; same 8 meshes; 54 spot views on the low tier: primitives 573.8k -> 543.8k on average (-5.2%; Mutanabbi -5 to -6%), draw calls 137.7 -> 137.3; the picture the same from the street and the plane; map build +0.1 to +0.6 s |

Tests: unit 708/710 (the 2 failures, test_fire_feel and test_settings_panel, fail on main 6084f26
without these changes); Baghdad city tests 38/38 (one new: the rooms).
Part 5 (upper floors, roofs): Baghdad city tests 39/39 (the rooms check now on both floors; one new:
the roofs); unit tests below in the part-5 report.
Part 7 (shops half open): Baghdad city tests 40/40 (one new: the half-open shops' rule and the
goods behind the glass; headless it checks the rule only, the 46 bays were counted in a client run).
Part 8 (far city leaner): Baghdad city tests 40/40, unit 708/710 (the same 2).
