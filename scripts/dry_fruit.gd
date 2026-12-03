class_name DryFruit
extends RigidBody3D

const KERNEL_PROJECTILE_SCENE: PackedScene = preload("res://scenes/kernel_projectile.tscn")
const HitPlumeFx = preload("res://scripts/hit_plume.gd")
const CrackParticlesFx = preload("res://scripts/crack_particles.gd")
const ShockwaveRingFx = preload("res://scripts/shockwave_ring.gd")
const MAX_CHAIN_DEPTH: int = 3

static var _crack_tex_light: ImageTexture
static var _crack_tex_heavy: ImageTexture

@export var data: DryFruitData

var fruit_id: int = 0
var hp: int = 1
var roasted: bool = false

var _consumed: bool = false
var _fever_bounce_active: bool = false
var _last_hit_swing_id: int = -1
var _last_flung_swing_id: int = -1
var _visual_root: Node3D
var _collision_shape: CollisionShape3D
var _crack_overlay_mat: StandardMaterial3D
var _roast_overlay_mat: StandardMaterial3D
var _age: float = 0.0
var _max_lifetime: float = 16.0
var _roast_timer: float = 0.0
var _floor_sfx_cooldown: float = 0.0


func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 6
	body_entered.connect(_on_body_entered)
	_ensure_nodes()
	if data != null:
		configure(data)


func _physics_process(delta: float) -> void:
	_age += delta
	if _floor_sfx_cooldown > 0.0:
		_floor_sfx_cooldown = maxf(0.0, _floor_sfx_cooldown - delta)
	if roasted:
		_roast_timer -= delta
		if _roast_timer <= 0.0:
			roasted = false
			_roast_timer = 0.0
			_refresh_visual_overlay()
	if _age >= _max_lifetime or global_position.y < -12.0:
		queue_free()
		return
	if data != null and data.is_fever_trigger and _visual_root != null:
		_visual_root.rotate_y(2.4 * delta)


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
	roasted = false
	_roast_timer = 0.0
	_consumed = false
	_last_hit_swing_id = -1
	_last_flung_swing_id = -1
	_crack_overlay_mat = null
	_roast_overlay_mat = null

	var floor_data := _get_active_floor_data()
	var mat := PhysicsMaterial.new()
	var base_bounce := floor_data.bounce if floor_data != null else data.bounce
	mat.bounce = maxf(base_bounce, 0.78) if _fever_bounce_active else base_bounce
	mat.friction = floor_data.friction if floor_data != null else data.friction
	physics_material_override = mat
	linear_damp = 0.0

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


func can_be_hit_by_kernel() -> bool:
	return not _consumed and not freeze


func set_fever_bounce(active: bool) -> void:
	_fever_bounce_active = active
	if data != null and physics_material_override != null:
		physics_material_override.bounce = maxf(data.bounce, 0.78) if active else data.bounce


func take_damage(amount: int, hit_dir: Vector3 = Vector3.ZERO) -> Dictionary:
	if _consumed or freeze or data == null:
		return {"hit": false}
	var dir := hit_dir.normalized() if hit_dir.length_squared() > 0.0001 else Vector3.UP
	return _resolve_damage(amount, dir * 0.28, global_position, false, 0)


func apply_tool_hit(swing_id: int, damage: int, impulse: Vector3, hit_world_pos: Vector3, fling_impulse: Vector3 = Vector3.ZERO) -> Dictionary:
	if not can_be_hit_by_swing(swing_id) or data == null:
		return {"hit": false}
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
	return _resolve_damage(damage, impulse, hit_world_pos, false, 0)


func apply_kernel_hit(damage: int, impulse: Vector3, hit_world_pos: Vector3, chain_depth: int = 1) -> Dictionary:
	if not can_be_hit_by_kernel() or data == null:
		return {"hit": false}
	return _resolve_damage(damage, impulse, hit_world_pos, true, chain_depth)


