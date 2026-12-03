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
var _fruits_by_id: Dictionary = {}
var _next_fruit_id: int = 1


func _ready() -> void:
	if LanManager != null:
		LanManager.match_state_changed.connect(_on_lan_match_state_changed)
	if not (LanManager != null and LanManager.is_lan_active() and not LanManager.is_lan_host()):
		_spawn_fruit()


func _process(delta: float) -> void:
	if _paused or dry_fruit_scene == null or fruit_catalog.is_empty():
		return
	if LanManager != null and LanManager.is_lan_active():
		if not LanManager.is_lan_host() or not LanManager.lan_match_active:
			return

	_elapsed += delta
	var ramp := clampf(_elapsed / 60.0, 0.0, 1.0)
	var current_interval := maxf(min_spawn_interval, spawn_interval - _elapsed * 0.0045)
	if _masala_fever:
		current_interval *= 0.42
	_timer += delta
	if _timer >= current_interval:
		_timer -= current_interval
		_spawn_fruit()
		# Progressive 2-3 fruit volleys as pace ramps up (or dense nut rain during Masala Fever)
		if _masala_fever:
			_spawn_fruit()
			if randf() < 0.45:
				_spawn_fruit()
		elif _elapsed > 26.0 and randf() < lerpf(0.18, 0.40, ramp):
			_spawn_fruit()
			if randf() < lerpf(0.18, 0.42, ramp):
				_spawn_fruit()
		elif _elapsed > 8.0 and randf() < 0.28:
			_spawn_fruit()


func _on_lan_match_state_changed(is_active: bool, _remaining_sec: float) -> void:
	if is_active:
		clear_active_fruits()
		_paused = false
		if LanManager.is_lan_host():
			_spawn_fruit()


func set_masala_fever(active: bool) -> void:
	_masala_fever = active
	_prune_invalid()
	for child in get_children():
		if child is DryFruit and is_instance_valid(child):
			(child as DryFruit).set_fever_bounce(active)


func set_spawning_paused(paused: bool) -> void:
	_paused = paused


func clear_active_fruits() -> void:
	for f in _active_fruits:
		if is_instance_valid(f):
			f.queue_free()
	_active_fruits.clear()
	_fruits_by_id.clear()
	_timer = 0.0
	_elapsed = 0.0
	_masala_fever = false


func _effective_weight(item: DryFruitData) -> float:
	var base := maxf(item.spawn_weight, 0.01)
	var ramp := clampf(_elapsed / 60.0, 0.0, 1.0)
	if item.is_hazard:
		if _elapsed < 5.0:
			return 0.0
		return base * lerpf(0.55, 1.15, ramp)
	if item.is_fever_trigger:
		return base * (0.35 if _elapsed < 8.0 else 1.0)
	if item.max_hp >= 5:
		if _elapsed < 8.0:
			return 0.0
		return base * lerpf(0.45, 1.35, ramp)
	if item.max_hp >= 2:
		return base * lerpf(0.55, 1.2, ramp)
	return base * lerpf(1.25, 0.85, ramp)


func _pick_weighted_fruit() -> DryFruitData:
	var candidates: Array[DryFruitData] = []
	for item in fruit_catalog:
		if item == null:
			continue
		if _masala_fever and (item.is_hazard or item.is_fever_trigger):
			continue
		if _effective_weight(item) > 0.0:
			candidates.append(item)
	if candidates.is_empty():
		candidates = fruit_catalog

	var total_weight := 0.0
	for item in candidates:
		if item != null:
			total_weight += maxf(_effective_weight(item), 0.01)
	if total_weight <= 0.0:
		return candidates[0]
	var roll := randf() * total_weight
	var acc := 0.0
	for item in candidates:
		if item == null:
			continue
		acc += maxf(_effective_weight(item), 0.01)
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
	var chosen := _pick_weighted_fruit()
	if chosen == null:
		return

	var start_pos := _pick_spawn_position()
	var target_pos := Vector3(
		randf_range(-0.6, 3.4),
		-2.4,
		randf_range(-1.8, 1.8)
	)
	var flight_t := randf_range(flight_time_min, flight_time_max)
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var disp := target_pos - start_pos
	var lin_vel := Vector3(
		disp.x / flight_t,
		(disp.y + 0.5 * gravity * flight_t * flight_t) / flight_t,
		disp.z / flight_t
	)
	var ang_vel := Vector3(
		randf_range(-6.5, 6.5),
		randf_range(-6.5, 6.5),
		randf_range(-6.5, 6.5)
	)
	var rot := Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	var fid := _next_fruit_id
	_next_fruit_id += 1

	_spawn_fruit_instance(fid, chosen, start_pos, rot, lin_vel, ang_vel)

	if LanManager != null and LanManager.is_lan_host() and LanManager.is_peer_connected() and not multiplayer.get_peers().is_empty():
		var cat_idx := fruit_catalog.find(chosen)
		var server_ms := LanManager.get_synced_server_ms()
		_rpc_spawn_fruit.rpc(fid, cat_idx, start_pos, rot, lin_vel, ang_vel, server_ms)


