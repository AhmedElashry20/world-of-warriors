# World of Warriors: ideas that set it apart (2026-11-27)

The owner, Nov 27 17:23: "I want it to be a game of imagination with something new, mighty ideas
that pull players in; you have freedom of design and creation." These are our own ideas, built on
what the game already has (the desert, the wind, aging, the Arab towns, the online open world).
None copies another game's mechanic, name or art.

1. **The falcon (الصقر)**: every warrior can raise a falcon. Released, it climbs and circles a
   point you choose for about 20 s; what it sees from the air (in the open, not under roofs) shows
   on your squad's map, and it cries when it spots someone. The enemy can see it circling (a sign
   someone is watching) and can shoot it down; a downed falcon is gone until you raise another.
   Server-authoritative: the server decides what it sees. First to build.
2. **The haboob (الهبوب)**: once a match, at a time no one knows, a wall of sand rolls across the
   map from the wind's side: seen and heard coming a minute ahead, then 15 m of sight, muffled
   sound, scopes useless, footsteps gone. Fights reshape around it (the wind system drives it).
3. **The mirage (السراب)**: at noon the heat shimmers far figures; a decoy device throws a soldier's
   heat-shimmer silhouette 100-200 m off to draw a sniper's shot and give his place away.
4. **The heirloom (الإرث)**: your warrior ages (the existing rule); when he retires he trains your
   next one, who inherits a small skill start and his weapon, its record engraved on the stock
   (kills, operations, the year). Players keep a lineage, not a single character.
5. **The caravan (القافلة)**: trade caravans cross the desert between towns on a timetable: guard
   one for pay and reputation, or raid it and be hunted; the towns remember who did what.
6. **The town that remembers**: districts where you kept the peace keep their shops open and their
   people friendly; districts you wrecked shutter and send you away.
7. **Navigating by the stars**: at night the map's marker is gone outside the towns; the stars,
   the moon and the wind's direction are how you find your way (with a compass if you carry one).
8. **The city's light in your hand (نور المدينة في إيدك)** (2026-12-25, built: `CityLights`): by night every street lamp and
   wall lantern can be shot out, by a round or a grenade, and each of a city's four quarters has a power
   box on a wall that puts the whole quarter in the dark (75 s, or until someone throws it back). The street
   is dark for everyone: out of the light the bots see a player from about 21 m, under a lamp from about
   52, and whoever fires shows himself. Shooting lamps out is old in stealth games played alone; a whole
   city's lamps, real for every player online, on a phone, is what is new here. `MatchRules.lights` or
   `--wow-no-lights` switches it off.
9. **The one under protection (الدخيل)** (2026-12-25, built: `Havens`): the old law that whoever is hurt and chased and
   reaches a house is its guest. A few houses of each city keep a lantern lit and a woven band by a carved door.
   A wounded player who knocks is taken in: he sits in the house's own room, heals, and nothing can reach him for
   9 s. The knock carries down the street and the lantern goes out, so whoever chases him knows the house, but not
   the door: he leaves by the one he turns to. From inside he hears the street through the wood and sees the
   shadow of the feet of whoever waits, in the light under each door. One guest a house a match. Safe rooms are
   old in story games; one that the other side can stand outside of, live, is what is new. `MatchRules.havens` or
   `--wow-no-havens` switches it off.
10. **The tracker (قصّاص الأثر)** (2026-12-25, built: `Trail`): the desert's old craft of reading the sand. Everyone who walks on
   sand leaves his prints and every car its wheels', at the right depth and gait, for every player online. Crouch and
   look at them: how many, running or stealing along, how long ago, which way; then follow them, in gold. The wind
   wears them, the haboob takes them all, and whoever walks backwards sends his hunter the wrong way. Prints in
   snow or mud are old in games as decoration; reading the age, the gait and the count, and being fooled, between
   players online is what is rare. `MatchRules.trails` or `--wow-no-trails` switches it off.
11. **The pigeons tell (حمام المدينة)** (2026-12-25, built: `Flocks`): by day flocks feed on the lanes and pavements. Whoever runs
   into one puts it up: it climbs with a clatter and wheels over the roofs for 24 s, and the whole quarter sees and
   hears that someone is there, bots too. Crouched, one goes by them unseen; a shot or a blast nearby puts them up
   as well, so a flock that rises with no shot is a man on foot. By night they roost. `MatchRules.flocks` or
   `--wow-no-flocks` switches it off.
12. **Night falls on the match (الغروب)** (2026-12-25, built: `Nightfall`): a match that begins at sunset in a city ends by night.
   Two minutes in, the light reddens and sinks behind the houses for everyone at the same moment; then the lamps come on
   quarter after quarter, with the neon and the windows; the pigeons go to roost, the crickets start, the bots see less far
   and the city's lights can be shot out: the ground one learnt by day has to be learnt again. `MatchRules.nightfall` or
   `--wow-no-nightfall` switches it off.

Order: the falcon first (unique, small enough for a few blocks, online from day one), then the
haboob (the wind is already in), then the heirloom (aging is already in).
