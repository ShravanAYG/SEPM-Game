class_name DryFruitData
extends Resource

@export var fruit_name: String = "Peanut"
@export var model_scene: PackedScene
@export var model_scale: Vector3 = Vector3.ONE
@export var model_offset: Vector3 = Vector3.ZERO
@export var model_rotation_deg: Vector3 = Vector3.ZERO

@export_group("Physics & Combat")
@export var max_hp: int = 1
@export var points_reward: int = 10
@export var mass: float = 0.05
@export var bounce: float = 0.45
@export var friction: float = 0.5
@export var collider_is_sphere: bool = false
@export var collider_radius: float = 0.25
@export var collider_height: float = 1.0
@export var collider_rotation_deg: Vector3 = Vector3.ZERO

@export_group("Kernel Blast & Specials")
@export var kernel_burst_count: int = 0
@export var kernel_damage: int = 1
@export var is_fever_trigger: bool = false
@export var indirect_hazard_bonus: int = 50

@export_group("Hazard & VFX")
@export var is_hazard: bool = false
@export var hazard_damage: int = 25
@export var plume_color: Color = Color(0.84, 0.67, 0.45, 0.95)
@export var spawn_weight: float = 1.0