func _spawn_fruit_instance(fid: int, chosen: DryFruitData, start_pos: Vector3, rot: Vector3, lin_vel: Vector3, ang_vel: Vector3) -> DryFruit:
	_prune_invalid()
	while _active_fruits.size() >= max_active_fruits:
		var oldest: DryFruit = _active_fruits.pop_front()
		if is_instance_valid(oldest):
			_fruits_by_id.erase(oldest.fruit_id)
			oldest.queue_free()

	var fruit := dry_fruit_scene.instantiate() as DryFruit
	if fruit == null:
		return null

	add_child(fruit)
	fruit.fruit_id = fid
	fruit.configure(chosen)
	if _masala_fever and fruit.has_method("set_fever_bounce"):
		fruit.call("set_fever_bounce", true)
	fruit.global_position = start_pos
	fruit.rotation = rot
	fruit.linear_velocity = lin_vel
	fruit.angular_velocity = ang_vel
	_active_fruits.append(fruit)
	_fruits_by_id[fid] = fruit
	return fruit


@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_fruit(fid: int, catalog_idx: int, start_pos: Vector3, rot: Vector3, lin_vel: Vector3, ang_vel: Vector3, spawn_server_ms: int) -> void:
	if catalog_idx < 0 or catalog_idx >= fruit_catalog.size():
		return
	var chosen := fruit_catalog[catalog_idx]
	if chosen == null:
		return
	# Compensate initial arc with synced server clock offset
	var dt_lag := 0.0
	if LanManager != null:
		dt_lag = clampf(float(LanManager.get_synced_server_ms() - spawn_server_ms) / 1000.0, 0.0, 0.35)
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var adj_pos := start_pos + lin_vel * dt_lag + Vector3(0.0, -0.5 * g * dt_lag * dt_lag, 0.0)
	var adj_vel := lin_vel + Vector3(0.0, -g * dt_lag, 0.0)
	_spawn_fruit_instance(fid, chosen, adj_pos, rot, adj_vel, ang_vel)


func broadcast_fruit_outcome(fid: int, new_hp: int, shattered: bool, hit_pos: Vector3, flung: bool, fling_vel: Vector3) -> void:
	if LanManager == null or not LanManager.is_lan_active() or not LanManager.is_peer_connected() or multiplayer.get_peers().is_empty():
		return
	_rpc_apply_fruit_outcome.rpc(fid, new_hp, shattered, hit_pos, flung, fling_vel)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_apply_fruit_outcome(fid: int, new_hp: int, shattered: bool, hit_pos: Vector3, flung: bool, fling_vel: Vector3) -> void:
	var raw = _fruits_by_id.get(fid, null)
	if raw == null or not is_instance_valid(raw):
		_fruits_by_id.erase(fid)
		return
	var fruit := raw as DryFruit
	if fruit != null:
		fruit.apply_remote_sync_outcome(new_hp, shattered, hit_pos, flung, fling_vel)
		if shattered:
			_fruits_by_id.erase(fid)


func _prune_invalid() -> void:
	var kept: Array[DryFruit] = []
	for f in _active_fruits:
		if is_instance_valid(f):
			kept.append(f)
	_active_fruits = kept
	for fid in _fruits_by_id.keys():
		if not is_instance_valid(_fruits_by_id[fid]):
			_fruits_by_id.erase(fid)