func _resolve_damage(damage: int, impulse: Vector3, hit_world_pos: Vector3, from_kernel: bool, chain_depth: int) -> Dictionary:
	var plume_pos := hit_world_pos if hit_world_pos != Vector3.ZERO else global_position
	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene

	if data.is_hazard:
		_consumed = true
		if from_kernel:
			# Indirect Kernel Blast detonates Chilli Bombs cleanly for bonus points
			HitPlumeFx.spawn(parent_node, plume_pos, Color(1.0, 0.58, 0.16, 0.98), 1.35, 28)
			CrackParticlesFx.spawn(parent_node, plume_pos, Color(1.0, 0.58, 0.16, 1.0), 1.35, 18, true)
			ShockwaveRingFx.spawn(parent_node, global_position, Color(1.0, 0.52, 0.14, 1.0), 2.3)
			queue_free()
			return {
				"hit": true,
				"hazard": false,
				"hazard_detonated": true,
				"points": data.indirect_hazard_bonus,
				"shattered": true,
				"kernel_burst": false,
				"chain_hit": true,
				"chain_depth": chain_depth,
				"fever_trigger": false,
				"fruit_name": data.fruit_name,
				"plume_color": Color(1.0, 0.58, 0.16, 0.98),
				"world_pos": global_position,
			}
		HitPlumeFx.spawn(parent_node, plume_pos, data.plume_color, 1.15, 24)
		CrackParticlesFx.spawn(parent_node, plume_pos, data.plume_color, 1.1, 14)
		apply_central_impulse(impulse)
		queue_free()
		return {
			"hit": true,
			"flung": false,
			"hazard": true,
			"hazard_detonated": false,
			"hazard_damage": data.hazard_damage,
			"points": 0,
			"shattered": true,
			"kernel_burst": false,
			"chain_hit": false,
			"fever_trigger": false,
			"fruit_name": data.fruit_name,
			"plume_color": data.plume_color,
			"world_pos": global_position,
		}

	hp -= maxi(damage, 1)
	if hp <= 0:
		_consumed = true
		var floor_data := _get_active_floor_data()
		var roast_mult := floor_data.roast_multiplier if (roasted and floor_data != null) else 2
		var final_points := data.points_reward * (roast_mult if roasted else 1)
		var did_burst := data.kernel_burst_count > 0 and chain_depth < MAX_CHAIN_DEPTH
		HitPlumeFx.spawn(parent_node, plume_pos, data.plume_color, 1.15, 26)
		CrackParticlesFx.spawn(parent_node, plume_pos, data.plume_color, 1.2 if did_burst else 1.0, 20 if did_burst else 14)
		if did_burst:
			var shock_radius := 1.45 + 0.35 * float(data.kernel_burst_count)
			ShockwaveRingFx.spawn(parent_node, global_position, data.plume_color, shock_radius)
			_apply_shockwave_push(parent_node, shock_radius)
			_spawn_kernel_burst(parent_node, chain_depth + 1)
		queue_free()
		return {
			"hit": true,
			"flung": false,
			"hazard": false,
			"hazard_detonated": false,
			"points": final_points,
			"roasted": roasted,
			"shattered": true,
			"kernel_burst": did_burst,
			"chain_hit": from_kernel,
			"chain_depth": chain_depth,
			"fever_trigger": data.is_fever_trigger,
			"fruit_name": data.fruit_name,
			"plume_color": data.plume_color,
			"world_pos": global_position,
		}

	# Non-lethal crack on floor: update crack visual overlay, emit plume & shell fragments, knockback, and squash pulse
	_update_crack_overlay()
	HitPlumeFx.spawn(parent_node, plume_pos, data.plume_color, 0.85, 16)
	CrackParticlesFx.spawn(parent_node, plume_pos, data.plume_color, 0.85, 10)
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
		"hazard_detonated": false,
		"points": 0,
		"shattered": false,
		"kernel_burst": false,
		"chain_hit": from_kernel,
		"chain_depth": chain_depth,
		"fever_trigger": false,
		"hp_left": hp,
		"max_hp": data.max_hp,
		"fruit_name": data.fruit_name,
		"plume_color": data.plume_color,
		"world_pos": global_position,
	}


func _apply_shockwave_push(parent_node: Node, shock_radius: float) -> void:
	var my_pos := global_position
	for child in parent_node.get_children():
		if child is DryFruit and child != self and not (child as DryFruit)._consumed:
			var other := child as DryFruit
			var offset := other.global_position - my_pos
			var dist := offset.length()
			if dist > 0.05 and dist <= shock_radius:
				var falloff := 1.0 - (dist / shock_radius)
				var push_dir := (offset / dist + Vector3.UP * 0.45).normalized()
				other.apply_central_impulse(push_dir * (0.24 * falloff))


