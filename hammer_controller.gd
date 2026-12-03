extends RigidBody3D

signal score_changed(new_score: int)
signal health_changed(new_hp: int, max_hp: int)
signal tool_changed(tool_id: String)

enum SwingState {
	IDLE,
	SWINGING_DOWN,
	HOLDING,
	RETURNING,
}

const TOOLS := {
	"iron_rod": {
		"name": "Iron Rod",
		"node_name": "IronRodVisual",
		"damage": 1,
		"hitbox_radius": 0.55,
		"hitbox_height": 2.6,
		"swing_down": 0.085,
		"return_dur": 0.16,
		"impulse": 0.28,
	},
	"mallet": {
		"name": "Mallet",
		"node_name": "Sketchfab_model",
		"damage": 3,
		"hitbox_radius": 0.92,
		"hitbox_height": 2.65,
		"swing_down": 0.11,
		"return_dur": 0.22,
		"impulse": 0.45,
	},
	"bloody_bat": {
		"name": "Bloody Bat",
		"node_name": "BloodyBatVisual",
		"damage": 5,
		"hitbox_radius": 1.05,
		"hitbox_height": 2.85,
		"swing_down": 0.13,
		"return_dur": 0.25,
		"impulse": 0.68,
	},
}

@export var pivot_world_position: Vector3 = Vector3(-1.45, -2.15, 1.95)
@export var target_world_position: Vector3 = Vector3(0.0, -2.35, 1.005)
@export var pivot_local_offset: Vector3 = Vector3(0.0, -0.63, -0.95)
@export var ready_angle_deg: float = -5.0
@export var strike_angle_deg: float = 82.0
@export var swing_down_duration: float = 0.11
@export var hold_duration: float = 0.08
@export var return_duration: float = 0.22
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
var active_tool_id: String = "mallet"

var _state: SwingState = SwingState.IDLE
var _state_time: float = 0.0
var _current_angle_deg: float = -15.0
var _swing_start_angle_deg: float = -15.0
var _swing_queued: bool = false
var _swing_id: int = 0
var _base_basis: Basis = Basis.IDENTITY
var _strike_head_offset: Vector3 = Vector3.ZERO
var _desired_pivot_position: Vector3 = Vector3.ZERO
var _camera: Camera3D
var _camera_base_pos: Vector3 = Vector3.ZERO
var _shake_strength: float = 0.0
var _hitbox: Area3D
var _hitbox_shape: CollisionShape3D
var _score_label: Label
var _health_label: Label
var _combo_label: Label
var _fever_label: Label
var _damage_flash: ColorRect
var _fever_flash: ColorRect
var _popup_layer: Control
var _game_over_panel: Control
var _game_over_score_label: Label
var _tool_buttons: Dictionary = {}
var _has_mouse_aim: bool = false
var _mouse_position: Vector2 = Vector2.ZERO
var _combo_timer: float = 0.0
var _fever_timer: float = 0.0
var _stun_timer: float = 0.0
var _is_game_over: bool = false
var _flash_alpha: float = 0.0


func _ready() -> void:
	add_to_group("tool_controller")
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	player_hp = max_hp

	var dir := target_world_position - pivot_world_position
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		_base_basis = Basis.looking_at(dir.normalized(), Vector3.UP)

	_hitbox = get_node_or_null("Hitbox")
	if _hitbox != null:
		_hitbox.body_entered.connect(_on_hitbox_body_entered)
		_hitbox_shape = _hitbox.get_node_or_null("CollisionShape3D") as CollisionShape3D

	var local_hit_pos: Vector3 = _hitbox_shape.position if _hitbox_shape != null else Vector3(0.0186, 1.7804, -0.8562)
	var strike_rot := _base_basis * Basis(Vector3.RIGHT, -deg_to_rad(strike_angle_deg))
	_strike_head_offset = strike_rot * (local_hit_pos - pivot_local_offset)
	_desired_pivot_position = pivot_world_position

	_camera = get_node_or_null(camera_path) as Camera3D
	if _camera != null:
		_camera_base_pos = _camera.position

	_current_angle_deg = ready_angle_deg
	_apply_angle(_current_angle_deg)

	_bind_hud()
	equip_tool(active_tool_id)
	_update_hud()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _bind_hud() -> void:
	_score_label = get_node_or_null(score_label_path) as Label
	var hud := get_node_or_null("../HUD")
	if hud == null:
		return

	_health_label = hud.get_node_or_null("HealthLabel") as Label
	_combo_label = hud.get_node_or_null("ComboLabel") as Label
	_fever_label = hud.get_node_or_null("FeverLabel") as Label
	_damage_flash = hud.get_node_or_null("DamageFlash") as ColorRect
	_fever_flash = hud.get_node_or_null("FeverFlash") as ColorRect
	_popup_layer = hud.get_node_or_null("PopupLayer") as Control
	_game_over_panel = hud.get_node_or_null("GameOverPanel") as Control
	if _game_over_panel != null:
		_game_over_panel.visible = false
		_game_over_score_label = _game_over_panel.find_child("FinalScoreLabel", true, false) as Label
		var restart_btn := _game_over_panel.find_child("RestartButton", true, false) as Button
		if restart_btn != null:
			restart_btn.pressed.connect(restart_game)

	var tool_bar := hud.get_node_or_null("ToolBar")
	if tool_bar != null:
		for id in ["iron_rod", "mallet", "bloody_bat"]:
			var btn := tool_bar.get_node_or_null(id) as Button
			if btn != null:
				_tool_buttons[id] = btn
				btn.pressed.connect(equip_tool.bind(id))


