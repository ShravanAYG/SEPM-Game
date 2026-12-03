extends RigidBody3D

const HitPlumeFx = preload("res://scripts/hit_plume.gd")
const CrackParticlesFx = preload("res://scripts/crack_particles.gd")
const FloatingPopupFx = preload("res://scripts/floating_popup.gd")

signal score_changed(new_score: int)
signal health_changed(new_hp: int, max_hp: int)
signal tool_changed(tool_id: String)

enum SwingState {
	IDLE,
	SWINGING_DOWN,
	HOLDING,
	RETURNING,
}

@export var tool_catalog: Array[ToolData] = [
	preload("res://resources/tools/iron_rod.tres"),
	preload("res://resources/tools/mallet.tres"),
	preload("res://resources/tools/electric_saw.tres"),
]
@export var pivot_world_position: Vector3 = Vector3(-1.45, -2.15, 1.95)
@export var target_world_position: Vector3 = Vector3(0.0, -2.35, 1.005)
@export var pivot_local_offset: Vector3 = Vector3(0.0, -0.63, -0.95)
@export var ready_angle_deg: float = -5.0
@export var strike_angle_deg: float = 82.0
@export var swing_down_duration: float = 0.085
@export var hold_duration: float = 0.08
@export var return_duration: float = 0.16
@export var follow_speed: float = 22.0
@export var strike_plane_origin: Vector3 = Vector3(0.0, -2.35, 1.0)
@export var arena_bounds_min: Vector3 = Vector3(-3.0, -2.55, -4.5)
@export var arena_bounds_max: Vector3 = Vector3(6.5, -2.15, 4.0)
@export var max_hp: int = 100
@export var combo_window: float = 1.6
@export var masala_fever_duration: float = 5.0
@export var masala_fever_time_scale: float = 0.55
@export var chilli_stun_duration: float = 0.42
@export var camera_path: NodePath = NodePath("../Camera3D")
@export var score_label_path: NodePath = NodePath("../HUD/ScoreLabel")

var score: int = 0
var player_hp: int = 100
var combo: int = 0
var active_tool_id: String = "iron_rod"

var _tools_by_id: Dictionary = {}
var _tool_visuals: Dictionary = {}
var _saw_blade_pivot: Node3D
var _state: SwingState = SwingState.IDLE
var _state_time: float = 0.0
var _current_angle_deg: float = -15.0
var _swing_start_angle_deg: float = -15.0
var _swing_queued: bool = false
var _swing_id: int = 0
var _is_attack_held: bool = false
var _saw_tick_timer: float = 0.0
var _base_basis: Basis = Basis.IDENTITY
var _strike_head_offset: Vector3 = Vector3.ZERO
var _desired_pivot_position: Vector3 = Vector3.ZERO
var _camera: Camera3D
var _camera_base_pos: Vector3 = Vector3.ZERO
var _shake_strength: float = 0.0
var _hitbox: Area3D
var _hitbox_shape: CollisionShape3D
var _handle_collider: CollisionShape3D
var _head_collider: CollisionShape3D
var _aim_reticle: MeshInstance3D
var _reticle_mat: StandardMaterial3D
var _aim_world_pos: Vector3 = Vector3.ZERO
var _reticle_pulse: float = 0.0
var _score_label: Label
var _balance_label: Label
var _best_label: Label
var _health_label: Label
var _combo_label: Label
var _fever_label: Label
var _damage_flash: ColorRect
var _fever_flash: ColorRect
var _popup_layer: Control
var _shop_menu: Control
var _shop_button: Button
var _pause_overlay: Control
var _pause_button: Button
var _smash_button: Button
var _hint_label: Label
var _lan_menu: Control
var _lan_button: Button
var _match_timer_label: Label
var _sync_status_label: Label
var _live_board_panel: Control
var _live_board_list: Label
var _game_over_panel: Control
var _game_over_title_label: Label
var _game_over_score_label: Label
var _game_over_best_label: Label
var _game_over_balance_label: Label
var _tool_buttons: Dictionary = {}
var _has_mouse_aim: bool = false
var _mouse_position: Vector2 = Vector2.ZERO
var _active_touch_index: int = -1
var _drag_distance_acc: float = 0.0
var mobile_controls_mode: String = "auto" # "auto", "on", "off"
var swipe_to_smash: bool = true
var _combo_timer: float = 0.0
var _fever_timer: float = 0.0
var _stun_timer: float = 0.0
var _is_game_over: bool = false
var _flash_alpha: float = 0.0
var _pose_sync_timer: float = 0.0
var _remote_tools: Dictionary = {} # peer_id -> { root: Node3D, visuals: Dictionary, label: Label3D, target_xf: Transform3D }


