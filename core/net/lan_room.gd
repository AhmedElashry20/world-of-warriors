class_name LanRoom
extends Node
## Playing with a friend in the same place (the owner, Dec 17: "لو ٢ في مكان واحد اقدر اخليهم
## يلعبو مع بعض عن طريق البلوتوث او الواي فاي"): one phone opens a room (it hosts the match and plays
## in it, range.gd's "host") and says so on the local network once a second; the other lists the
## rooms it hears and joins one by the address the word came from. A phone's own hotspot with no
## internet is such a network too. Bluetooth is not used: Godot has no Bluetooth networking, and
## two phones that can pair can share a hotspot. Where a network keeps broadcasts from phones (some
## routers, some Android builds), the room's address is typed in instead (the host shows its own).

## The port rooms are announced on (the match itself is on the game's own, 7777).
const PORT := 7778
## Every packet starts with it: anything else on the port is not ours.
const MAGIC := "wow-room"
## Seconds between a host's words, and after which a room not heard from is gone.
const EVERY := 1.0
const FORGET := 3.5
## The largest word read (a room's is about 150 bytes); anything longer is not ours.
const MOST := 512
## The most rooms listed (a busy network is not a reason to grow without end).
const MOST_ROOMS := 8

signal rooms_changed

## Host: what each word says (made by `room_info`; "n" refreshed from `count` each time).
var info: Dictionary = {}
## Host: players in the room now (a Callable returning an int); unset: info's own "n".
var count: Callable
## Listener: the rooms heard, by the address each was heard from -> its info plus "seen" (msec).
var rooms: Dictionary = {}

var _udp: PacketPeerUDP
var _left := 0.0
var _hosting := false


## What a room says of itself: the protocol (a joiner with another build is told before it
## tries), the match's port, place and kind, the squad code the joiner takes (so both land on one
## team), the room's name (the phone's model) and its players.
static func room_info(protocol: int, port: int, map: String, match_mode: String, code: String, name: String, players := 1) -> Dictionary:
	return {"m": MAGIC, "v": protocol, "port": port, "map": map, "match": match_mode, "code": code, "name": name.left(32), "n": players}


static func pack(room: Dictionary) -> PackedByteArray:
	return JSON.stringify(room).to_utf8_buffer()


## A word heard, as a room's info; {} when it is not one (anything can arrive on a port: only the
## known keys, of the right kinds and in range, are kept).
static func unpack(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MOST:
		return {}
	var got: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not got is Dictionary or (got as Dictionary).get("m") != MAGIC:
		return {}
	var d: Dictionary = got
	for k: String in ["v", "port", "n"]:
		if not (d.get(k) is float or d.get(k) is int):
			return {}
	for k: String in ["map", "match", "code", "name"]:
		if not d.get(k) is String:
			return {}
	var port := int(d["port"])
	if port < 1024 or port > 65535:
		return {}
	return {"m": MAGIC, "v": int(d["v"]), "port": port, "map": String(d["map"]).left(24), "match": String(d["match"]).left(8),
		"code": Squads.clean(d["code"]), "name": String(d["name"]).left(32), "n": clampi(int(d["n"]), 0, 128)}


## Whether `ip` is a home or hotspot network's (10.x, 172.16-31.x, 192.168.x), IPv4.
static func is_lan(ip: String) -> bool:
	var p := ip.split(".")
	if p.size() != 4:
		return false
	for s in p:
		if not s.is_valid_int() or int(s) < 0 or int(s) > 255:
			return false
	var a := int(p[0])
	var b := int(p[1])
	return a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168)


## This device's addresses on a home or hotspot network, of `all` (IP.get_local_addresses()).
static func lan_addresses(all: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for ip in all:
		if is_lan(ip) and not ip in out:
			out.append(ip)
	return out


## Where a host's word goes: everyone on the network (255.255.255.255), each of its networks'
## own broadcast (x.y.z.255: a phone's hotspot is often not where the first goes; a /24 is what
## homes and hotspots use) and this device itself (two windows on one computer).
static func targets(own: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = ["255.255.255.255"]
	for ip in own:
		var p := ip.split(".")
		var b := "%s.%s.%s.255" % [p[0], p[1], p[2]]
		if not b in out:
			out.append(b)
	out.append("127.0.0.1")
	return out


## This device's address to tell a friend who types it ("" off any network).
static func own_address() -> String:
	var own := lan_addresses(IP.get_local_addresses())
	# (A phone with Wi-Fi and its own hotspot both: the hotspot's, 192.168.43.x and the like, is
	# usually the one a friend is on; any is right for one on the same network.)
	return own[0] if not own.is_empty() else ""


static var _protocol := -1


## The match protocol this build speaks (range.gd's PROTOCOL; read once, when a room is listed).
static func protocol() -> int:
	if _protocol < 0:
		var sc := load("res://scenes/range/range.gd") as Script
		_protocol = int(sc.get_script_constant_map().get("PROTOCOL", 0)) if sc else 0
	return _protocol


## Host: say `room` on the network every EVERY seconds until freed.
func start_host(room: Dictionary) -> bool:
	stop()
	info = room
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	if _udp.bind(0) != OK:
		_udp = null
		return false
	_hosting = true
	_left = 0.0
	return true


## Listen for rooms; false when the port is taken (another copy of the game listening here).
func start_listen() -> bool:
	stop()
	_udp = PacketPeerUDP.new()
	if _udp.bind(PORT) != OK:
		_udp = null
		return false
	return true


func stop() -> void:
	if _udp:
		_udp.close()
	_udp = null
	_hosting = false


func _exit_tree() -> void:
	stop()


func _process(dt: float) -> void:
	if _udp == null:
		return
	if _hosting:
		_left -= dt
		if _left <= 0.0:
			_left = EVERY
			say()
		return
	hear(Time.get_ticks_msec())


## Host: the word, once, to every target.
func say() -> int:
	if count.is_valid():
		info["n"] = int(count.call())
	var bytes := pack(info)
	var sent := 0
	for to in targets(lan_addresses(IP.get_local_addresses())):
		_udp.set_dest_address(to, PORT)
		if _udp.put_packet(bytes) == OK:
			sent += 1
	return sent


## Listener: every word waiting, and rooms not heard from for FORGET seconds dropped. The room's
## address is the one the word came from, never one written in it.
func hear(now_ms: int) -> void:
	var changed := false
	var own := IP.get_local_addresses()
	own.erase("127.0.0.1")
	while _udp.get_available_packet_count() > 0:
		var bytes := _udp.get_packet()
		var from := _udp.get_packet_ip()
		var room := unpack(bytes)
		# (This device's own word coming back off the network: listed once, at 127.0.0.1.)
		if room.is_empty() or from == "" or from in own:
			continue
		if not rooms.has(from) and rooms.size() >= MOST_ROOMS:
			continue
		var was: Dictionary = rooms.get(from, {})
		room["seen"] = now_ms
		rooms[from] = room
		if was.is_empty() or was["n"] != room["n"] or was["map"] != room["map"] or was["match"] != room["match"]:
			changed = true
	for ip: String in rooms.keys():
		if now_ms - int(rooms[ip]["seen"]) > int(FORGET * 1000.0):
			rooms.erase(ip)
			changed = true
	if changed:
		rooms_changed.emit()