func equip_tool(tool_id: String) -> void:
	if not TOOLS.has(tool_id):
		return
	active_tool_id = tool_id
	var cfg: Dictionary = TOOLS[tool_id]

	for id in TOOLS.keys():
		var vis := get_node_or_null(TOOLS[id]["node_name"]) as Node3D
		if vis != null:
			vis.visible = (id == tool_id)

	swing_down_duration = float(cfg["swing_down"])
	return_duration = float(cfg["return_dur"])

	if _hitbox_shape != null and _hitbox_shape.shape is CapsuleShape3D:
		var cap := _hitbox_shape.shape as CapsuleShape3D
		cap.radius = float(cfg["hitbox_radius"])
		cap.height = float(cfg["hitbox_height"])

	for id in _tool_buttons.keys():
		var btn := _tool_buttons[id] as Button
		btn.button_pressed = (id == tool_id)

	tool_changed.emit(tool_id)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_has_mouse_aim = true
		_mouse_position = event.position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				equip_tool("iron_rod")
				return
			KEY_2:
				equip_tool("mallet")
				return
			KEY_3:
				equip_tool("bloody_bat")
				return
			KEY_R:
				if _is_game_over:
					restart_game()
					return

	if _is_game_over:
		return

	if event is InputEventMouseButton and event.pressed and not event.is_echo() and event.button_index == MOUSE_BUTTON_LEFT:
		_has_mouse_aim = true
		_mouse_position = event.position
		_update_aim_target()
		trigger_swing()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		trigger_swing()


func trigger_swing() -> void:
	if _is_game_over or _stun_timer > 0.0:
		return
	if _state == SwingState.IDLE or _state == SwingState.RETURNING:
		_start_swing_down()
	else:
		_swing_queued = true


func _start_swing_down() -> void:
	_swing_id += 1
	_state = SwingState.SWINGING_DOWN
	_state_time = 0.0
	_swing_start_angle_deg = _current_angle_deg
	_swing_queued = false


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


func _physics_process(delta: float) -> void:
	if not _is_game_over:
		_update_aim_target()
	var follow_t := 1.0 - exp(-follow_speed * delta)
	pivot_world_position = pivot_world_position.lerp(_desired_pivot_position, follow_t)

	match _state:
		SwingState.IDLE:
			pass
		SwingState.SWINGING_DOWN:
			_state_time += delta
			var t := clampf(_state_time / swing_down_duration, 0.0, 1.0)
			var eased := t * t
			_current_angle_deg = lerpf(_swing_start_angle_deg, strike_angle_deg, eased)
			if t >= 1.0:
				_state = SwingState.HOLDING
				_state_time = 0.0
		SwingState.HOLDING:
			_state_time += delta
			if _state_time >= hold_duration:
				_state = SwingState.RETURNING
				_state_time = 0.0
		SwingState.RETURNING:
			_state_time += delta
			var t := clampf(_state_time / return_duration, 0.0, 1.0)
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

	var cfg: Dictionary = TOOLS[active_tool_id]
	var dmg: int = int(cfg["damage"])
	var impulse_power: float = float(cfg["impulse"])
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
		_handle_fruit_result(result, hit_pos, false)
		return

	# Fallback for plain RigidBody3D nuts
	var nut := body as RigidBody3D
	if nut.freeze or nut.has_meta("scored"):
		return
	nut.set_meta("scored", true)
	HitPlume.spawn(get_parent(), nut.global_position, Color(0.84, 0.67, 0.45, 0.95), 1.0, 18)
	nut.apply_central_impulse(impulse)
	score += 10
	score_changed.emit(score)
	_update_hud()