func _ready() -> void:
	add_to_group("tool_controller")
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	player_hp = max_hp

	var dir := target_world_position - pivot_world_position
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		_base_basis = Basis.looking_at(dir.normalized(), Vector3.UP)

	_handle_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_head_collider = get_node_or_null("CollisionShape3D2") as CollisionShape3D
	_hitbox = get_node_or_null("Hitbox")
	if _hitbox != null:
		_hitbox.body_entered.connect(_on_hitbox_body_entered)
		_hitbox_shape = _hitbox.get_node_or_null("CollisionShape3D") as CollisionShape3D

	var local_hit_pos: Vector3 = _hitbox_shape.position if _hitbox_shape != null else Vector3(0.0186, 1.7804, -0.8562)
	var strike_rot := _base_basis * Basis(Vector3.RIGHT, -deg_to_rad(strike_angle_deg))
	_strike_head_offset = strike_rot * (local_hit_pos - pivot_local_offset)
	_desired_pivot_position = pivot_world_position
	_aim_world_pos = (pivot_world_position + _strike_head_offset).clamp(arena_bounds_min, arena_bounds_max)

	_camera = get_node_or_null(camera_path) as Camera3D
	if _camera != null:
		_camera_base_pos = _camera.position

	_current_angle_deg = ready_angle_deg
	_apply_angle(_current_angle_deg)

	_init_tools()
	_init_aim_reticle()
	_bind_hud()

	if GameManager != null:
		GameManager.equipped_tool_changed.connect(_on_game_manager_equipped_tool_changed)
		GameManager.balance_changed.connect(_on_game_manager_balance_changed)
		GameManager.best_score_changed.connect(_on_game_manager_best_score_changed)
		GameManager.tool_unlocked.connect(_on_game_manager_tool_unlocked)
		GameManager.save_reset.connect(_on_game_manager_save_reset)
		active_tool_id = GameManager.equipped_tool

	if LanManager != null:
		LanManager.peer_list_changed.connect(_refresh_lan_hud)
		LanManager.match_state_changed.connect(_on_lan_match_state_changed)
		LanManager.match_finished.connect(_on_lan_match_finished)
		LanManager.time_sync_updated.connect(_on_lan_time_sync_updated)

	equip_tool(active_tool_id)
	_update_hud()
	_refresh_lan_hud()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if SoundFX != null:
		SoundFX.set_saw_hum(false)


func _init_aim_reticle() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 8

	_reticle_mat = StandardMaterial3D.new()
	_reticle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_reticle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_reticle_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_reticle_mat.albedo_color = Color(0.55, 0.9, 1.0, 0.45)

	_aim_reticle = MeshInstance3D.new()
	_aim_reticle.name = "AimReticle"
	_aim_reticle.mesh = torus
	_aim_reticle.material_override = _reticle_mat
	_aim_reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_reticle.position = Vector3(_aim_world_pos.x, -2.79, _aim_world_pos.z)

	var parent_node := get_parent()
	if parent_node != null:
		parent_node.add_child.call_deferred(_aim_reticle)


func _init_tools() -> void:
	var legacy_bat := get_node_or_null("BloodyBatVisual") as Node3D
	if legacy_bat != null:
		legacy_bat.visible = false

	for tool_data in tool_catalog:
		if tool_data == null:
			continue
		_tools_by_id[tool_data.tool_id] = tool_data
		var vis := get_node_or_null(tool_data.visual_node_name) as Node3D
		if vis == null and tool_data.visual_scene != null:
			var inst := tool_data.visual_scene.instantiate() as Node3D
			if inst != null:
				inst.name = tool_data.visual_node_name
				add_child(inst)
				vis = inst
		if vis != null:
			vis.visible = false
			_tool_visuals[tool_data.tool_id] = vis
			if tool_data.tool_id == "electric_saw":
				_saw_blade_pivot = vis.get_node_or_null("BladePivot") as Node3D


func _bind_hud() -> void:
	_score_label = get_node_or_null(score_label_path) as Label
	var hud := get_node_or_null("../HUD")
	if hud == null:
		return

	_balance_label = hud.get_node_or_null("BalanceLabel") as Label
	_best_label = hud.get_node_or_null("BestLabel") as Label
	_health_label = hud.get_node_or_null("HealthLabel") as Label
	_combo_label = hud.get_node_or_null("ComboLabel") as Label
	_fever_label = hud.get_node_or_null("FeverLabel") as Label
	_damage_flash = hud.get_node_or_null("DamageFlash") as ColorRect
	_fever_flash = hud.get_node_or_null("FeverFlash") as ColorRect
	_popup_layer = hud.get_node_or_null("PopupLayer") as Control
	_shop_menu = hud.get_node_or_null("ShopMenu") as Control
	_shop_button = hud.get_node_or_null("ShopButton") as Button
	_pause_overlay = hud.get_node_or_null("PauseOverlay") as Control
	_pause_button = hud.get_node_or_null("PauseButton") as Button
	_smash_button = hud.get_node_or_null("SmashButton") as Button
	_hint_label = hud.get_node_or_null("HintLabel") as Label
	if _shop_button != null:
		_shop_button.pressed.connect(_toggle_shop)
	if _pause_button != null:
		_pause_button.pressed.connect(_open_pause_menu)
	if _smash_button != null:
		_smash_button.button_down.connect(_on_smash_button_down)
		_smash_button.button_up.connect(_on_smash_button_up)
	_apply_mobile_ui_mode()
	if _shop_menu != null and _shop_menu.has_method("setup"):
		var floor_mgr := get_tree().get_first_node_in_group("floor_manager")
		var floors: Array[FloorData] = floor_mgr.call("get_floor_catalog") if (floor_mgr != null and floor_mgr.has_method("get_floor_catalog")) else []
		_shop_menu.call("setup", tool_catalog, floors)

	_lan_menu = hud.get_node_or_null("LanMenu") as Control
	_lan_button = hud.get_node_or_null("LanButton") as Button
	if _lan_button != null:
		_lan_button.pressed.connect(_toggle_lan_menu)
	_match_timer_label = hud.get_node_or_null("MatchTimerLabel") as Label
	_sync_status_label = hud.get_node_or_null("SyncStatusLabel") as Label
	_live_board_panel = hud.get_node_or_null("LiveLeaderboardPanel") as Control
	if _live_board_panel != null:
		_live_board_list = _live_board_panel.find_child("LeaderboardText", true, false) as Label

	_game_over_panel = hud.get_node_or_null("GameOverPanel") as Control
	if _game_over_panel != null:
		_game_over_panel.visible = false
		_game_over_title_label = _game_over_panel.find_child("TitleLabel", true, false) as Label
		_game_over_score_label = _game_over_panel.find_child("FinalScoreLabel", true, false) as Label
		_game_over_best_label = _game_over_panel.find_child("BestScoreLabel", true, false) as Label
		_game_over_balance_label = _game_over_panel.find_child("BalanceInfoLabel", true, false) as Label
		var restart_btn := _game_over_panel.find_child("RestartButton", true, false) as Button
		if restart_btn != null:
			restart_btn.pressed.connect(restart_game)
		var go_shop_btn := _game_over_panel.find_child("GameOverShopButton", true, false) as Button
		if go_shop_btn != null:
			go_shop_btn.pressed.connect(func() -> void: _toggle_shop(true))

	var tool_bar := hud.get_node_or_null("ToolBar")
	if tool_bar != null:
		for i in range(tool_catalog.size()):
			var td := tool_catalog[i]
			if td == null:
				continue
			var btn := tool_bar.get_node_or_null(td.tool_id) as Button
			if btn != null:
				_tool_buttons[td.tool_id] = btn
				btn.pressed.connect(_on_toolbar_button_pressed.bind(td.tool_id))


