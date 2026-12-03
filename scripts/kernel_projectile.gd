class_name KernelProjectile
extends Area3D

@export var speed: float = 14.0
@export var gravity_accel: float = 4.2
@export var homing_strength: float = 4.5
@export var max_lifetime: float = 1.35

var damage: int = 1
var chain_depth: int = 1
var source_fruit_id: int = 0
var velocity: Vector3 = Vector3.ZERO

var _age: float = 0.0
var _hit: bool = false
var _target_fruit: DryFruit


func setup(p_origin: Vector3, p_dir: Vector3, p_damage: int, p_chain_depth: int, p_source_id: int, p_target: DryFruit = null, p_color: Color = Color(1.0, 0.78, 0.28, 1.0)) -> void:
	global_position = p_origin
	damage = maxi(p_damage, 1)
	chain_depth = p_chain_depth
	source_fruit_id = p_source_id
	_target_fruit = p_target
	velocity = p_dir.normalized() * speed
	_apply_tint(p_color)


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _hit:
		return

	_age += delta
	if _age >= max_lifetime or global_position.y < -6.0:
		queue_free()
		return

	if is_instance_valid(_target_fruit) and _target_fruit.can_be_hit_by_kernel():
		var desired_dir := (_target_fruit.global_position - global_position).normalized()
		var current_dir := velocity.normalized()
		var steered := current_dir.lerp(desired_dir, minf(1.0, homing_strength * delta)).normalized()
		velocity = steered * speed
	else:
		velocity.y -= gravity_accel * delta

	global_position += velocity * delta
	rotation += Vector3(12.0, 9.0, 7.0) * delta

	for body in get_overlapping_bodies():
		if _try_hit_body(body):
			return


func _on_body_entered(body: Node3D) -> void:
	if not _hit:
		_try_hit_body(body)


func _try_hit_body(body: Node3D) -> bool:
	if not (body is DryFruit):
		return false
	var fruit := body as DryFruit
	if fruit.get_instance_id() == source_fruit_id or not fruit.can_be_hit_by_kernel():
		return false

	_hit = true
	var impulse := velocity.normalized() * 0.28
	var result := fruit.apply_kernel_hit(damage, impulse, global_position, chain_depth)
	if bool(result.get("hit", false)):
		for controller in get_tree().get_nodes_in_group("tool_controller"):
			if controller.has_method("on_kernel_chain_hit"):
				controller.call("on_kernel_chain_hit", result)

	queue_free()
	return true


func _apply_tint(p_color: Color) -> void:
	var mesh_inst := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mesh_inst == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = p_color.lightened(0.15)
	mat.emission_enabled = true
	mat.emission = p_color
	mat.emission_energy_multiplier = 1.6
	mat.roughness = 0.35
	mesh_inst.material_override = mat