func on_kernel_chain_hit(result: Dictionary) -> void:
	if _is_game_over or not bool(result.get("hit", false)):
		return
	var hit_pos: Vector3 = result.get("world_pos", Vector3.ZERO)
	_handle_fruit_result(result, hit_pos, true)


func _handle_fruit_result(result: Dictionary, hit_pos: Vector3, is_chain: bool) -> void:
	if bool(result.get("flung", false)):
		_shake_strength = maxf(_shake_strength, 0.025)
		_spawn_popup(hit_pos, "FLUNG!", Color(0.68, 0.9, 1.0))
		return

	if bool(result.get("hazard", false)):
		var hp_dmg := int(result.get("hazard_damage", 25))
		_stun_timer = chilli_stun_duration
		_state = SwingState.RETURNING
		_state_time = 0.0
		_swing_queued = false
		_apply_player_damage(hp_dmg, hit_pos)
		return

	if bool(result.get("shattered", false)):
		combo += 1
		_combo_timer = combo_window
		var mult := mini(combo, 5)
		var base_pts := int(result.get("points", 10))
		var pts := base_pts * mult
		score += pts
		_shake_strength = maxf(_shake_strength, 0.075 if is_chain else 0.06)
		score_changed.emit(score)

		if bool(result.get("hazard_detonated", false)):
			_spawn_popup(hit_pos, "CHILLI BLAST! +%d" % pts, Color(1.0, 0.62, 0.16))
		elif bool(result.get("fever_trigger", false)):
			_activate_masala_fever()
			_spawn_popup(hit_pos, "MASALA FEVER! +%d" % pts, Color(1.0, 0.9, 0.25))
		elif is_chain:
			_spawn_popup(hit_pos, "CHAIN! +%d" % pts, Color(1.0, 0.82, 0.35))
		else:
			var label_text := "+%d" % pts if mult <= 1 else "+%d x%d!" % [pts, mult]
			_spawn_popup(hit_pos, label_text, Color(1.0, 0.92, 0.45))
	else:
		_shake_strength = maxf(_shake_strength, 0.03)
		var hp_left := int(result.get("hp_left", 1))
		var m_hp := int(result.get("max_hp", 1))
		var crack_prefix := "CHAIN CRACK!" if is_chain else "CRACK!"
		_spawn_popup(hit_pos, "%s (%d/%d)" % [crack_prefix, hp_left, m_hp], Color(0.95, 0.85, 0.72))

	_update_hud()


func _activate_masala_fever() -> void:
	_fever_timer = masala_fever_duration
	Engine.time_scale = masala_fever_time_scale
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
	_spawn_popup(world_pos, "-%d HP! SPICY!" % amount, Color(1.0, 0.22, 0.18))
	_update_hud()

	if player_hp <= 0:
		_trigger_game_over()


func _trigger_game_over() -> void:
	_is_game_over = true
	_end_masala_fever()
	var spawner := get_parent()
	if spawner != null and spawner.has_method("set_spawning_paused"):
		spawner.call("set_spawning_paused", true)
	if _game_over_panel != null:
		_game_over_panel.visible = true
	if _game_over_score_label != null:
		_game_over_score_label.text = "Final Score: %d" % score


func restart_game() -> void:
	_is_game_over = false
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
	_update_hud()


func _spawn_popup(world_pos: Vector3, text: String, color: Color) -> void:
	if _popup_layer == null or _camera == null or _camera.is_position_behind(world_pos):
		return
	var screen_pos := _camera.unproject_position(world_pos)
	var lbl := Label.new()
	lbl.text = text
	lbl.position = screen_pos - Vector2(40.0, 20.0)
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 5)
	_popup_layer.add_child(lbl)

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 48.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.65).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func _update_hud() -> void:
	if _score_label != null:
		_score_label.text = "Score: %d" % score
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
