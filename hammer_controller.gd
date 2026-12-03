extends RigidBody3D

signal score_changed(new_score: int)

enum SwingState {
	IDLE,
	SWINGING_DOWN,
	HOLDING,
	RETURNING,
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
@export var strike_plane_origin: Vector3 = Vector3(0.0, -1.5, 1.0)
@export var arena_bounds_min: Vector3 = Vector3(-3.0, -2.35, -6.0)
@export var arena_bounds_max: Vector3 = Vector3(9.5, 5.5, 4.5)
@export var camera_path: NodePath = NodePath("../Camera3D")
@export var score_label_path: NodePath = NodePath("../HUD/ScoreLabel")

var score: int = 0

var _state: SwingState = SwingState.IDLE
var _state_time: float = 0.0
var _current_angle_deg: float = -15.0
var _swing_start_angle_deg: float = -15.0
var _swing_queued: bool = false
var _base_basis: Basis = Basis.IDENTITY
var _strike_head_offset: Vector3 = Vector3.ZERO
var _desired_pivot_position: Vector3 = Vector3.ZERO
var _camera: Camera3D
var _hitbox: Area3D
var _score_label: Label
var _has_mouse_aim: bool = false
var _mouse_position: Vector2 = Vector2.ZERO


func _ready() -> void:
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true

	var dir := target_world_position - pivot_world_position
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		_base_basis = Basis.looking_at(dir.normalized(), Vector3.UP)

	_hitbox = get_node_or_null("Hitbox")
	if _hitbox != null:
		_hitbox.body_entered.connect(_on_hitbox_body_entered)

	var hitbox_shape := _hitbox.get_node_or_null("CollisionShape3D") as Node3D if _hitbox != null else null
	var local_hit_pos: Vector3 = hitbox_shape.position if hitbox_shape != null else Vector3(0.0186, 1.7804, -0.8562)
	var strike_rot := _base_basis * Basis(Vector3.RIGHT, -deg_to_rad(strike_angle_deg))
	_strike_head_offset = strike_rot * (local_hit_pos - pivot_local_offset)
	_desired_pivot_position = pivot_world_position

	_camera = get_node_or_null(camera_path) as Camera3D
	_current_angle_deg = ready_angle_deg
	_apply_angle(_current_angle_deg)

	_score_label = get_node_or_null(score_label_path)
	_update_score_ui()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_has_mouse_aim = true
		_mouse_position = event.position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not event.is_echo() and event.button_index == MOUSE_BUTTON_LEFT:
		_has_mouse_aim = true
		_mouse_position = event.position
		_update_aim_target()
		trigger_swing()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		trigger_swing()


func trigger_swing() -> void:
	if _state == SwingState.IDLE or _state == SwingState.RETURNING:
		_start_swing_down()
	else:
		_swing_queued = true


func _start_swing_down() -> void:
	_state = SwingState.SWINGING_DOWN
	_state_time = 0.0
	_swing_start_angle_deg = _current_angle_deg
	_swing_queued = false


func _physics_process(delta: float) -> void:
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
				if _swing_queued:
					_start_swing_down()

	_apply_angle(_current_angle_deg)
	if _state == SwingState.SWINGING_DOWN or _state == SwingState.HOLDING:
		_check_overlapping_nuts()


func _update_aim_target() -> void:
	if not _has_mouse_aim:
		return
	var cam := _camera if is_instance_valid(_camera) else get_viewport().get_camera_3d()
	if cam == null:
		return
	var strike_plane := Plane(cam.global_transform.basis.z.normalized(), strike_plane_origin)
	var ray_origin := cam.project_ray_origin(_mouse_position)
	var ray_dir := cam.project_ray_normal(_mouse_position)
	var hit = strike_plane.intersects_ray(ray_origin, ray_dir)
	if hit is Vector3:
		var clamped_target := (hit as Vector3).clamp(arena_bounds_min, arena_bounds_max)
		_desired_pivot_position = clamped_target - _strike_head_offset


func _apply_angle(angle_deg: float) -> void:
	# Rotate around local -X so +Y (handle) swings forward toward -Z (target direction).
	var swing_rot := Basis(Vector3.RIGHT, -deg_to_rad(angle_deg))
	var rot := _base_basis * swing_rot
	global_transform = Transform3D(rot, pivot_world_position - rot * pivot_local_offset)


func _on_hitbox_body_entered(body: Node3D) -> void:
	if _state == SwingState.SWINGING_DOWN or _state == SwingState.HOLDING:
		_try_hit_nut(body)


func _check_overlapping_nuts() -> void:
	if _hitbox == null:
		return
	for body in _hitbox.get_overlapping_bodies():
		_try_hit_nut(body)


func _try_hit_nut(body: Node3D) -> void:
	if not (body is RigidBody3D) or body == self:
		return
	var nut := body as RigidBody3D
	if nut.freeze or nut.has_meta("scored"):
		return
	nut.set_meta("scored", true)
	nut.apply_central_impulse(Vector3(randf_range(-0.18, 0.18), 0.14, 0.22))
	nut.apply_torque_impulse(Vector3(randf_range(-0.02, 0.02), randf_range(-0.02, 0.02), randf_range(-0.02, 0.02)))
	score += 1
	score_changed.emit(score)
	_update_score_ui()


func _update_score_ui() -> void:
	if _score_label != null:
		_score_label.text = "Score: %d" % score