func _spawn_kernel_burst(parent_node: Node, next_chain_depth: int) -> void:
	if parent_node == null or KERNEL_PROJECTILE_SCENE == null:
		return

	var nearby_targets: Array[DryFruit] = []
	var my_pos := global_position
	for child in parent_node.get_children():
		if child is DryFruit and child != self and child.can_be_hit_by_kernel():
			var candidate := child as DryFruit
			if candidate.global_position.distance_to(my_pos) <= 13.0:
				nearby_targets.append(candidate)

	nearby_targets.sort_custom(func(a: DryFruit, b: DryFruit) -> bool:
		return a.global_position.distance_squared_to(my_pos) < b.global_position.distance_squared_to(my_pos)
	)

	var count := data.kernel_burst_count
	var base_angle := randf() * TAU
	for i in range(count):
		var kernel := KERNEL_PROJECTILE_SCENE.instantiate() as Area3D
		if kernel == null:
			continue
		parent_node.add_child(kernel)

		var target_fruit: DryFruit = nearby_targets[i] if i < nearby_targets.size() else null
		var launch_dir: Vector3
		if target_fruit != null:
			launch_dir = (target_fruit.global_position - my_pos).normalized()
		else:
			var angle := base_angle + (TAU * float(i) / float(maxi(count, 1)))
			launch_dir = Vector3(cos(angle), randf_range(0.15, 0.55), sin(angle)).normalized()

		kernel.call(
			"setup",
			my_pos + launch_dir * 0.28,
			launch_dir,
			data.kernel_damage,
			next_chain_depth,
			get_instance_id(),
			target_fruit,
			data.plume_color
		)


func _get_active_floor_data() -> FloorData:
	if not is_inside_tree():
		return null
	var mgr := get_tree().get_first_node_in_group("floor_manager")
	if mgr != null:
		return mgr.get("active_floor") as FloorData
	return null


func _on_body_entered(body: Node) -> void:
	if _consumed or data == null:
		return
	if not body.is_in_group("arena_floor"):
		return
	var floor_data := _get_active_floor_data()
	if floor_data == null:
		return

	if physics_material_override != null:
		physics_material_override.bounce = floor_data.bounce
		physics_material_override.friction = floor_data.friction

	if floor_data.linear_damping_on_touch > 0.0:
		linear_damp = floor_data.linear_damping_on_touch
		linear_velocity = Vector3(linear_velocity.x * 0.35, minf(linear_velocity.y, 0.5), linear_velocity.z * 0.35)
		angular_velocity *= 0.35
	else:
		linear_damp = 0.0

	if _floor_sfx_cooldown <= 0.0:
		_floor_sfx_cooldown = 0.24
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null and not floor_data.bounce_sfx.is_empty():
			audio.call("play_sfx", floor_data.bounce_sfx, -6.0)

	if floor_data.roasts_nuts and not data.is_hazard:
		var was_roasted := roasted
		roasted = true
		_roast_timer = floor_data.roast_duration
		_refresh_visual_overlay()
		if not was_roasted:
			var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
			HitPlume.spawn(parent_node, global_position, Color(1.0, 0.55, 0.16, 0.78), 0.75, 10)
			if floor_data.thermal_pop_impulse > 0.0:
				var scaled_pop := floor_data.thermal_pop_impulse * maxf(mass, 0.03) / 0.04
				apply_central_impulse(Vector3(randf_range(-0.04, 0.04), scaled_pop, randf_range(-0.04, 0.04)))


func _update_crack_overlay() -> void:
	if _visual_root == null or data == null or data.max_hp <= 1:
		return
	var damage_ratio := clampf(1.0 - float(hp) / float(data.max_hp), 0.0, 1.0)
	if _crack_overlay_mat == null:
		_crack_overlay_mat = StandardMaterial3D.new()
		_crack_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_crack_overlay_mat.roughness = 0.92
		_crack_overlay_mat.uv1_triplanar = true
		_crack_overlay_mat.uv1_scale = Vector3(1.6, 1.6, 1.6)
	var crack_tex := _get_crack_texture(damage_ratio >= 0.55)
	_crack_overlay_mat.albedo_texture = crack_tex
	_crack_overlay_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.72 + 0.28 * damage_ratio)
	_crack_overlay_mat.emission_enabled = true
	_crack_overlay_mat.emission_texture = crack_tex
	_crack_overlay_mat.emission = Color(1.0, 0.45, 0.08, 1.0)
	_crack_overlay_mat.emission_energy_multiplier = 0.45 + 0.95 * damage_ratio
	_refresh_visual_overlay()


