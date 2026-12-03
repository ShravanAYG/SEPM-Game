extends Node3D

@export var spawn_interval: float = 0.22
@export var max_peanuts: int = 35
@export var spawn_offset: Vector3 = Vector3(6.5, 4.2, -3.0)
@export var flight_time: float = 1.25
@export var jitter: float = 0.15

var _template: RigidBody3D
var _target_spot: Vector3
var _timer: float = 0.0
var _active_peanuts: Array[RigidBody3D] = []


func _ready() -> void:
	var original: RigidBody3D = get_node_or_null("peanut")
	if original == null:
		return
	_target_spot = original.global_position
	_target_spot.y = -2.35
	_template = original.duplicate()
	original.queue_free()
	_spawn_peanut()


func _exit_tree() -> void:
	if is_instance_valid(_template):
		_template.queue_free()


func _process(delta: float) -> void:
	if _template == null:
		return
	_timer += delta
	if _timer >= spawn_interval:
		_timer -= spawn_interval
		_spawn_peanut()


func _spawn_peanut() -> void:
	if _active_peanuts.size() >= max_peanuts:
		var oldest: RigidBody3D = _active_peanuts.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

	var p: RigidBody3D = _template.duplicate()
	var start_pos := Vector3(_target_spot.x, 0.0, _target_spot.z) + spawn_offset
	start_pos += Vector3(
		randf_range(-jitter, jitter),
		randf_range(-jitter, jitter),
		randf_range(-jitter, jitter)
	)
	add_child(p)
	p.global_position = start_pos
	p.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)

	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var disp := _target_spot - start_pos
	var vel := Vector3(
		disp.x / flight_time + randf_range(-0.2, 0.2),
		(disp.y + 0.5 * gravity * flight_time * flight_time) / flight_time,
		disp.z / flight_time + randf_range(-0.2, 0.2)
	)
	p.linear_velocity = vel
	p.angular_velocity = Vector3(
		randf_range(-6.0, 6.0),
		randf_range(-6.0, 6.0),
		randf_range(-6.0, 6.0)
	)
	_active_peanuts.append(p)
