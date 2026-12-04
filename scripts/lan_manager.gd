extends Node

signal peer_list_changed
signal server_discovered(server_info: Dictionary)
signal discovered_servers_changed(servers: Array[Dictionary])
signal connection_state_changed(state: String)
signal time_sync_updated(ping_ms: int, offset_ms: float)
signal match_state_changed(is_active: bool, remaining_sec: float)
signal match_finished(standings: Array[Dictionary])
signal leaderboard_updated(entries: Array[Dictionary])

const DEFAULT_TCP_PORT: int = 41778
const DISCOVERY_PORT: int = 41777
const DISCOVERY_MAGIC := "DRY_FRUIT_NINJA_LAN_V1"
const DEFAULT_MATCH_DURATION_SEC: float = 90.0
const LEADERBOARD_PATH := "user://leaderboard.cfg"
const MAX_LEADERBOARD_ENTRIES: int = 10

enum NetMode {
	SOLO,
	HOST,
	CLIENT,
}

var mode: NetMode = NetMode.SOLO
var local_player_name: String = "Player"
var tcp_port: int = DEFAULT_TCP_PORT
var max_players: int = 4

# Connected players keyed by peer_id -> { id, name, score, hp, tool_id, ping_ms, color }
var players: Dictionary = {}

# UDP Discovery
var _udp_broadcaster: PacketPeerUDP
var _udp_listener: PacketPeerUDP
var _broadcast_timer: float = 0.0
var _prune_timer: float = 0.0
var discovered_servers: Dictionary = {} # "ip:port" -> Dictionary

# Time Sync (NTP-style offset estimation)
var ping_ms: int = 0
var clock_offset_ms: float = 0.0
var _best_rtt_ms: float = 999999.0
var _time_sync_timer: float = 0.0

# Match Timer (synced across LAN)
var lan_match_active: bool = false
var match_duration_sec: float = DEFAULT_MATCH_DURATION_SEC
var _match_start_server_ms: int = 0
var _match_end_server_ms: int = 0

# Persistent Leaderboard
var leaderboard_entries: Array[Dictionary] = []

const PLAYER_COLORS := [
	Color(0.35, 0.78, 1.0),
	Color(1.0, 0.55, 0.25),
	Color(0.45, 0.95, 0.45),
	Color(0.95, 0.45, 0.85),
]


func _ready() -> void:
	local_player_name = "Ninja_%d" % (randi() % 900 + 100)
	load_leaderboard()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _exit_tree() -> void:
	stop_networking()
	stop_discovery_listener()


func _process(delta: float) -> void:
	if mode == NetMode.HOST:
		_broadcast_timer += delta
		if _broadcast_timer >= 0.8:
			_broadcast_timer = 0.0
			_send_discovery_beacon()

		if lan_match_active:
			var now_ms := Time.get_ticks_msec()
			if now_ms >= _match_end_server_ms:
				_finish_lan_match()

	elif mode == NetMode.CLIENT:
		_time_sync_timer += delta
		if _time_sync_timer >= 1.2:
			_time_sync_timer = 0.0
			_send_time_ping()

		if lan_match_active and get_match_remaining_sec() <= 0.0:
			# Wait briefly for authoritative finish RPC from host
			pass

	if _udp_listener != null:
		_poll_discovery_listener()
		_prune_timer += delta
		if _prune_timer >= 1.0:
			_prune_timer = 0.0
			_prune_stale_servers()


# --- Public LAN Session API ---

func is_lan_active() -> bool:
	return mode != NetMode.SOLO


func is_lan_host() -> bool:
	return mode == NetMode.HOST


func is_peer_connected() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func host_lan_game(player_name: String = "", port: int = DEFAULT_TCP_PORT, duration_sec: float = DEFAULT_MATCH_DURATION_SEC) -> int:
	stop_networking()
	if not player_name.strip_edges().is_empty():
		local_player_name = player_name.strip_edges()
	tcp_port = port
	match_duration_sec = maxf(duration_sec, 15.0)

	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("0.0.0.0")
	var err := peer.create_server(tcp_port, maxi(max_players - 1, 1))
	if err != OK:
		peer = ENetMultiplayerPeer.new()
		err = peer.create_server(tcp_port, maxi(max_players - 1, 1))
	if err != OK:
		connection_state_changed.emit("Host failed (err %d). Check Wi-Fi & Android INTERNET permission." % err)
		return err

	multiplayer.multiplayer_peer = peer
	mode = NetMode.HOST
	players.clear()
	_register_player_local(1, local_player_name, _get_equipped_tool_id())
	_start_udp_broadcaster()
	start_lan_match(match_duration_sec)
	connection_state_changed.emit("Hosting on port %d" % tcp_port)
	return OK


