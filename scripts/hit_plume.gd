class_name HitPlume
extends CPUParticles3D

static var _shared_mesh: SphereMesh
static var _shared_material: StandardMaterial3D


static func spawn(parent: Node, world_pos: Vector3, p_color: Color, burst_scale: float = 1.0, particle_count: int = 18) -> HitPlume:
	if parent == null:
		return null
	var plume := HitPlume.new()
	plume.setup(p_color, burst_scale, particle_count)
	parent.add_child(plume)
	plume.global_position = world_pos
	plume.emitting = true
	return plume


func setup(p_color: Color, burst_scale: float = 1.0, particle_count: int = 18) -> void:
	if _shared_mesh == null:
		_shared_mesh = SphereMesh.new()
		_shared_mesh.radius = 0.07
		_shared_mesh.height = 0.14
		_shared_mesh.radial_segments = 6
		_shared_mesh.rings = 3
	if _shared_material == null:
		_shared_material = StandardMaterial3D.new()
		_shared_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_material.vertex_color_use_as_albedo = true
		_shared_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_material.roughness = 0.9

	mesh = _shared_mesh
	material_override = _shared_material

	one_shot = true
	explosiveness = 0.92
	randomness = 0.35
	amount = maxi(particle_count, 6)
	lifetime = 0.45

	emission_shape = EMISSION_SHAPE_SPHERE
	emission_sphere_radius = 0.16 * burst_scale

	direction = Vector3.UP
	spread = 180.0
	gravity = Vector3(0.0, -4.5, 0.0)
	initial_velocity_min = 1.6 * burst_scale
	initial_velocity_max = 3.6 * burst_scale
	damping_min = 2.0
	damping_max = 3.8

	scale_amount_min = 0.55 * burst_scale
	scale_amount_max = 1.25 * burst_scale
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.85))
	scale_curve.add_point(Vector2(0.25, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.0))
	scale_amount_curve = scale_curve

	var base := Color(p_color.r, p_color.g, p_color.b, 1.0)
	var lighter := base.lightened(0.22)
	var darker := base.darkened(0.22)

	var init_grad := Gradient.new()
	init_grad.set_color(0, darker)
	init_grad.set_color(1, lighter)
	color_initial_ramp = init_grad

	var fade_grad := Gradient.new()
	fade_grad.set_color(0, Color(1.0, 1.0, 1.0, 0.95))
	fade_grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fade_grad.add_point(0.6, Color(1.0, 1.0, 1.0, 0.7))
	color_ramp = fade_grad

	finished.connect(queue_free, CONNECT_ONE_SHOT)
