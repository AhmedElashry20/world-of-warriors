class_name VoiceCodec
extends RefCounted
## Voice chat's sound and routing, as plain code the server and the tests run (the owner: talk by
## voice to the team and to everyone, as PUBG's). A speaker's microphone, at the mix rate, is
## brought down to RATE (8 kHz, a telephone's) mono and coded in G.711 mu-law, a byte a sample:
## 8 KB/s a speaker, no library needed on any of the four platforms. Sent in FRAME-long packets.
## The server decides who hears a packet (route): its sender's team, or everyone; never someone
## the sender could not reach, whatever the client claims.

const RATE := 8000
## Samples per packet (40 ms at RATE): small enough to start playing soon, few enough per second.
const FRAME := 320
## Who a packet is for.
const TEAM := 0
const ALL := 1
## Only the sender's squad (Squads: the friends who share their code), on their own team.
const SQUAD := 2
## A packet's bytes are FRAME mu-law samples; nothing else (the server stamps the sender).
const BIAS := 0x84
const CLIP := 32635


## One 16-bit sample (-32768..32767) as a mu-law byte (G.711).
static func encode_sample(s: int) -> int:
	var sign := 0
	if s < 0:
		sign = 0x80
		s = -s
	s = mini(s, CLIP) + BIAS
	var exponent := 7
	var mask := 0x4000
	while exponent > 0 and (s & mask) == 0:
		exponent -= 1
		mask >>= 1
	var mantissa := (s >> (exponent + 3)) & 0x0F
	return ~(sign | (exponent << 4) | mantissa) & 0xFF


## A mu-law byte back to a 16-bit sample.
static func decode_sample(b: int) -> int:
	b = ~b & 0xFF
	var sign := b & 0x80
	var exponent := (b >> 4) & 0x07
	var mantissa := b & 0x0F
	var s := ((mantissa << 3) + BIAS) << exponent
	s -= BIAS
	return -s if sign != 0 else s


## Mono samples (-1..1) at `from_rate` brought down to RATE: each output sample the average of the
## input samples it covers (a box filter: enough against aliasing for speech). `carry` keeps the
## fraction between calls ([position into the next input, unused partial sum, its count]).
static func downsample(samples: PackedFloat32Array, from_rate: float, carry: Array = [0.0, 0.0, 0]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var step := from_rate / RATE
	var pos: float = carry[0]
	var sum: float = carry[1]
	var count: int = carry[2]
	for s in samples:
		sum += s
		count += 1
		pos += 1.0
		if pos >= step:
			pos -= step
			out.append(sum / count)
			sum = 0.0
			count = 0
	carry[0] = pos
	carry[1] = sum
	carry[2] = count
	return out


## Samples (-1..1) at RATE as mu-law bytes.
static func encode(samples: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(samples.size())
	for i in samples.size():
		out[i] = encode_sample(int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	return out


## Mu-law bytes as samples (-1..1) at RATE.
static func decode(bytes: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(bytes.size())
	for i in bytes.size():
		out[i] = decode_sample(bytes[i]) / 32768.0
	return out


## Server: who hears `sender`'s packet on `channel` (TEAM, ALL or SQUAD). `teams`: peer id ->
## team, for everyone in the match (-1: no team, as in free-for-all, where TEAM reaches nobody);
## `muted_by`: peer id -> {peer ids they muted: true}; `squads`: peer id -> squad code (Squads).
## SQUAD reaches the teammates with the sender's code (never the other team, even a mate the full
## team pushed over), and is TEAM for a sender with no code. Never the sender; a bad channel is TEAM.
static func route(sender: int, channel: int, teams: Dictionary, muted_by: Dictionary = {}, squads: Dictionary = {}) -> Array[int]:
	var out: Array[int] = []
	var mine: int = teams.get(sender, -1)
	var code: String = squads.get(sender, "") if channel == SQUAD else ""
	for id: int in teams:
		if id == sender:
			continue
		if channel != ALL and (mine < 0 or teams[id] != mine):
			continue
		if code != "" and squads.get(id, "") != code:
			continue
		if (muted_by.get(id, {}) as Dictionary).has(sender):
			continue
		out.append(id)
	return out


## Whether a packet received from a client is one to pass on: FRAME bytes or fewer, not empty.
static func valid_packet(bytes: PackedByteArray) -> bool:
	return bytes.size() > 0 and bytes.size() <= FRAME
