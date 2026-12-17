extends TestCase
## Playing with a friend in the same place (LanRoom): a room's word on the network, what a
## listener keeps of it, and the room a phone opens from the lobby.


func test_a_room_word_goes_and_comes_back_whole() -> void:
	var room := LanRoom.room_info(36, 7777, "riyadh", "op", "ABC234", "SM-A546E", 1)
	var back := LanRoom.unpack(LanRoom.pack(room))
	check_eq(back["port"], 7777, "port")
	check_eq(back["map"], "riyadh", "place")
	check_eq(back["match"], "op", "kind")
	check_eq(back["code"], "ABC234", "squad code")
	check_eq(back["v"], 36, "protocol")
	check(LanRoom.pack(room).size() < LanRoom.MOST, "a room's word is well under the most read")


func test_anything_else_on_the_port_is_not_a_room() -> void:
	check(LanRoom.unpack(PackedByteArray()).is_empty(), "nothing")
	check(LanRoom.unpack("hello".to_utf8_buffer()).is_empty(), "not JSON")
	check(LanRoom.unpack(JSON.stringify({"m": "other", "v": 1}).to_utf8_buffer()).is_empty(), "another game's")
	var bad := LanRoom.room_info(36, 22, "riyadh", "op", "", "x")
	check(LanRoom.unpack(LanRoom.pack(bad)).is_empty(), "a port below 1024")
	var wrong := LanRoom.room_info(36, 7777, "riyadh", "op", "", "x")
	wrong["map"] = 5
	check(LanRoom.unpack(LanRoom.pack(wrong)).is_empty(), "a place that is not words")
	var long := PackedByteArray()
	long.resize(LanRoom.MOST + 1)
	check(LanRoom.unpack(long).is_empty(), "too long")
	var odd := LanRoom.room_info(36, 7777, "riyadh", "op", "not a code!", "x")
	check_eq(LanRoom.unpack(LanRoom.pack(odd))["code"], "", "a squad code that is not one is dropped")


func test_home_and_hotspot_addresses() -> void:
	for ip: String in ["192.168.1.5", "192.168.43.1", "10.0.0.7", "172.20.10.2"]:
		check(LanRoom.is_lan(ip), ip + " is a home or hotspot address")
	for ip: String in ["127.0.0.1", "8.8.8.8", "172.32.0.1", "fe80::1", "192.168.1", "192.168.1.300", ""]:
		check(not LanRoom.is_lan(ip), ip + " is not")
	check_eq(LanRoom.lan_addresses(PackedStringArray(["127.0.0.1", "192.168.43.1", "fe80::1", "192.168.43.1"])), PackedStringArray(["192.168.43.1"]), "only home addresses, once each")


func test_a_room_is_said_everywhere_on_the_network_and_to_this_device() -> void:
	var to := LanRoom.targets(PackedStringArray(["192.168.43.1", "10.0.0.7"]))
	check("255.255.255.255" in to, "everyone")
	check("192.168.43.255" in to and "10.0.0.255" in to, "each network's own broadcast (a hotspot's)")
	check("127.0.0.1" in to, "this device (two windows)")


func test_a_friends_room_plays_the_lobby_battle_with_two_on_a_team_at_least() -> void:
	var m := preload("res://scenes/main_menu/main_menu.gd").local_match("cairo", "tdm", 4)
	check_eq(m, {"map": "cairo", "match": "tdm", "squad": 4}, "the lobby's team match")
	m = preload("res://scenes/main_menu/main_menu.gd").local_match("range", "training", 1)
	check_eq(m["match"], "op", "training is not played with a friend: the battle")
	check_eq(m["map"], String(CityMap.CITIES[0]), "on a city")
	check_eq(m["squad"], 2, "solo becomes a pair: the friend is on the host's team")


func test_a_listener_hears_a_host_on_this_device() -> void:
	var host := LanRoom.new()
	var ear := LanRoom.new()
	var heard := ear.start_listen()
	check(heard, "the room port is free")
	if not heard:
		host.free()
		ear.free()
		return
	check(host.start_host(LanRoom.room_info(LanRoom.protocol(), 7777, "dubai", "op", "ABC234", "test", 1)), "a host binds")
	check(host.say() >= 1, "the word goes out")
	var waited := 0
	while ear.rooms.is_empty() and waited < 50:
		OS.delay_msec(10)
		ear.hear(Time.get_ticks_msec())
		waited += 1
	check(ear.rooms.has("127.0.0.1"), "heard from this device")
	if ear.rooms.has("127.0.0.1"):
		check_eq(ear.rooms["127.0.0.1"]["map"], "dubai", "its place")
		check_eq(ear.rooms["127.0.0.1"]["v"], LanRoom.protocol(), "this build's protocol (36 or later)")
	# Not heard from for longer than FORGET: gone.
	ear.hear(Time.get_ticks_msec() + int(LanRoom.FORGET * 1000.0) + 100)
	check(ear.rooms.is_empty(), "a room not heard from is forgotten")
	host.stop()
	ear.stop()
	host.free()
	ear.free()
