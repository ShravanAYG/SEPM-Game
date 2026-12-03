extends Control

@onready var _name_input: LineEdit = %NameInput
@onready var _status_label: Label = %StatusLabel
@onready var _host_button: Button = %HostButton
@onready var _leave_button: Button = %LeaveButton
@onready var _ip_input: LineEdit = %IpInput
@onready var _join_manual_button: Button = %JoinManualButton
@onready var _servers_box: VBoxContainer = %ServersBox
@onready var _leaderboard_box: VBoxContainer = %LeaderboardBox
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_host_button.pressed.connect(_on_host_pressed)
	_leave_button.pressed.connect(_on_leave_pressed)
	_join_manual_button.pressed.connect(_on_join_manual_pressed)
	_close_button.pressed.connect(close_menu)

	if LanManager != null:
		_name_input.text = LanManager.local_player_name
		LanManager.connection_state_changed.connect(_on_connection_state_changed)
		LanManager.discovered_servers_changed.connect(_refresh_servers)
		LanManager.leaderboard_updated.connect(_refresh_leaderboard)
		LanManager.peer_list_changed.connect(_refresh_status)


func open_menu() -> void:
	visible = true
	if LanManager != null:
		_name_input.text = LanManager.local_player_name
		LanManager.start_discovery_listener()
		_refresh_servers(LanManager.get_discovered_servers())
		_refresh_leaderboard(LanManager.leaderboard_entries)
		_refresh_status()


func close_menu() -> void:
	visible = false


func _on_host_pressed() -> void:
	if LanManager == null:
		return
	var p_name := _name_input.text.strip_edges()
	LanManager.host_lan_game(p_name)
	_refresh_status()


func _on_leave_pressed() -> void:
	if LanManager == null:
		return
	LanManager.stop_networking()
	_refresh_status()


func _on_join_manual_pressed() -> void:
	if LanManager == null:
		return
	var ip := _ip_input.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	LanManager.join_lan_game(ip, LanManager.DEFAULT_TCP_PORT, _name_input.text.strip_edges())
	_refresh_status()


func _on_join_discovered(ip: String, port: int) -> void:
	if LanManager == null:
		return
	LanManager.join_lan_game(ip, port, _name_input.text.strip_edges())
	_refresh_status()


func _on_connection_state_changed(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg
	_refresh_status()


func _refresh_status() -> void:
	if LanManager == null or _status_label == null:
		return
	if not LanManager.is_lan_active():
		_status_label.text = "Status: Solo Mode"
		_leave_button.disabled = true
	elif LanManager.is_lan_host():
		var ips := LanManager.get_local_lan_ips()
		var ip_str := ", ".join(ips) if not ips.is_empty() else "127.0.0.1"
		_status_label.text = "Hosting on %s:%d (%d players)" % [
			ip_str,
			LanManager.tcp_port,
			LanManager.players.size(),
		]
		_leave_button.disabled = false
	else:
		_status_label.text = "Status: Client | Ping: %d ms | Offset: %+.0f ms" % [
			LanManager.ping_ms,
			LanManager.clock_offset_ms,
		]
		_leave_button.disabled = false


func _refresh_servers(servers: Array[Dictionary]) -> void:
	if _servers_box == null:
		return
	for child in _servers_box.get_children():
		child.queue_free()

	if servers.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Listening for LAN hosts on UDP %d..." % LanManager.DISCOVERY_PORT
		empty_lbl.add_theme_color_override("font_color", Color(0.75, 0.78, 0.82))
		_servers_box.add_child(empty_lbl)
		return

	for srv in servers:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.text = "%s (%s:%d) — %d/%d players" % [
			str(srv.get("host_name", "LAN Host")),
			str(srv.get("ip", "127.0.0.1")),
			int(srv.get("port", LanManager.DEFAULT_TCP_PORT)),
			int(srv.get("players", 1)),
			int(srv.get("max_players", 4)),
		]
		var join_btn := Button.new()
		join_btn.text = "Join"
		join_btn.custom_minimum_size = Vector2(96, 46)
		join_btn.pressed.connect(_on_join_discovered.bind(str(srv.get("ip", "127.0.0.1")), int(srv.get("port", LanManager.DEFAULT_TCP_PORT))))
		row.add_child(info)
		row.add_child(join_btn)
		_servers_box.add_child(row)


func _refresh_leaderboard(entries: Array[Dictionary]) -> void:
	if _leaderboard_box == null:
		return
	for child in _leaderboard_box.get_children():
		child.queue_free()

	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No recorded scores yet — smash some nuts!"
		empty_lbl.add_theme_color_override("font_color", Color(0.75, 0.78, 0.82))
		_leaderboard_box.add_child(empty_lbl)
		return

	for i in range(entries.size()):
		var e := entries[i]
		var lbl := Label.new()
		lbl.text = "#%d  %s — %d pts (%s | %s)" % [
			i + 1,
			str(e.get("name", "Player")),
			int(e.get("score", 0)),
			str(e.get("tool_id", "iron_rod")),
			str(e.get("mode", "Solo")),
		]
		if i == 0:
			lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.3))
		_leaderboard_box.add_child(lbl)