func _on_toolbar_button_pressed(tool_id: String) -> void:
	if GameManager != null and not GameManager.is_tool_unlocked(tool_id):
		_refresh_toolbar_buttons()
		_toggle_shop(true)
		return
	if GameManager != null:
		if GameManager.equipped_tool != tool_id and SoundFX != null:
			SoundFX.play_equip()
		GameManager.equip_tool(tool_id)
	else:
		equip_tool(tool_id)


func _on_game_manager_equipped_tool_changed(tool_id: String) -> void:
	equip_tool(tool_id)


func _on_game_manager_balance_changed(_new_balance: int) -> void:
	_update_hud()


func _on_game_manager_best_score_changed(_new_best: int) -> void:
	_update_hud()


func _on_game_manager_tool_unlocked(_tool_id: String) -> void:
	_refresh_toolbar_buttons()


func _on_game_manager_save_reset() -> void:
	_refresh_toolbar_buttons()
	_update_hud()


func equip_tool(tool_id: String) -> void:
	if not _tools_by_id.has(tool_id):
		return
	if GameManager != null and not GameManager.is_tool_unlocked(tool_id):
		return

	active_tool_id = tool_id
	var td: ToolData = _tools_by_id[tool_id]

	for id in _tool_visuals.keys():
		var vis := _tool_visuals[id] as Node3D
		if vis != null:
			vis.visible = (id == tool_id)

	swing_down_duration = td.swing_down_duration
	return_duration = td.return_duration
	_saw_tick_timer = 0.0
	if tool_id != "electric_saw" and SoundFX != null:
		SoundFX.set_saw_hum(false)

	if _hitbox_shape != null and _hitbox_shape.shape is CapsuleShape3D:
		var cap := _hitbox_shape.shape as CapsuleShape3D
		cap.radius = td.hitbox_radius
		cap.height = td.hitbox_height

	_update_physics_colliders(tool_id)
	_refresh_toolbar_buttons()
	if LanManager != null and LanManager.is_lan_active():
		LanManager.report_local_stats(score, player_hp, active_tool_id)
	tool_changed.emit(tool_id)


func _update_physics_colliders(tool_id: String) -> void:
	if _handle_collider != null and _handle_collider.shape is CapsuleShape3D:
		var handle_cap := _handle_collider.shape as CapsuleShape3D
		handle_cap.radius = 0.14 if tool_id == "iron_rod" else (0.20 if tool_id == "electric_saw" else 0.278)
	if _head_collider != null:
		_head_collider.disabled = (tool_id != "mallet")


func _refresh_toolbar_buttons() -> void:
	for i in range(tool_catalog.size()):
		var td := tool_catalog[i]
		if td == null or not _tool_buttons.has(td.tool_id):
			continue
		var btn := _tool_buttons[td.tool_id] as Button
		var unlocked := GameManager == null or GameManager.is_tool_unlocked(td.tool_id)
		var slot := i + 1
		if unlocked:
			btn.text = "[%d] %s (%d dmg)" % [slot, td.display_name, td.damage]
		else:
			btn.text = "[%d] %s (%d pts)" % [slot, td.display_name, td.cost]
		btn.button_pressed = (td.tool_id == active_tool_id)


func _open_pause_menu() -> void:
	if _pause_overlay != null and _pause_overlay.has_method("open_pause_menu"):
		_pause_overlay.call("open_pause_menu")


func _toggle_shop(force_open: bool = false) -> void:
	if _shop_menu == null:
		return
	if force_open and not _shop_menu.visible:
		_clear_held_attack()
		_shop_menu.call("open_shop")
	elif not force_open:
		if _shop_menu.visible:
			_shop_menu.call("close_shop")
		else:
			_clear_held_attack()
			_shop_menu.call("open_shop")


func _clear_held_attack() -> void:
	_is_attack_held = false
	_swing_queued = false
	_active_touch_index = -1
	_drag_distance_acc = 0.0
	if SoundFX != null:
		SoundFX.set_saw_hum(false)


func is_mobile_ui_active() -> bool:
	if mobile_controls_mode == "on":
		return true
	if mobile_controls_mode == "off":
		return false
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


func cycle_mobile_controls_mode() -> void:
	match mobile_controls_mode:
		"auto":
			mobile_controls_mode = "on"
		"on":
			mobile_controls_mode = "off"
		_:
			mobile_controls_mode = "auto"
	_apply_mobile_ui_mode()


func get_mobile_controls_label() -> String:
	match mobile_controls_mode:
		"on":
			return "Touch UI: ON"
		"off":
			return "Touch UI: OFF"
		_:
			return "Touch UI: AUTO"


