class_name CrackParticles
extends GPUParticles3D

var _age: float = 0.0
var _max_age: float = 1.0


static func spawn(
	parent: Node,
	world_pos: Vector3,
	color: Color,
	burst_scale: float = 1.0,
	particle_count: int = 16,
	sparks: bool = false
) -> GPUParticles3D:
	if parent == null:
		return null
	var scene := load("res://scenes/vfx/crack_particles.tscn") as PackedScene
	if scene == null:
		return null

	var fx := scene.instantiate() as GPUParticles3D
	if fx == null:
		return null

	fx.call("configure", color, burst_scale, particle_count, sparks)
	parent.add_child(fx)
	fx.global_position = world_pos
	fx.restart()
	fx.emitting = true
	return fx


func configure(p_color: Color, burst_scale: float = 1.0, particle_count: int = 16, sparks: bool = false) -> void:
	amount = maxi(particle_count, 6)
	lifetime = 0.42 if sparks else 0.62
	_max_age = lifetime + 0.35

	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 0.14 * burst_scale
	mat.direction = Vector3.UP
	mat.spread = 180.0 if not sparks else 145.0
	mat.initial_velocity_min = (4.2 if sparks else 2.2) * burst_scale
	mat.initial_velocity_max = (8.4 if sparks else 4.8) * burst_scale
	mat.gravity = Vector3(0.0, -7.5 if sparks else -13.0, 0.0)
	mat.damping_min = 1.2
	mat.damping_max = 2.4
	mat.angular_velocity_min = -420.0
	mat.angular_velocity_max = 420.0
	mat.scale_min = (0.45 if sparks else 0.7) * burst_scale
	mat.scale_max = (0.95 if sparks else 1.45) * burst_scale

	var base := Color(p_color.r, p_color.g, p_color.b, 1.0)
	var grad := Gradient.new()
	if sparks:
		grad.set_color(0, Color(1.0, 0.96, 0.65, 1.0))
		grad.set_color(1, Color(1.0, 0.42, 0.08, 0.0))
		grad.add_point(0.55, Color(1.0, 0.74, 0.2, 0.9))
	else:
		var end_col := base.darkened(0.25)
		end_col.a = 0.0
		grad.set_color(0, base.lightened(0.18))
		grad.set_color(1, end_col)
		grad.add_point(0.7, Color(base.r, base.g, base.b, 0.95))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	mat.color_ramp = grad_tex

	process_material = mat

	var chip_mesh := BoxMesh.new()
	chip_mesh.size = Vector3(0.05, 0.03, 0.14) if sparks else Vector3(0.09, 0.045, 0.07)
	var draw_mat := StandardMaterial3D.new()
	draw_mat.vertex_color_use_as_albedo = true
	draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if sparks:
		draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		draw_mat.emission_enabled = true
		draw_mat.emission = Color(1.0, 0.72, 0.2, 1.0)
		draw_mat.emission_energy_multiplier = 2.2
	else:
		draw_mat.roughness = 0.85
	chip_mesh.material = draw_mat
	draw_pass_1 = chip_mesh


func _process(delta: float) -> void:
	_age += delta
	if _age >= _max_age:
		queue_free()
