# Implementation status

## Hijazi district (Jeddah, Al-Balad)

Branch `district/hijazi`. Code in `scenes/maps/styles/hijazi.gd`. Numbers are cloud measurements (llvmpipe, gl_compatibility, graphics level 0); NOT VERIFIED on a phone.

| Item | Status |
|---|---|
| Wall materials (lime plaster, coral stone, warmer cream), one shared shader for facades and roof props (part 14) | IMPLEMENTED |
| Roof props split into 120 m cells, view range by graphics level 140/200/280/380 m (part 15) | IMPLEMENTED |
| Roshan latticework in 40 m cells, view range by graphics level 55/85/130/180 m (part 15) | IMPLEMENTED |
| Cover on long lanes: a water jar or bench at least every 26 m outside the souq, through the existing door/clear-way checks, with collision (part 15) | IMPLEMENTED |
| Shader warm-up before the match (lead's `warm_looks` in range.gd) measured on Jeddah | TESTING |

Part 15, same build, before → after (primitives / draw calls on screen):
qabil 743k/348 → 392k/208, baeshen 586k/166 → 348k/159, roofs_a 587k/142 → 392k/150, res_a 567k/172 → 394k/179, plane_drop 283k/145 → 188k/158.
Roshan work at qabil 254k → 58k primitives, roof props 128k → 20k, same or fewer draw calls.

Cold walk through Jeddah with the lead's warm-up (part 14 build): median 245 ms, p99 333 ms, worst frame 1.7 s (was 11.7 s without warm-up).