func join_lan_game(host_ip: String, port: int = DEFAULT_TCP_PORT, player_name: String = "") -> int:
	stop_networking()
	if not player_name.strip_edges().is_empty():
		local_player_name = player_name.strip_edges()
	tcp_port = port

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host_ip.strip_edges(), port)
	if err != OK:
		connection_state_changed.emit("Connect failed (error %d)" % err)
		return err

	multiplayer.multiplayer_peer = peer
	mode = NetMode.CLIENT
	_best_rtt_ms = 999999.0
	clock_offset_ms = 0.0
	ping_ms = 0
	connection_state_changed.emit("Connecting to %s:%d..." % [host_ip, port])
	return OK


func stop_networking() -> void:
	_stop_udp_broadcaster()
	lan_match_active = false
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	mode = NetMode.SOLO
	players.clear()
	peer_list_changed.emit()
	match_state_changed.emit(false, 0.0)
	connection_state_changed.emit("Solo Mode")


func start_lan_match(duration_sec: float = DEFAULT_MATCH_DURATION_SEC) -> void:
	if mode != NetMode.HOST:
		return
	match_duration_sec = maxf(duration_sec, 15.0)
	_match_start_server_ms = Time.get_ticks_msec()
	_match_end_server_ms = _match_start_server_ms + int(match_duration_sec * 1000.0)
	lan_match_active = true
	for pid in players.keys():
		players[pid]["score"] = 0
		players[pid]["hp"] = 100
	if is_peer_connected() and not multiplayer.get_peers().is_empty():
		_rpc_sync_players.rpc(players)
		_rpc_match_started.rpc(_match_start_server_ms, _match_end_server_ms)
	peer_list_changed.emit()
	match_state_changed.emit(true, match_duration_sec)


# --- UDP Discovery ---

func start_discovery_listener(port: int = DISCOVERY_PORT) -> int:
	if _udp_listener != null:
		return OK
	var udp := PacketPeerUDP.new()
	var err := udp.bind(port)
	if err != OK:
		# Fallback if port is already occupied by another client on same host
		return err
	_udp_listener = udp
	return OK


func stop_discovery_listener() -> void:
	if _udp_listener != null:
		_udp_listener.close()
		_udp_listener = null


func _start_udp_broadcaster() -> void:
	_stop_udp_broadcaster()
	var udp := PacketPeerUDP.new()
	udp.set_broadcast_enabled(true)
	_udp_broadcaster = udp
	_send_discovery_beacon()


func _stop_udp_broadcaster() -> void:
	if _udp_broadcaster != null:
		_udp_broadcaster.close()
		_udp_broadcaster = null


func _send_discovery_beacon() -> void:
	if _udp_broadcaster == null:
		return
	var payload := {
		"magic": DISCOVERY_MAGIC,
		"host_name": local_player_name,
		"tcp_port": tcp_port,
		"players": players.size(),
		"max_players": max_players,
		"match_active": lan_match_active,
		"remaining_sec": snappedf(get_match_remaining_sec(), 0.1),
		"server_ms": Time.get_ticks_msec(),
	}
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	_udp_broadcaster.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_udp_broadcaster.put_packet(bytes)
	# Send subnet-directed broadcasts (critical for Android Wi-Fi hotspots)
	for ip_addr in get_local_lan_ips():
		var parts := ip_addr.split(".")
		if parts.size() == 4:
			var bcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			_udp_broadcaster.set_dest_address(bcast, DISCOVERY_PORT)
			_udp_broadcaster.put_packet(bytes)
	# Also send to localhost so local multi-instance LAN testing works cleanly
	_udp_broadcaster.set_dest_address("127.0.0.1", DISCOVERY_PORT)
	_udp_broadcaster.put_packet(bytes)


func get_local_lan_ips() -> PackedStringArray:
	var result := PackedStringArray()
	for addr in IP.get_local_addresses():
		if addr.contains(":") or addr.begins_with("127.") or addr == "0.0.0.0":
			continue
		if not result.has(addr):
			result.append(addr)
	return result


func _poll_discovery_listener() -> void:
	while _udp_listener != null and _udp_listener.get_available_packet_count() > 0:
		var pkt := _udp_listener.get_packet()
		var sender_ip := _udp_listener.get_packet_ip()
		if sender_ip.is_empty():
			sender_ip = "127.0.0.1"
		var parsed = JSON.parse_string(pkt.get_string_from_utf8())
		if not (parsed is Dictionary):
			continue
		var dict := parsed as Dictionary
		if str(dict.get("magic", "")) != DISCOVERY_MAGIC:
			continue
		var port := int(dict.get("tcp_port", DEFAULT_TCP_PORT))
		var key := "%s:%d" % [sender_ip, port]
		var entry := {
			"key": key,
			"ip": sender_ip,
			"port": port,
			"host_name": str(dict.get("host_name", "LAN Host")),
			"players": int(dict.get("players", 1)),
			"max_players": int(dict.get("max_players", max_players)),
			"match_active": bool(dict.get("match_active", false)),
			"remaining_sec": float(dict.get("remaining_sec", 0.0)),
			"last_seen_ms": Time.get_ticks_msec(),
		}
		discovered_servers[key] = entry
		server_discovered.emit(entry)
		discovered_servers_changed.emit(get_discovered_servers())