func _apply_mobile_ui_mode() -> void:
	var mobile_active := is_mobile_ui_active()
	if _smash_button != null:
		_smash_button.visible = mobile_active
	if _hint_label != null:
		if mobile_active:
			_hint_label.text = "Tap or Swipe to Smash on floor! Use SMASH button or tap tools below."
		else:
			_hint_label.text = "Smash nuts on the floor! [1/2/3] Tools — [Tab] Shop — [L] LAN — Avoid Red Chillies!"


func _on_smash_button_down() -> void:
	if _is_game_over or (_shop_menu != null and _shop_menu.visible) or (_lan_menu != null and _lan_menu.visible):
		return
	_is_attack_held = true
	trigger_swing()


func _on_smash_button_up() -> void:
	_is_attack_held = false


func _toggle_lan_menu() -> void:
	if _lan_menu == null:
		return
	if _lan_menu.visible:
		_lan_menu.call("close_menu")
	else:
		_clear_held_attack()
		_lan_menu.call("open_menu")


func _input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == -1:
		return
	if event is InputEventMouseMotion:
		_has_mouse_aim = true
		_mouse_position = event.position
	elif event is InputEventScreenDrag:
		if _active_touch_index == -1 or event.index == _active_touch_index:
			_active_touch_index = event.index
			_has_mouse_aim = true
			_mouse_position = event.position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == -1:
		return

	# Always clear held attack state on release even when paused/shop/game over
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_is_attack_held = false
	elif event is InputEventScreenTouch and not event.pressed and event.index == _active_touch_index:
		_active_touch_index = -1
		_drag_distance_acc = 0.0
		_is_attack_held = false
	elif event is InputEventKey and event.keycode == KEY_SPACE and not event.pressed:
		_is_attack_held = false

	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB:
				_toggle_shop()
				return
			KEY_L:
				_toggle_lan_menu()
				return
			KEY_1:
				if not _is_game_over:
					_try_select_slot(0)
				return
			KEY_2:
				if not _is_game_over:
					_try_select_slot(1)
				return
			KEY_3:
				if not _is_game_over:
					_try_select_slot(2)
				return
			KEY_R:
				if _is_game_over:
					restart_game()
					return

	if _is_game_over or (_shop_menu != null and _shop_menu.visible) or (_lan_menu != null and _lan_menu.visible):
		return

	if event is InputEventScreenTouch and event.pressed:
		if _active_touch_index == -1:
			_active_touch_index = event.index
		if event.index == _active_touch_index:
			_is_attack_held = true
			_drag_distance_acc = 0.0
			_has_mouse_aim = true
			_mouse_position = event.position
			_update_aim_target()
			trigger_swing()
	elif event is InputEventScreenDrag and event.index == _active_touch_index:
		_has_mouse_aim = true
		_mouse_position = event.position
		_update_aim_target()
		if swipe_to_smash:
			_drag_distance_acc += event.relative.length()
			if _drag_distance_acc >= 90.0:
				_drag_distance_acc = 0.0
				trigger_swing()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not event.is_echo():
			_is_attack_held = true
			_has_mouse_aim = true
			_mouse_position = event.position
			_update_aim_target()
			trigger_swing()
	elif event is InputEventKey and event.keycode == KEY_SPACE:
		if event.pressed and not event.echo:
			_is_attack_held = true
			trigger_swing()


func _try_select_slot(index: int) -> void:
	if index < 0 or index >= tool_catalog.size():
		return
	var td := tool_catalog[index]
	if td == null:
		return
	if GameManager != null and not GameManager.is_tool_unlocked(td.tool_id):
		_toggle_shop(true)
		return
	if GameManager != null:
		if GameManager.equipped_tool != td.tool_id and SoundFX != null:
			SoundFX.play_equip()
		GameManager.equip_tool(td.tool_id)
	else:
		equip_tool(td.tool_id)


func trigger_swing() -> void:
	if _is_game_over or _stun_timer > 0.0:
		return
	if _state == SwingState.IDLE or _state == SwingState.RETURNING:
		_start_swing_down()
	else:
		_swing_queued = true


func _start_swing_down() -> void:
	_swing_id += 1
	_saw_tick_timer = 0.0
	_state = SwingState.SWINGING_DOWN
	_state_time = 0.0
	_swing_start_angle_deg = _current_angle_deg
	_swing_queued = false
	_reticle_pulse = 1.0
	if AudioManager != null:
		var td: ToolData = _tools_by_id.get(active_tool_id, null)
		AudioManager.play_sfx("saw_hum" if (td != null and td.is_continuous) else "swing", -5.0)
	if SoundFX != null:
		SoundFX.play_swing(active_tool_id)


