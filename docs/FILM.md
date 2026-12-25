# The opening film: "The night the lights went out"

Forty-odd seconds, shown once the first time the game is opened (`scenes/boot/film.gd`), again from the settings,
and as a video to send (`film_ar.mp4`). Everything on it is the game: its cities, soldiers, cars, lights and
effects, on the phones' highest tier (`Quality.PHONE_ULTRA`), staged by `tools/film/`. Nothing bought, no footage,
no brand. The story is the game's own people: Captain Salem on the radio, Rashid in the street.

| # | Shot | City | What happens | Words |
|---|---|---|---|---|
| 1 | wake | Riyadh, night | down from over the avenue to the road, all its lights on | Salem: All cities. Do you hear me? |
| 2 | file | Baghdad, the booksellers' street | five men come up it under the banners | Baghdad is ready. |
| 3 | neon | Dubai, the old quarter | one goes down the lane past the neon | Dubai is ready. |
| 4 | cairo | Cairo, the market | one rises from behind the fruit | Cairo is ready. |
| 5 | convoy | Baghdad, the avenue | three pickups, headlights on | Rashid: They're here. Three cars. |
| 6 | face | Damascus | his face; the lamp over him goes | Salem: Put out the lights. |
| 7 | blackout | Riyadh | the avenue goes dark, lamp by lamp, toward us | (none) |
| 8 | fire | Damascus | only the guns light the lane | (none) |
| 9 | blast | Baghdad | the first car goes up behind two running men | (none) |
| 10 | door | Riyadh | a hurt man knocks at the lantern's house | Rashid: Somebody open up! |
| 11 | dawn | Riyadh, morning | three walk off over the sand, their prints behind them | Salem: The city is awake. Go home, all of you. |
| 12 | title | | the game's name | |

It shows the three ideas of its own the game has: the city's lights in the player's hand, the houses that shelter the
hurt, the prints on the sand.

**To make it again** (after the cities, the soldiers or the cars change):
`GODOT=<engine> tools/film/shoot.sh wake,blackout,door riyadh night <dir>`, the same for each city, then
`FFMPEG=<one with libtheora> tools/film/cut.py <dir> <out>`; `opening.ogv` goes in `assets/ui/film/`, `opening.json` to `data/story/opening_film.json`.

**Off:** `SHOW_FILM = false` in `scenes/boot/splash.gd` (the owner's note of Dec 14 was "no videos anywhere in the game",
so it waits for his word), or no `opening.ogv`.