func _prune_stale_servers() -> void:
	var now_ms := Time.get_ticks_msec()
	var removed := false
	for key in discovered_servers.keys():
		var entry: Dictionary = discovered_servers[key]
		if now_ms - int(entry.get("last_seen_ms", 0)) > 3500:
			discovered_servers.erase(key)
			removed = true
	if removed:
		discovered_servers_changed.emit(get_discovered_servers())


func get_discovered_servers() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for key in discovered_servers.keys():
		list.append(discovered_servers[key])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("last_seen_ms", 0)) > int(b.get("last_seen_ms", 0))
	)
	return list


# --- Time Sync (NTP-style offset & synced match timer) ---

func get_synced_server_ms() -> int:
	if mode == NetMode.CLIENT:
		return Time.get_ticks_msec() + int(roundf(clock_offset_ms))
	return Time.get_ticks_msec()


func get_match_remaining_sec() -> float:
	if not lan_match_active:
		return 0.0
	var rem_ms := _match_end_server_ms - get_synced_server_ms()
	return maxf(0.0, float(rem_ms) / 1000.0)


func _send_time_ping() -> void:
	if mode != NetMode.CLIENT or not is_peer_connected():
		return
	_rpc_time_ping.rpc_id(1, Time.get_ticks_msec())


@rpc("any_peer", "unreliable")
func _rpc_time_ping(client_send_ms: int) -> void:
	if mode != NetMode.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var server_now := Time.get_ticks_msec()
	_rpc_time_pong.rpc_id(sender_id, client_send_ms, server_now, _match_start_server_ms, _match_end_server_ms, lan_match_active)


@rpc("authority", "unreliable")
func _rpc_time_pong(client_send_ms: int, server_recv_ms: int, match_start_ms: int, match_end_ms: int, is_active: bool) -> void:
	var client_recv_ms := Time.get_ticks_msec()
	var rtt := maxi(0, client_recv_ms - client_send_ms)
	var sample_offset := float(server_recv_ms) + float(rtt) * 0.5 - float(client_recv_ms)

	if float(rtt) <= _best_rtt_ms + 4.0:
		_best_rtt_ms = minf(_best_rtt_ms, float(rtt))
		clock_offset_ms = sample_offset if ping_ms == 0 else lerpf(clock_offset_ms, sample_offset, 0.35)
	else:
		clock_offset_ms = lerpf(clock_offset_ms, sample_offset, 0.12)

	ping_ms = rtt
	_match_start_server_ms = match_start_ms
	_match_end_server_ms = match_end_ms
	lan_match_active = is_active
	time_sync_updated.emit(ping_ms, clock_offset_ms)

	if players.has(multiplayer.get_unique_id()):
		_rpc_update_ping.rpc_id(1, ping_ms)


@rpc("any_peer", "unreliable")
func _rpc_update_ping(reported_ping_ms: int) -> void:
	if mode != NetMode.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if players.has(sender_id):
		players[sender_id]["ping_ms"] = reported_ping_ms
		_rpc_sync_players.rpc(players)
		peer_list_changed.emit()


# --- Player & Score Sync ---

func report_local_stats(new_score: int, new_hp: int, tool_id: String) -> void:
	if mode == NetMode.SOLO:
		return
	var my_id := multiplayer.get_unique_id()
	if players.has(my_id):
		players[my_id]["score"] = new_score
		players[my_id]["hp"] = new_hp
		players[my_id]["tool_id"] = tool_id
	if mode == NetMode.HOST:
		if is_peer_connected() and not multiplayer.get_peers().is_empty():
			_rpc_sync_players.rpc(players)
		peer_list_changed.emit()
	elif is_peer_connected():
		_rpc_submit_player_stats.rpc_id(1, new_score, new_hp, tool_id)


func get_sorted_match_standings() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for pid in players.keys():
		arr.append((players[pid] as Dictionary).duplicate())
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("score", 0)) > int(b.get("score", 0))
	)
	return arr


func _register_player_local(peer_id: int, p_name: String, tool_id: String) -> void:
	var color_idx := players.size() % PLAYER_COLORS.size()
	players[peer_id] = {
		"id": peer_id,
		"name": p_name,
		"score": 0,
		"hp": 100,
		"tool_id": tool_id,
		"ping_ms": 0,
		"color": PLAYER_COLORS[color_idx],
	}
	peer_list_changed.emit()


func _get_equipped_tool_id() -> String:
	if GameManager != null:
		return GameManager.equipped_tool
	return "iron_rod"


