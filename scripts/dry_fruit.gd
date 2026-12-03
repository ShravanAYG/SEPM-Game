class_name DryFruit
extends RigidBody3D

@export var data: DryFruitData

var hp: int = 1
var _consumed: bool = false
var _last_hit_swing_id: int = -1
var _last_flung_swing_id: int = -1
var _visual_root: Node3D
var _collision_shape: CollisionShape3D
var _age: float = 0.0
var _max_lifetime: float = 16.0


func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 6
	_ensure_nodes()
	if data != null:
		configure(data)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= _max_lifetime or global_position.y < -12.0:
		queue_free()


func _ensure_nodes() -> void:
	if _visual_root == null:
		_visual_root = get_node_or_null("VisualRoot") as Node3D
		if _visual_root == null:
			_visual_root = Node3D.new()
			_visual_root.name = "VisualRoot"
			add_child(_visual_root)
	if _collision_shape == null:
		_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
		if _collision_shape == null:
			_collision_shape = CollisionShape3D.new()
			_collision_shape.name = "CollisionShape3D"
			add_child(_collision_shape)


func configure(p_data: DryFruitData) -> void:
	data = p_data
	if data == null:
		return
	_ensure_nodes()

	contact_monitor = true
	max_contacts_reported = 6
	hp = maxi(data.max_hp, 1)
	mass = maxf(data.mass, 0.01)
	_consumed = false
	_last_hit_swing_id = -1
	_last_flung_swing_id = -1

	var mat := PhysicsMaterial.new()
	mat.bounce = data.bounce
	mat.friction = data.friction
	physics_material_override = mat

	if data.collider_is_sphere:
		var sphere := SphereShape3D.new()
		sphere.radius = data.collider_radius
		_collision_shape.shape = sphere
		_collision_shape.rotation_degrees = Vector3.ZERO
	else:
		var cap := CapsuleShape3D.new()
		cap.radius = data.collider_radius
		cap.height = maxf(data.collider_height, data.collider_radius * 2.0 + 0.01)
		_collision_shape.shape = cap
		_collision_shape.rotation_degrees = data.collider_rotation_deg

	for child in _visual_root.get_children():
		child.queue_free()

	if data.model_scene != null:
		var model_inst := data.model_scene.instantiate()
		_disable_nested_physics(model_inst)
		if model_inst is Node3D:
			var n3d := model_inst as Node3D
			n3d.scale = data.model_scale
			n3d.position = data.model_offset
			n3d.rotation_degrees = data.model_rotation_deg
		_visual_root.add_child(model_inst)


func _disable_nested_physics(node: Node) -> void:
	if node is RigidBody3D:
		var rb := node as RigidBody3D
		rb.freeze = true
		rb.collision_layer = 0
		rb.collision_mask = 0
	elif node is CollisionObject3D:
		var co := node as CollisionObject3D
		co.collision_layer = 0
		co.collision_mask = 0
	elif node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	for child in node.get_children():
		_disable_nested_physics(child)


func _floor_contact_height() -> float:
	if data == null:
		return 0.35
	if data.collider_is_sphere:
		return data.collider_radius
	if absf(data.collider_rotation_deg.z) > 45.0 or absf(data.collider_rotation_deg.x) > 45.0:
		return data.collider_radius
	return data.collider_height * 0.5


func is_on_floor_for_smash() -> bool:
	for body in get_colliding_bodies():
		if body is RigidBody3D and (body as RigidBody3D).freeze:
			return true
		if body is StaticBody3D:
			return true
	# Also allow tiny hops very close to the floor plane (y = -2.82)
	return global_position.y <= -2.82 + _floor_contact_height() + 0.16


func can_be_hit_by_swing(swing_id: int) -> bool:
	return not _consumed and not freeze and swing_id != _last_hit_swing_id and swing_id != _last_flung_swing_id


func apply_tool_hit(swing_id: int, damage: int, impulse: Vector3, hit_world_pos: Vector3, fling_impulse: Vector3 = Vector3.ZERO) -> Dictionary:
	if not can_be_hit_by_swing(swing_id) or data == null:
		return {"hit": false}

	var plume_pos := hit_world_pos if hit_world_pos != Vector3.ZERO else global_position
	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene

	# Only smash/score/damage when the nut is on the floor; otherwise fling it!
	if not is_on_floor_for_smash():
		_last_flung_swing_id = swing_id
		var launch := fling_impulse if fling_impulse != Vector3.ZERO else Vector3(
			randf_range(-2.5, 2.5),
			randf_range(4.5, 7.0),
			randf_range(-2.5, 2.5)
		)
		linear_velocity = launch
		angular_velocity = Vector3(
			randf_range(-14.0, 14.0),
			randf_range(-14.0, 14.0),
			randf_range(-14.0, 14.0)
		)
		return {
			"hit": true,
			"flung": true,
			"hazard": false,
			"points": 0,
			"shattered": false,
			"fruit_name": data.fruit_name,
			"world_pos": global_position,
		}

	_last_hit_swing_id = swing_id

	if data.is_hazard:
		_consumed = true
		HitPlume.spawn(parent_node, plume_pos, data.plume_color, 1.15, 24)
		apply_central_impulse(impulse)
		queue_free()
		return {
			"hit": true,
			"flung": false,
			"hazard": true,
			"hazard_damage": data.hazard_damage,
			"points": 0,
			"shattered": true,
			"fruit_name": data.fruit_name,
			"plume_color": data.plume_color,
			"world_pos": global_position,
		}

	hp -= maxi(damage, 1)
	if hp <= 0:
		_consumed = true
		HitPlume.spawn(parent_node, plume_pos, data.plume_color, 1.15, 26)
		queue_free()
		return {
			"hit": true,
			"flung": false,
			"hazard": false,
			"points": data.points_reward,
			"shattered": true,
			"fruit_name": data.fruit_name,
			"plume_color": data.plume_color,
			"world_pos": global_position,
		}

	# Non-lethal crack on floor: small plume of the nut's color + physical knockback + squash pulse
	HitPlume.spawn(parent_node, plume_pos, data.plume_color, 0.85, 16)
	apply_central_impulse(impulse)
	apply_torque_impulse(Vector3(
		randf_range(-0.08, 0.08),
		randf_range(-0.08, 0.08),
		randf_range(-0.08, 0.08)
	))
	_play_crack_pulse()

	return {
		"hit": true,
		"flung": false,
		"hazard": false,
		"points": 0,
		"shattered": false,
		"hp_left": hp,
		"max_hp": data.max_hp,
		"fruit_name": data.fruit_name,
		"plume_color": data.plume_color,
		"world_pos": global_position,
	}


func _play_crack_pulse() -> void:
	if _visual_root == null:
		return
	var tween := create_tween()
	_visual_root.scale = Vector3(1.18, 0.82, 1.18)
	tween.tween_property(_visual_root, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