func _refresh_visual_overlay() -> void:
	if _visual_root == null:
		return
	if roasted:
		if _roast_overlay_mat == null:
			_roast_overlay_mat = StandardMaterial3D.new()
			_roast_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_roast_overlay_mat.albedo_color = Color(1.0, 0.48, 0.12, 0.36)
			_roast_overlay_mat.emission_enabled = true
			_roast_overlay_mat.emission = Color(1.0, 0.42, 0.06, 1.0)
			_roast_overlay_mat.emission_energy_multiplier = 1.25
		_apply_overlay_recursive(_visual_root, _roast_overlay_mat)
	elif _crack_overlay_mat != null:
		_apply_overlay_recursive(_visual_root, _crack_overlay_mat)
	else:
		_apply_overlay_recursive(_visual_root, null)


static func _get_crack_texture(heavy: bool) -> ImageTexture:
	if heavy and _crack_tex_heavy != null:
		return _crack_tex_heavy
	if not heavy and _crack_tex_light != null:
		return _crack_tex_light

	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 4099 if heavy else 1337
	var branch_count := 11 if heavy else 6
	for b in range(branch_count):
		var pos := Vector2(rng.randf_range(20.0, 108.0), rng.randf_range(20.0, 108.0))
		var angle := rng.randf_range(0.0, TAU)
		var steps := 36 if heavy else 26
		for s in range(steps):
			angle += rng.randf_range(-0.45, 0.45)
			pos += Vector2(cos(angle), sin(angle)) * 2.2
			var px := posmod(int(round(pos.x)), size)
			var py := posmod(int(round(pos.y)), size)
			_draw_crack_dab(img, px, py, size, 2 if heavy else 1)

	var tex := ImageTexture.create_from_image(img)
	if heavy:
		_crack_tex_heavy = tex
	else:
		_crack_tex_light = tex
	return tex


static func _draw_crack_dab(img: Image, cx: int, cy: int, size: int, radius: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var d2 := dx * dx + dy * dy
			if d2 > radius * radius + 1:
				continue
			var x := posmod(cx + dx, size)
			var y := posmod(cy + dy, size)
			if d2 == 0:
				img.set_pixel(x, y, Color(0.95, 0.48, 0.12, 0.95))
			else:
				var cur := img.get_pixel(x, y)
				if cur.a < 0.7:
					img.set_pixel(x, y, Color(0.12, 0.05, 0.02, 0.88))


func _apply_overlay_recursive(node: Node, mat: Material) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_overlay = mat
	for child in node.get_children():
		_apply_overlay_recursive(child, mat)


func _play_crack_pulse() -> void:
	if _visual_root == null:
		return
	var tween := create_tween()
	_visual_root.scale = Vector3(1.18, 0.82, 1.18)
	tween.tween_property(_visual_root, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func apply_remote_sync_outcome(new_hp: int, shattered: bool, hit_world_pos: Vector3, flung: bool, fling_vel: Vector3) -> void:
	if _consumed or data == null:
		return
	var parent_node := get_parent() if get_parent() != null else get_tree().current_scene
	var plume_pos := hit_world_pos if hit_world_pos != Vector3.ZERO else global_position
	if flung:
		linear_velocity = fling_vel
		angular_velocity = Vector3(randf_range(-10.0, 10.0), randf_range(-10.0, 10.0), randf_range(-10.0, 10.0))
		return
	if shattered:
		_consumed = true
		HitPlume.spawn(parent_node, plume_pos, data.plume_color, 1.15, 24)
		queue_free()
		return
	hp = maxi(new_hp, 1)
	_update_crack_overlay()
	HitPlume.spawn(parent_node, plume_pos, data.plume_color, 0.85, 14)
	_play_crack_pulse()
