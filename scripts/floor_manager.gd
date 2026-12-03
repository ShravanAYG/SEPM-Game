extends Node3D

signal floor_changed(floor_data: FloorData)

@export var floor_catalog: Array[FloorData] = [
	preload("res://resources/floors/concrete.tres"),
	preload("res://resources/floors/tawa.tres"),
	preload("res://resources/floors/jaggery.tres"),
	preload("res://resources/floors/thali.tres"),
]

var active_floor: FloorData

var _floors_by_id: Dictionary = {}
var _current_floor_instance: Node


func _ready() -> void:
	add_to_group("floor_manager")
	for fd in floor_catalog:
		if fd != null:
			_floors_by_id[fd.floor_id] = fd

	var initial_id := "concrete"
	if GameManager != null:
		GameManager.equipped_floor_changed.connect(equip_floor)
		initial_id = GameManager.equipped_floor

	equip_floor(initial_id)


func get_floor_catalog() -> Array[FloorData]:
	return floor_catalog


func equip_floor(floor_id: String) -> void:
	if not _floors_by_id.has(floor_id):
		if not floor_catalog.is_empty() and floor_catalog[0] != null:
			floor_id = floor_catalog[0].floor_id
		else:
			return

	var fd: FloorData = _floors_by_id[floor_id]
	active_floor = fd

	if is_instance_valid(_current_floor_instance):
		_current_floor_instance.queue_free()
		_current_floor_instance = null

	for child in get_children():
		child.queue_free()

	if fd.floor_scene != null:
		var inst := fd.floor_scene.instantiate()
		add_child(inst)
		_current_floor_instance = inst

		var phys := PhysicsMaterial.new()
		phys.bounce = fd.bounce
		phys.friction = fd.friction
		_configure_floor_bodies(inst, phys)

	_sync_existing_fruits(fd)
	floor_changed.emit(fd)


func _sync_existing_fruits(fd: FloorData) -> void:
	if get_parent() == null:
		return
	for child in get_parent().get_children():
		if child is DryFruit and is_instance_valid(child):
			var fruit := child as DryFruit
			if fruit.physics_material_override != null:
				fruit.physics_material_override.bounce = fd.bounce
				fruit.physics_material_override.friction = fd.friction
			if fd.linear_damping_on_touch <= 0.0:
				fruit.linear_damp = 0.0


func _configure_floor_bodies(node: Node, phys: PhysicsMaterial) -> void:
	if node is StaticBody3D:
		var sb := node as StaticBody3D
		sb.physics_material_override = phys
		sb.add_to_group("arena_floor")
	elif node is RigidBody3D:
		var rb := node as RigidBody3D
		rb.physics_material_override = phys
		rb.add_to_group("arena_floor")
	for child in node.get_children():
		_configure_floor_bodies(child, phys)