func _process(delta: float) -> void:
	var unscaled_delta := delta / maxf(Engine.time_scale, 0.05)

	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - unscaled_delta)

	if _fever_timer > 0.0:
		_fever_timer -= unscaled_delta
		if _fever_timer <= 0.0:
			_end_masala_fever()
		else:
			if _fever_label != null:
				_fever_label.visible = true
				_fever_label.text = "MASALA FEVER! %.1fs" % _fever_timer
			if _fever_flash != null:
				var pulse := 0.14 + 0.05 * sin(Time.get_ticks_msec() * 0.01)
				_fever_flash.color = Color(1.0, 0.78, 0.16, pulse)

	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo = 0
			_update_hud()

	if _flash_alpha > 0.0 and _damage_flash != null:
		_flash_alpha = maxf(0.0, _flash_alpha - unscaled_delta * 1.4)
		_damage_flash.color = Color(0.92, 0.08, 0.06, _flash_alpha)

	var saw_spinning_active := (
		active_tool_id == "electric_saw"
		and _is_attack_held
		and not _is_game_over
		and _stun_timer <= 0.0
		and (_shop_menu == null or not _shop_menu.visible)
		and (_state == SwingState.SWINGING_DOWN or _state == SwingState.HOLDING)
	)
	if _saw_blade_pivot != null and active_tool_id == "electric_saw":
		var spin_speed := 28.0 if saw_spinning_active else 4.5
		_saw_blade_pivot.rotate_x(spin_speed * delta)
	if SoundFX != null:
		SoundFX.set_saw_hum(saw_spinning_active)

	if _reticle_pulse > 0.0:
		_reticle_pulse = maxf(0.0, _reticle_pulse - unscaled_delta * 5.0)
	_update_aim_reticle()

	if _camera != null:
		if _shake_strength > 0.001:
			_camera.position = _camera_base_pos + Vector3(
				randf_range(-_shake_strength, _shake_strength),
				randf_range(-_shake_strength, _shake_strength),
				0.0
			)
			_shake_strength = lerpf(_shake_strength, 0.0, minf(1.0, delta * 14.0))
		else:
			_camera.position = _camera_base_pos

	if LanManager != null and LanManager.is_lan_active():
		_update_lan_timer_hud()
		_pose_sync_timer += unscaled_delta
		if _pose_sync_timer >= 0.05:
			_pose_sync_timer = 0.0
			if LanManager.is_peer_connected() and not multiplayer.get_peers().is_empty():
				_rpc_sync_tool_pose.rpc(global_transform, active_tool_id)
		_interpolate_remote_tools(unscaled_delta)


func _update_aim_reticle() -> void:
	if _aim_reticle == null:
		return
	var shop_open := _shop_menu != null and _shop_menu.visible
	_aim_reticle.visible = not _is_game_over and not shop_open
	if not _aim_reticle.visible:
		return

	var td: ToolData = _tools_by_id.get(active_tool_id, null)
	var base_r := td.hitbox_radius if td != null else 0.35
	var pulse_r := base_r * (1.0 + 0.16 * _reticle_pulse)
	_aim_reticle.position = Vector3(_aim_world_pos.x, -2.79, _aim_world_pos.z)
	_aim_reticle.scale = Vector3(pulse_r, 0.25, pulse_r)

	if _reticle_mat != null:
		if _stun_timer > 0.0:
			_reticle_mat.albedo_color = Color(1.0, 0.24, 0.2, 0.72)
		elif _fever_timer > 0.0:
			_reticle_mat.albedo_color = Color(1.0, 0.85, 0.24, 0.62 + 0.2 * _reticle_pulse)
		else:
			_reticle_mat.albedo_color = Color(0.55, 0.9, 1.0, 0.38 + 0.34 * _reticle_pulse)


func _physics_process(delta: float) -> void:
	if not _is_game_over:
		_update_aim_target()
	var follow_t := 1.0 - exp(-follow_speed * delta)
	pivot_world_position = pivot_world_position.lerp(_desired_pivot_position, follow_t)

	var active_tool: ToolData = _tools_by_id.get(active_tool_id, null)
	var is_continuous := active_tool != null and active_tool.is_continuous

	match _state:
		SwingState.IDLE:
			pass
		SwingState.SWINGING_DOWN:
			_state_time += delta
			var t := clampf(_state_time / maxf(swing_down_duration, 0.01), 0.0, 1.0)
			var eased := t * t
			_current_angle_deg = lerpf(_swing_start_angle_deg, strike_angle_deg, eased)
			if t >= 1.0:
				_state = SwingState.HOLDING
				_state_time = 0.0
				_saw_tick_timer = 0.0
		SwingState.HOLDING:
			_state_time += delta
			if is_continuous and _is_attack_held and not _is_game_over and _stun_timer <= 0.0:
				_saw_tick_timer += delta
				var tick_int := maxf(active_tool.tick_interval, 0.05)
				if _saw_tick_timer >= tick_int:
					_saw_tick_timer -= tick_int
					_swing_id += 1
					if AudioManager != null:
						AudioManager.play_sfx("saw_hum", -7.0)
			elif _state_time >= hold_duration:
				_state = SwingState.RETURNING
				_state_time = 0.0
		SwingState.RETURNING:
			_state_time += delta
			var t := clampf(_state_time / maxf(return_duration, 0.01), 0.0, 1.0)
			var eased := 1.0 - pow(1.0 - t, 2.0)
			_current_angle_deg = lerpf(strike_angle_deg, ready_angle_deg, eased)
			if t >= 1.0:
				_state = SwingState.IDLE
				if _swing_queued and not _is_game_over:
					_start_swing_down()

	_apply_angle(_current_angle_deg)
	if not _is_game_over and (_state == SwingState.SWINGING_DOWN or _state == SwingState.HOLDING):
		_check_overlapping_nuts()


func _update_aim_target() -> void:
	if not _has_mouse_aim:
		return
	var cam := _camera if is_instance_valid(_camera) else get_viewport().get_camera_3d()
	if cam == null:
		return
	var strike_plane := Plane(Vector3.UP, strike_plane_origin.y)
	var ray_origin := cam.project_ray_origin(_mouse_position)
	var ray_dir := cam.project_ray_normal(_mouse_position)
	var hit = strike_plane.intersects_ray(ray_origin, ray_dir)
	if hit is Vector3:
		var clamped_target := (hit as Vector3).clamp(arena_bounds_min, arena_bounds_max)
		_aim_world_pos = clamped_target
		_desired_pivot_position = clamped_target - _strike_head_offset


func _apply_angle(angle_deg: float) -> void:
	var swing_rot := Basis(Vector3.RIGHT, -deg_to_rad(angle_deg))
	var rot := _base_basis * swing_rot
	global_transform = Transform3D(rot, pivot_world_position - rot * pivot_local_offset)