func _on_peer_connected(peer_id: int) -> void:
	if mode == NetMode.HOST:
		_register_player_local(peer_id, "Player_%d" % peer_id, "iron_rod")
		_rpc_sync_players.rpc(players)
		_rpc_sync_leaderboard.rpc_id(peer_id, leaderboard_entries)
		if lan_match_active:
			_rpc_match_started.rpc_id(peer_id, _match_start_server_ms, _match_end_server_ms)


func _on_peer_disconnected(peer_id: int) -> void:
	if players.has(peer_id):
		players.erase(peer_id)
		peer_list_changed.emit()
	if mode == NetMode.HOST:
		_rpc_sync_players.rpc(players)


func _on_connected_to_server() -> void:
	connection_state_changed.emit("Connected to LAN match")
	_rpc_register_client.rpc_id(1, local_player_name, _get_equipped_tool_id())
	_send_time_ping()


func _on_connection_failed() -> void:
	stop_networking()
	connection_state_changed.emit("Connection failed")


func _on_server_disconnected() -> void:
	stop_networking()
	connection_state_changed.emit("Host disconnected")


@rpc("any_peer", "reliable")
func _rpc_register_client(p_name: String, tool_id: String) -> void:
	if mode != NetMode.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var clean_name := p_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Player_%d" % sender_id
	_register_player_local(sender_id, clean_name, tool_id)
	_rpc_sync_players.rpc(players)


@rpc("any_peer", "reliable")
func _rpc_submit_player_stats(new_score: int, new_hp: int, tool_id: String) -> void:
	if mode != NetMode.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not players.has(sender_id):
		return
	players[sender_id]["score"] = maxi(0, new_score)
	players[sender_id]["hp"] = clampi(new_hp, 0, 100)
	players[sender_id]["tool_id"] = tool_id
	_rpc_sync_players.rpc(players)
	peer_list_changed.emit()


@rpc("authority", "reliable")
func _rpc_sync_players(server_players: Dictionary) -> void:
	players = server_players.duplicate(true)
	peer_list_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_match_started(start_ms: int, end_ms: int) -> void:
	_match_start_server_ms = start_ms
	_match_end_server_ms = end_ms
	lan_match_active = true
	match_state_changed.emit(true, get_match_remaining_sec())


func _finish_lan_match() -> void:
	if mode != NetMode.HOST or not lan_match_active:
		return
	lan_match_active = false
	var standings := get_sorted_match_standings()
	for entry in standings:
		record_leaderboard_score(
			str(entry.get("name", "Player")),
			int(entry.get("score", 0)),
			str(entry.get("tool_id", "iron_rod")),
			"LAN"
		)
	_rpc_sync_leaderboard.rpc(leaderboard_entries)
	_rpc_match_finished.rpc(standings)


@rpc("authority", "call_local", "reliable")
func _rpc_match_finished(standings: Array[Dictionary]) -> void:
	lan_match_active = false
	match_state_changed.emit(false, 0.0)
	match_finished.emit(standings)


# --- Persistent Leaderboard ---

func record_leaderboard_score(p_name: String, run_score: int, tool_id: String, match_mode: String = "Solo") -> void:
	if run_score <= 0:
		return
	var clean_name := p_name.strip_edges()
	if clean_name.is_empty():
		clean_name = local_player_name
	leaderboard_entries.append({
		"name": clean_name,
		"score": run_score,
		"tool_id": tool_id,
		"mode": match_mode,
		"timestamp": Time.get_datetime_string_from_system(false, true),
	})
	leaderboard_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("score", 0)) > int(b.get("score", 0))
	)
	if leaderboard_entries.size() > MAX_LEADERBOARD_ENTRIES:
		leaderboard_entries.resize(MAX_LEADERBOARD_ENTRIES)
	save_leaderboard()
	leaderboard_updated.emit(leaderboard_entries)
	if mode == NetMode.HOST and multiplayer.multiplayer_peer != null:
		_rpc_sync_leaderboard.rpc(leaderboard_entries)


func save_leaderboard() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("leaderboard", "entries", leaderboard_entries)
	cfg.save(LEADERBOARD_PATH)


func load_leaderboard() -> void:
	var cfg := ConfigFile.new()
	leaderboard_entries.clear()
	if cfg.load(LEADERBOARD_PATH) == OK:
		var raw = cfg.get_value("leaderboard", "entries", [])
		if raw is Array:
			for item in raw:
				if item is Dictionary:
					leaderboard_entries.append(item)
	leaderboard_updated.emit(leaderboard_entries)


@rpc("authority", "reliable")
func _rpc_sync_leaderboard(entries: Array[Dictionary]) -> void:
	leaderboard_entries = entries.duplicate(true)
	save_leaderboard()
	leaderboard_updated.emit(leaderboard_entries)
