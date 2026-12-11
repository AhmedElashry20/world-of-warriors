class_name Squads
extends RefCounted
## Friends who play together (a squad, as PUBG's): one of them makes a short code in the lobby and
## the others type it in. On a team match's server every player who brings the same code is put on
## the same team while it has room for another human (TdmMatch.join's `prefer`); past that, or with
## no code, the usual balance by numbers. The code is only a label the players share: the server
## cleans it and keeps it for the match, nothing else, and it gives no one an advantage (a squad of
## four meets the other team's four, humans or bots).

## No 0/O or 1/I: read out over voice chat or a message, a code should not be mistaken.
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const LENGTH := 6


## A new code from `rng`.
static func make_code(rng: RandomNumberGenerator) -> String:
	var s := ""
	for i in LENGTH:
		s += ALPHABET[rng.randi_range(0, ALPHABET.length() - 1)]
	return s


## `code` as typed (any case, spaces or dashes) made the stored form; "" when it is not a code (the
## wrong length or a letter outside ALPHABET: a client can send anything).
static func clean(code: Variant) -> String:
	if not code is String:
		return ""
	var s := (code as String).to_upper().replace(" ", "").replace("-", "")
	if s.length() != LENGTH:
		return ""
	for ch in s:
		if not ch in ALPHABET:
			return ""
	return s


## The team a player with `code` should join: the team of a squad mate already on one (`codes`:
## player id -> code, `teams`: player id -> team), the team with more of them when they are split;
## -1 when no mate is on a team yet or there is no code. `me` is never counted as a mate.
static func team_for(code: String, me: int, codes: Dictionary, teams: Dictionary) -> int:
	if code == "":
		return -1
	var count := {}
	for id: int in codes:
		if id == me or codes[id] != code or not teams.has(id):
			continue
		var t: int = teams[id]
		count[t] = int(count.get(t, 0)) + 1
	var best := -1
	for t: int in count:
		if best < 0 or count[t] > count[best] or (count[t] == count[best] and t < best):
			best = t
	return best


## The other players with the same code (ids, sorted), for the HUD's squad list.
static func mates(me: int, codes: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var code: String = codes.get(me, "")
	if code == "":
		return out
	for id: int in codes:
		if id != me and codes[id] == code:
			out.append(id)
	out.sort()
	return out