func _on_hitbox_body_entered(body: Node3D) -> void:
	if not _is_game_over and (_state == SwingState.SWINGING_DOWN or _state == SwingState.HOLDING):
		_try_hit_nut(body)


func _check_overlapping_nuts() -> void:
	if _hitbox == null:
		return
	for body in _hitbox.get_overlapping_bodies():
		_try_hit_nut(body)


func _try_hit_nut(body: Node3D) -> void:
	if not (body is RigidBody3D) or body == self:
		return

	var td: ToolData = _tools_by_id.get(active_tool_id, null)
	var dmg: int = td.damage if td != null else 1
	var impulse_power: float = td.impulse_power if td != null else 0.28
	var impulse := Vector3(
		randf_range(-0.35, 0.35),
		0.25,
		0.45
	) * impulse_power

	var swing_fwd := (_base_basis * Vector3.FORWARD).normalized()
	var fling_impulse := (swing_fwd * randf_range(4.5, 7.0) + Vector3(
		randf_range(-1.8, 1.8),
		randf_range(5.0, 7.5),
		randf_range(-1.8, 1.8)
	)) * (0.75 + impulse_power * 0.65)

	if body is DryFruit:
		var fruit := body as DryFruit
		if not fruit.can_be_hit_by_swing(_swing_id):
			return
		var hit_pos := fruit.global_position
		var result := fruit.apply_tool_hit(_swing_id, dmg, impulse, hit_pos, fling_impulse)
		if not bool(result.get("hit", false)):
			return
		if active_tool_id == "electric_saw" and not bool(result.get("flung", false)) and not bool(result.get("hazard", false)):
			CrackParticlesFx.spawn(get_parent(), hit_pos, Color(1.0, 0.82, 0.25, 1.0), 0.95, 10, true)
		var spawner := get_parent()
		if spawner != null and spawner.has_method("broadcast_fruit_outcome"):
			var is_flung := bool(result.get("flung", false))
			var is_shattered := bool(result.get("shattered", false))
			spawner.call("broadcast_fruit_outcome", fruit.fruit_id, fruit.hp, is_shattered, hit_pos, is_flung, fruit.linear_velocity)
		_handle_fruit_result(result, hit_pos, false)
		return

	# Fallback for plain RigidBody3D nuts
	var nut := body as RigidBody3D
	if nut.freeze or nut.has_meta("scored"):
		return
	nut.set_meta("scored", true)
	HitPlumeFx.spawn(get_parent(), nut.global_position, Color(0.84, 0.67, 0.45, 0.95), 1.0, 18)
	nut.apply_central_impulse(impulse)
	_award_points(10)
	_update_hud()


func on_kernel_chain_hit(result: Dictionary) -> void:
	if _is_game_over or not bool(result.get("hit", false)):
		return
	var hit_pos: Vector3 = result.get("world_pos", Vector3.ZERO)
	_handle_fruit_result(result, hit_pos, true)


func _handle_fruit_result(result: Dictionary, hit_pos: Vector3, is_chain: bool) -> void:
	if bool(result.get("flung", false)):
		_shake_strength = maxf(_shake_strength, 0.025)
		if SoundFX != null:
			SoundFX.play_fling()
		_spawn_popup(hit_pos, "FLUNG!", Color(0.68, 0.9, 1.0))
		return

	if bool(result.get("hazard", false)):
		var hp_dmg := int(result.get("hazard_damage", 25))
		_stun_timer = chilli_stun_duration
		_is_attack_held = false
		_state = SwingState.RETURNING
		_state_time = 0.0
		_swing_queued = false
		if AudioManager != null:
			AudioManager.play_sfx("chilli_hit", -2.0)
		if SoundFX != null:
			SoundFX.set_saw_hum(false)
			SoundFX.play_chilli_hit()
		_apply_player_damage(hp_dmg, hit_pos)
		return

	if bool(result.get("shattered", false)):
		combo += 1
		_combo_timer = combo_window
		var mult := mini(combo, 5)
		var base_pts := int(result.get("points", 10))
		var pts := base_pts * mult
		_award_points(pts)
		_shake_strength = maxf(_shake_strength, 0.075 if is_chain else 0.06)

		if AudioManager != null:
			AudioManager.play_sfx("kernel_blast" if is_chain else "shatter", -3.0)

		var roasted_tag := "ROASTED! " if bool(result.get("roasted", false)) else ""
		if bool(result.get("hazard_detonated", false)):
			if SoundFX != null:
				SoundFX.play_chilli_detonate()
			_spawn_popup(hit_pos, "CHILLI BLAST! +%d" % pts, Color(1.0, 0.62, 0.16))
		elif bool(result.get("fever_trigger", false)):
			_activate_masala_fever()
			if SoundFX != null:
				SoundFX.play_fever_start()
			_spawn_popup(hit_pos, "MASALA FEVER! +%d" % pts, Color(1.0, 0.9, 0.25))
		elif is_chain:
			if SoundFX != null:
				SoundFX.play_chain_hit(int(result.get("chain_depth", 1)))
			_spawn_popup(hit_pos, "%sCHAIN! +%d" % [roasted_tag, pts], Color(1.0, 0.82, 0.35))
		else:
			if SoundFX != null:
				if bool(result.get("kernel_burst", false)):
					SoundFX.play_kernel_blast()
				else:
					SoundFX.play_shatter(combo)
			var label_text := "%s+%d" % [roasted_tag, pts] if mult <= 1 else "%s+%d x%d!" % [roasted_tag, pts, mult]
			_spawn_popup(hit_pos, label_text, Color(1.0, 0.56, 0.2) if not roasted_tag.is_empty() else Color(1.0, 0.92, 0.45))
	else:
		_shake_strength = maxf(_shake_strength, 0.03)
		if AudioManager != null:
			AudioManager.play_sfx("crack", -4.0)
		if SoundFX != null:
			if is_chain:
				SoundFX.play_chain_hit(int(result.get("chain_depth", 1)))
			else:
				SoundFX.play_crack()
		var hp_left := int(result.get("hp_left", 1))
		var m_hp := int(result.get("max_hp", 1))
		var crack_prefix := "CHAIN CRACK!" if is_chain else "CRACK!"
		_spawn_popup(hit_pos, "%s (%d/%d)" % [crack_prefix, hp_left, m_hp], Color(0.95, 0.85, 0.72))

	_update_hud()


