class_name ShockwaveRing
extends Node3D

var _age: float = 0.0
var _duration: float = 0.36
var _target_scale: float = 2.4
var _mat: StandardMaterial3D


static func spawn(parent: Node, world_pos: Vector3, color: Color, radius: float = 2.2) -> Node3D:
	if parent == null:
		return null
	var scene := load("res://scenes/vfx/shockwave_ring.tscn") as PackedScene
	if scene == null:
		return null
	var fx := scene.instantiate() as Node3D
	if fx == null:
		return null
	fx.call("setup", color, radius)
	parent.add_child(fx)
	fx.global_position = Vector3(world_pos.x, maxf(world_pos.y, -2.74), world_pos.z)
	return fx


func setup(p_color: Color, radius: float = 2.2) -> void:
	_target_scale = maxf(radius, 1.0)
	_duration = 0.34 + 0.04 * clampf(radius, 1.0, 4.0)
	_age = 0.0
	scale = Vector3(0.25, 0.25, 0.25)

	var ring_mesh := get_node_or_null("RingMesh") as MeshInstance3D
	if ring_mesh != null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.albedo_color = Color(p_color.r, p_color.g, p_color.b, 0.9)
		_mat.emission_enabled = true
		_mat.emission = p_color.lightened(0.2)
		_mat.emission_energy_multiplier = 1.8
		ring_mesh.material_override = _mat


func _process(delta: float) -> void:
	_age += delta
	var t := clampf(_age / _duration, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)
	var s := lerpf(0.25, _target_scale, eased)
	scale = Vector3(s, lerpf(1.0, 0.45, t), s)

	if _mat != null:
		var c := _mat.albedo_color
		c.a = (1.0 - t) * 0.85
		_mat.albedo_color = c

	if t >= 1.0:
		queue_free()
