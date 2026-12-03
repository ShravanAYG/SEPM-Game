class_name FloatingPopup
extends Label

const POPUP_LIFETIME: float = 0.7


static func spawn(
	parent: Control,
	camera: Camera3D,
	world_pos: Vector3,
	popup_text: String,
	color: Color,
	font_size: int = 24
) -> Label:
	if parent == null or camera == null or camera.is_position_behind(world_pos):
		return null

	var screen_pos := camera.unproject_position(world_pos)
	var script_res := load("res://scripts/floating_popup.gd") as GDScript
	var popup := script_res.new() as Label
	if popup == null:
		return null
	popup.text = popup_text
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.position = screen_pos + Vector2(randf_range(-16.0, 16.0) - 55.0, -24.0)
	popup.custom_minimum_size = Vector2(110.0, 0.0)
	popup.pivot_offset = Vector2(55.0, 16.0)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE

	popup.add_theme_font_size_override("font_size", font_size)
	popup.add_theme_color_override("font_color", color)
	popup.add_theme_color_override("font_outline_color", Color.BLACK)
	popup.add_theme_constant_override("outline_size", 5)

	parent.add_child(popup)
	popup.call("play_animation")
	return popup


func play_animation() -> void:
	scale = Vector2(1.28, 1.28)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position:y", position.y - 54.0, POPUP_LIFETIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 0.0, POPUP_LIFETIME).set_delay(0.15).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)