func _award_points(pts: int) -> void:
	if pts <= 0:
		return
	score += pts
	if GameManager != null:
		GameManager.add_points(pts)
		GameManager.update_best_score(score)
	if LanManager != null and LanManager.is_lan_active():
		LanManager.report_local_stats(score, player_hp, active_tool_id)
	score_changed.emit(score)


func _activate_masala_fever() -> void:
	_fever_timer = masala_fever_duration
	Engine.time_scale = masala_fever_time_scale
	if AudioManager != null:
		AudioManager.play_sfx("fever", -2.0)
	var spawner := get_parent()
	if spawner != null and spawner.has_method("set_masala_fever"):
		spawner.call("set_masala_fever", true)
	if _fever_label != null:
		_fever_label.visible = true
		_fever_label.text = "MASALA FEVER! %.1fs" % _fever_timer


func _end_masala_fever() -> void:
	_fever_timer = 0.0
	Engine.time_scale = 1.0
	var spawner := get_parent()
	if spawner != null and spawner.has_method("set_masala_fever"):
		spawner.call("set_masala_fever", false)
	if _fever_label != null:
		_fever_label.visible = false
	if _fever_flash != null:
		_fever_flash.color = Color(1.0, 0.78, 0.16, 0.0)


func _apply_player_damage(amount: int, world_pos: Vector3) -> void:
	player_hp = maxi(0, player_hp - amount)
	combo = 0
	_combo_timer = 0.0
	_flash_alpha = 0.48
	_shake_strength = 0.16
	health_changed.emit(player_hp, max_hp)
	if LanManager != null and LanManager.is_lan_active():
		LanManager.report_local_stats(score, player_hp, active_tool_id)
	_spawn_popup(world_pos, "-%d HP! SPICY!" % amount, Color(1.0, 0.22, 0.18))
	_update_hud()

	if player_hp <= 0:
		_trigger_game_over()


func _trigger_game_over() -> void:
	_is_game_over = true
	_clear_held_attack()
	_end_masala_fever()
	var spawner := get_parent()
	if spawner != null and spawner.has_method("set_spawning_paused"):
		spawner.call("set_spawning_paused", true)
	if _game_over_panel != null:
		_game_over_panel.visible = true
	if _game_over_title_label != null:
		_game_over_title_label.text = "CHILLI OVERLOAD!"
	if _game_over_score_label != null:
		_game_over_score_label.text = "Final Score: %d" % score
	if _game_over_best_label != null and GameManager != null:
		var best := GameManager.best_score
		if score > 0 and score >= best:
			_game_over_best_label.text = "Best Score: %d (NEW BEST!)" % best
			_game_over_best_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.3))
		else:
			_game_over_best_label.text = "Best Score: %d" % best
			_game_over_best_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	if _game_over_balance_label != null and GameManager != null:
		_game_over_balance_label.text = "Points Balance: %d pts" % GameManager.points_balance
	if LanManager != null and not LanManager.is_lan_active():
		LanManager.record_leaderboard_score(LanManager.local_player_name, score, active_tool_id, "Solo")


func restart_game() -> void:
	_is_game_over = false
	_clear_held_attack()
	score = 0
	player_hp = max_hp
	combo = 0
	_combo_timer = 0.0
	_stun_timer = 0.0
	_flash_alpha = 0.0
	_end_masala_fever()
	if _damage_flash != null:
		_damage_flash.color = Color(0.92, 0.08, 0.06, 0.0)
	if _game_over_panel != null:
		_game_over_panel.visible = false

	var spawner := get_parent()
	if spawner != null:
		if spawner.has_method("clear_active_fruits"):
			spawner.call("clear_active_fruits")
		if spawner.has_method("set_spawning_paused"):
			spawner.call("set_spawning_paused", false)

	score_changed.emit(score)
	health_changed.emit(player_hp, max_hp)
	_refresh_toolbar_buttons()
	if LanManager != null and LanManager.is_lan_active():
		LanManager.report_local_stats(score, player_hp, active_tool_id)
		if LanManager.is_lan_host():
			LanManager.start_lan_match(LanManager.match_duration_sec)
	_update_hud()
	_refresh_lan_hud()


func _spawn_popup(world_pos: Vector3, text: String, color: Color) -> void:
	FloatingPopupFx.spawn(_popup_layer, _camera, world_pos, text, color)


func _update_hud() -> void:
	if _score_label != null:
		_score_label.text = "Score: %d" % score
	if _balance_label != null and GameManager != null:
		_balance_label.text = "Points: %d" % GameManager.points_balance
	if _best_label != null and GameManager != null:
		_best_label.text = "Best: %d" % GameManager.best_score
	if _game_over_balance_label != null and GameManager != null and _is_game_over:
		_game_over_balance_label.text = "Points Balance: %d pts" % GameManager.points_balance
	if _health_label != null:
		_health_label.text = "HP: %d / %d" % [player_hp, max_hp]
		var hp_ratio := float(player_hp) / float(maxi(max_hp, 1))
		if hp_ratio <= 0.3:
			_health_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
		elif hp_ratio <= 0.6:
			_health_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25))
		else:
			_health_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.5))
	if _combo_label != null:
		_combo_label.visible = combo >= 2
		_combo_label.text = "Combo x%d!" % mini(combo, 5)


