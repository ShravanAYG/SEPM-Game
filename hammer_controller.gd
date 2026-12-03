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
@export var score_label_path: NodePath = NodePath("../HUD/ScoreLabel")

var score: int = 0

var _state: SwingState = SwingState.IDLE
var _state_time: float = 0.0
var _current_angle_deg: float = -15.0
var _swing_start_angle_deg: float = -15.0
var _swing_queued: bool = false
var _base_basis: Basis = Basis.IDENTITY
var _hitbox: Area3D
var _score_label: Label


func _ready() -> void:
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true

	var dir := target_world_position - pivot_world_position
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		_base_basis = Basis.looking_at(dir.normalized(), Vector3.UP)

	_current_angle_deg = ready_angle_deg
	_apply_angle(_current_angle_deg)

	_hitbox = get_node_or_null("Hitbox")
	if _hitbox != null:
		_hitbox.body_entered.connect(_on_hitbox_body_entered)

	_score_label = get_node_or_null(score_label_path)
	_update_score_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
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
	match _state:
		SwingState.IDLE:
			pass
		SwingState.SWINGING_DOWN:
			_state_time += delta
			var t := clampf(_state_time / swing_down_duration, 0.0, 1.0)
			var eased := t * t
			_current_angle_deg = lerpf(_swing_start_angle_deg, strike_angle_deg, eased)
			_apply_angle(_current_angle_deg)
			_check_overlapping_nuts()
			if t >= 1.0:
				_state = SwingState.HOLDING
				_state_time = 0.0
		SwingState.HOLDING:
			_state_time += delta
			_check_overlapping_nuts()
			if _state_time >= hold_duration:
				_state = SwingState.RETURNING
				_state_time = 0.0
		SwingState.RETURNING:
			_state_time += delta
			var t := clampf(_state_time / return_duration, 0.0, 1.0)
			var eased := 1.0 - pow(1.0 - t, 2.0)
			_current_angle_deg = lerpf(strike_angle_deg, ready_angle_deg, eased)
			_apply_angle(_current_angle_deg)
			if t >= 1.0:
				_state = SwingState.IDLE
				if _swing_queued:
					_start_swing_down()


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
