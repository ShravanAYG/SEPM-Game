class_name ToolData
extends Resource

@export var tool_id: String = "iron_rod"
@export var display_name: String = "Iron Rod"
@export var visual_node_name: String = "IronRodVisual"
@export var visual_scene: PackedScene
@export var cost: int = 0
@export var damage: int = 1
@export var hitbox_radius: float = 0.35
@export var hitbox_height: float = 2.6
@export var swing_down_duration: float = 0.085
@export var return_duration: float = 0.16
@export var impulse_power: float = 0.28
@export var is_continuous: bool = false
@export var tick_interval: float = 0.15
@export_multiline var description: String = ""
