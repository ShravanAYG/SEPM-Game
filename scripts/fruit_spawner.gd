extends Node3D

@export var dry_fruit_scene: PackedScene = preload("res://scenes/dry_fruit.tscn")
@export var fruit_catalog: Array[DryFruitData] = [
	preload("res://resources/dry_fruits/peanut.tres"),
	preload("res://resources/dry_fruits/almond.tres"),
	preload("res://resources/dry_fruits/brazil_nut.tres"),
	preload("res://resources/dry_fruits/coconut.tres"),
	preload("res://resources/dry_fruits/red_chilli.tres"),
	preload("res://resources/dry_fruits/golden_cardamom.tres"),
]
@export var spawn_interval: float = 0.65
@export var min_spawn_interval: float = 0.35
@export var max_active_fruits: int = 28
@export var flight_time_min: float = 1.05
@export var flight_time_max: float = 1.45

var _timer: float = 0.0
var _elapsed: float = 0.0
var _paused: bool = false
var _masala_fever: bool = false
var _active_fruits: Array[DryFruit] = []


func _ready() -> void:
	_spawn_fruit()


func _process(delta: float) -> void:
	if _paused or dry_fruit_scene == null or fruit_catalog.is_empty():
		return

	_elapsed += delta
	var current_interval := maxf(min_spawn_interval, spawn_interval - _elapsed * 0.004)
	if _masala_fever:
		current_interval *= 0.42
	_timer += delta
	if _timer >= current_interval:
		_timer -= current_interval
		_spawn_fruit()
		# Occasional double volley as pace ramps up (or guaranteed nut rain during Masala Fever)
		if _masala_fever or (_elapsed > 10.0 and randf() < 0.25):
			_spawn_fruit()


func set_masala_fever(active: bool) -> void:
	_masala_fever = active


func set_spawning_paused(paused: bool) -> void:
	_paused = paused


func clear_active_fruits() -> void:
	for f in _active_fruits:
		if is_instance_valid(f):
			f.queue_free()
	_active_fruits.clear()
	_timer = 0.0
	_elapsed = 0.0
	_masala_fever = false


func _pick_weighted_fruit() -> DryFruitData:
	var candidates: Array[DryFruitData] = []
	for item in fruit_catalog:
		if item == null:
			continue
		if _masala_fever and (item.is_hazard or item.is_fever_trigger):
			continue
		candidates.append(item)
	if candidates.is_empty():
		candidates = fruit_catalog

	var total_weight := 0.0
	for item in candidates:
		if item != null:
			total_weight += maxf(item.spawn_weight, 0.01)
	if total_weight <= 0.0:
		return candidates[0]
	var roll := randf() * total_weight
	var acc := 0.0
	for item in candidates:
		if item == null:
			continue
		acc += maxf(item.spawn_weight, 0.01)
		if roll <= acc:
			return item
	return candidates[0]


func _pick_spawn_position() -> Vector3:
	var zone := randi() % 5
	match zone:
		0: # Left perimeter
			return Vector3(randf_range(-1.5, 0.5), randf_range(0.5, 2.2), randf_range(-4.5, -2.8))
		1: # Right perimeter
			return Vector3(randf_range(1.0, 3.5), randf_range(0.5, 2.2), randf_range(3.2, 5.0))
		2: # Far front-left
			return Vector3(randf_range(4.2, 6.0), randf_range(1.2, 3.0), randf_range(-3.2, -0.8))
		3: # Far front-right
			return Vector3(randf_range(4.2, 6.0), randf_range(1.2, 3.0), randf_range(0.5, 3.0))
		_: # Overhead high drop
			return Vector3(randf_range(0.2, 3.2), randf_range(2.8, 4.2), randf_range(-1.5, 1.5))


func _spawn_fruit() -> void:
	_prune_invalid()
	while _active_fruits.size() >= max_active_fruits:
		var oldest: DryFruit = _active_fruits.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

	var chosen := _pick_weighted_fruit()
	if chosen == null:
		return

	var fruit := dry_fruit_scene.instantiate() as DryFruit
	if fruit == null:
		return

	var start_pos := _pick_spawn_position()
	var target_pos := Vector3(
		randf_range(-0.6, 3.4),
		-2.4,
		randf_range(-1.8, 1.8)
	)
	var flight_t := randf_range(flight_time_min, flight_time_max)

	add_child(fruit)
	fruit.configure(chosen)
	fruit.global_position = start_pos
	fruit.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)

	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var disp := target_pos - start_pos
	fruit.linear_velocity = Vector3(
		disp.x / flight_t,
		(disp.y + 0.5 * gravity * flight_t * flight_t) / flight_t,
		disp.z / flight_t
	)
	fruit.angular_velocity = Vector3(
		randf_range(-6.5, 6.5),
		randf_range(-6.5, 6.5),
		randf_range(-6.5, 6.5)
	)
	_active_fruits.append(fruit)


func _prune_invalid() -> void:
	var kept: Array[DryFruit] = []
	for f in _active_fruits:
		if is_instance_valid(f):
			kept.append(f)
	_active_fruits = kept
