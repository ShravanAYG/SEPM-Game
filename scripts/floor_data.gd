class_name FloorData
extends Resource

@export var floor_id: String = "concrete"
@export var display_name: String = "Concrete Courtyard"
@export var cost: int = 0
@export var floor_scene: PackedScene
@export var bounce: float = 0.45
@export var friction: float = 0.5
@export var roasts_nuts: bool = false
@export var roast_duration: float = 2.0
@export var roast_multiplier: int = 2
@export var thermal_pop_impulse: float = 0.22
@export var linear_damping_on_touch: float = 0.0
@export var bounce_sfx: String = "bounce_stone"
@export_multiline var description: String = ""
