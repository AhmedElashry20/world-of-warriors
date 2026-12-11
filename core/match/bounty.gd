class_name Bounty
extends RefCounted
## "Wanted" (مطلوب), the team matches' hunt: whoever kills STREAK enemies in a row without dying
## becomes wanted. Every PING_EVERY seconds the server shows where they are to everyone (the
## enemy's bots within HUNT_REACH go to look); the one who brings them down earns CLAIM_POINTS,
## and lasting SURVIVE seconds earns the wanted SURVIVE_POINTS. One wanted at a time. Rules only:
## the range calls it and tells the clients.

const STREAK := 4
const PING_EVERY := 8.0
const SURVIVE := 75.0
const CLAIM_POINTS := 300
const SURVIVE_POINTS := 500
## How far (m) from a ping an enemy bot goes to look.
const HUNT_REACH := 90.0
## Seconds a showing stays on the map and compass, fading (shorter than PING_EVERY: between
## showings, nobody knows).
const SHOWN := 5.0

## The wanted player's id (0: nobody).
var wanted := 0
## Seconds the wanted has left to last.
var left := 0.0
var _ping := 0.0


## A kill made `streak` kills in a row for `id`: true when it makes them wanted.
func on_streak(id: int, streak: int) -> bool:
	if wanted != 0 or streak < STREAK:
		return false
	wanted = id
	left = SURVIVE
	_ping = PING_EVERY
	return true


## `victim` is down for good: true when that was the wanted (the hunt is over).
func on_death(victim: int) -> bool:
	if victim == 0 or victim != wanted:
		return false
	clear()
	return true


## Time passes in play. Returns "ping" when it is time to show where the wanted is, "survived"
## when they lasted (the hunt is then over; `wanted` is cleared, so read it first), else "".
func tick(dt: float) -> String:
	if wanted == 0:
		return ""
	left -= dt
	if left <= 0.0:
		clear()
		return "survived"
	_ping -= dt
	if _ping <= 0.0:
		_ping += PING_EVERY
		return "ping"
	return ""


## The player left the match: no hunt for nobody.
func leave(id: int) -> bool:
	return on_death(id)


func clear() -> void:
	wanted = 0
	left = 0.0
	_ping = 0.0