func _on_lan_match_state_changed(is_active: bool, _remaining_sec: float) -> void:
	if is_active:
		_is_game_over = false
		score = 0
		player_hp = max_hp
		combo = 0
		if _game_over_panel != null:
			_game_over_panel.visible = false
		_update_hud()
	_refresh_lan_hud()


func _on_lan_match_finished(standings: Array[Dictionary]) -> void:
	_is_game_over = true
	_is_attack_held = false
	_end_masala_fever()
	if _game_over_panel != null:
		_game_over_panel.visible = true
	if _game_over_title_label != null:
		_game_over_title_label.text = "LAN MATCH COMPLETE!"
	if _game_over_score_label != null:
		var lines: Array[String] = []
		for i in range(mini(standings.size(), 4)):
			var s := standings[i]
			lines.append("#%d %s — %d pts" % [i + 1, str(s.get("name", "Player")), int(s.get("score", 0))])
		_game_over_score_label.text = "\n".join(lines) if not lines.is_empty() else "Final Score: %d" % score
	_refresh_lan_hud()


func _on_lan_time_sync_updated(_ping_ms: int, _offset_ms: float) -> void:
	_update_lan_timer_hud()


func _update_lan_timer_hud() -> void:
	if LanManager == null:
		return
	var active := LanManager.is_lan_active()
	if _match_timer_label != null:
		_match_timer_label.visible = active and LanManager.lan_match_active
		var rem := int(ceilf(LanManager.get_match_remaining_sec()))
		var mins := int(floorf(float(rem) / 60.0))
		var secs := rem % 60
		_match_timer_label.text = "TIME %02d:%02d" % [mins, secs]
	if _sync_status_label != null:
		_sync_status_label.visible = active
		if LanManager.is_lan_host():
			_sync_status_label.text = "LAN HOST | %d players" % LanManager.players.size()
		else:
			_sync_status_label.text = "Ping: %d ms | Offset: %+.0f ms" % [LanManager.ping_ms, LanManager.clock_offset_ms]


func _refresh_lan_hud() -> void:
	if LanManager == null:
		return
	var active := LanManager.is_lan_active()
	_update_lan_timer_hud()
	if _live_board_panel != null:
		_live_board_panel.visible = active
	if _live_board_list != null and active:
		var standings := LanManager.get_sorted_match_standings()
		var lines: Array[String] = []
		for i in range(standings.size()):
			var p := standings[i]
			lines.append("#%d %s: %d (%dms)" % [i + 1, str(p.get("name", "Player")), int(p.get("score", 0)), int(p.get("ping_ms", 0))])
		_live_board_list.text = "\n".join(lines)

	if not active:
		for pid in _remote_tools.keys():
			var entry: Dictionary = _remote_tools[pid]
			var node := entry.get("root") as Node3D
			if is_instance_valid(node):
				node.queue_free()
		_remote_tools.clear()
	else:
		for pid in _remote_tools.keys():
			if not LanManager.players.has(pid):
				var entry: Dictionary = _remote_tools[pid]
				var node := entry.get("root") as Node3D
				if is_instance_valid(node):
					node.queue_free()
				_remote_tools.erase(pid)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_tool_pose(xform: Transform3D, tool_id: String) -> void:
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 0 or sender_id == multiplayer.get_unique_id():
		return
	var entry := _ensure_remote_tool(sender_id)
	entry["target_xf"] = xform
	var visuals: Dictionary = entry["visuals"]
	for tid in visuals.keys():
		var v := visuals[tid] as Node3D
		if is_instance_valid(v):
			v.visible = (tid == tool_id)
	var lbl := entry.get("label") as Label3D
	if is_instance_valid(lbl) and LanManager != null and LanManager.players.has(sender_id):
		lbl.text = str(LanManager.players[sender_id].get("name", "Player_%d" % sender_id))


func _ensure_remote_tool(peer_id: int) -> Dictionary:
	if _remote_tools.has(peer_id):
		return _remote_tools[peer_id]
	var container := Node3D.new()
	container.name = "RemoteTool_%d" % peer_id
	var parent_node := get_parent() if get_parent() != null else self
	parent_node.add_child(container)

	var visuals := {}
	for td in tool_catalog:
		if td == null or td.visual_scene == null:
			continue
		var inst := td.visual_scene.instantiate() as Node3D
		if inst != null:
			inst.visible = (td.tool_id == "iron_rod")
			container.add_child(inst)
			visuals[td.tool_id] = inst

	var lbl := Label3D.new()
	lbl.text = "Player_%d" % peer_id
	lbl.position = Vector3(0.0, 2.3, -0.9)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.pixel_size = 0.008
	lbl.modulate = Color(0.4, 0.85, 1.0)
	container.add_child(lbl)

	var entry := {
		"root": container,
		"visuals": visuals,
		"label": lbl,
		"target_xf": global_transform,
	}
	_remote_tools[peer_id] = entry
	return entry


func _interpolate_remote_tools(delta: float) -> void:
	var t := minf(1.0, delta * 18.0)
	for pid in _remote_tools.keys():
		var entry: Dictionary = _remote_tools[pid]
		var root_node := entry.get("root") as Node3D
		if is_instance_valid(root_node):
			var target_xf: Transform3D = entry.get("target_xf", root_node.global_transform)
			root_node.global_transform = root_node.global_transform.interpolate_with(target_xf, t)
