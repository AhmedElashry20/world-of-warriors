extends TestCase
## Which of the game's own servers Play joins (OfficialServers, data/online/servers.json).

const LIST := {"host": "203.0.113.7", "servers": [
	{"map": "riyadh", "match": "op", "port": 7801},
	{"map": "cairo", "match": "op", "port": 7802},
	{"map": "riyadh", "match": "tdm", "port": 7811}]}


func test_same_map_and_mode() -> void:
	var s := OfficialServers.find("cairo", "op", LIST)
	check(s.get("address") == "203.0.113.7" and s.get("port") == 7802 and s.get("map") == "cairo",
		"cairo op joins cairo's op server (got %s)" % [s])


func test_other_map_same_mode() -> void:
	var s := OfficialServers.find("baghdad", "op", LIST)
	check(s.get("port") == 7801 and s.get("match") == "op", "a map with no server joins the mode's first (got %s)" % [s])


func test_no_host_no_server() -> void:
	var no_host := LIST.duplicate(true)
	no_host["host"] = ""
	check(OfficialServers.find("riyadh", "op", no_host).is_empty(), "no host set: played on the device")
	check(not OfficialServers.any(no_host) and OfficialServers.any(LIST), "and no squad code is offered, only friends beside him")


func test_unknown_mode() -> void:
	check(OfficialServers.find("riyadh", "story", LIST).is_empty(), "a mode with no server: none")


func test_shipped_file_reads() -> void:
	# The file itself: JSON with a host field and a server for each port run_servers.sh starts.
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(OfficialServers.FILE))
	check(all is Dictionary and all.has("host") and (all["servers"] as Array).size() >= 1,
		"data/online/servers.json reads as the list")
