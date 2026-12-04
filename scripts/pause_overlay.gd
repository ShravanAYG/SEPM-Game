extends Control

var _title_label: Label
var _resume_button: Button
var _shop_button: Button
var _restart_button: Button
var _reset_save_button: Button
var _mute_button: Button
var _touch_mode_button: Button
var _has_started: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_title_label = find_child("TitleLabel", true, false) as Label
	_resume_button = find_child("ResumeButton", true, false) as Button
	_shop_button = find_child("OpenShopButton", true, false) as Button
	_restart_button = find_child("RestartRunButton", true, false) as Button
	_reset_save_button = find_child("ResetSaveButton", true, false) as Button
	_mute_button = find_child("MuteButton", true, false) as Button
	_touch_mode_button = find_child("TouchModeButton", true, false) as Button

	if _resume_button != null:
		_resume_button.pressed.connect(resume_game)
	if _shop_button != null:
		_shop_button.pressed.connect(_on_open_shop_pressed)
	if _restart_button != null:
		_restart_button.pressed.connect(_on_restart_pressed)
	if _reset_save_button != null:
		_reset_save_button.pressed.connect(_on_reset_save_pressed)
	if _mute_button != null:
		_mute_button.pressed.connect(_on_mute_pressed)
	if _touch_mode_button != null:
		_touch_mode_button.pressed.connect(_on_touch_mode_pressed)

	# Show lightweight Start overlay on launch
	open_start_menu()


func open_start_menu() -> void:
	_has_started = false
	visible = true
	get_tree().paused = true
	if _title_label != null:
		_title_label.text = "DRY FRUIT NINJA"
	if _resume_button != null:
		_resume_button.text = "Play Game"
	if _restart_button != null:
		_restart_button.visible = false
	_sync_mute_label()


func open_pause_menu() -> void:
	_has_started = true
	visible = true
	get_tree().paused = true
	if _title_label != null:
		_title_label.text = "PAUSED"
	if _resume_button != null:
		_resume_button.text = "Resume (Esc)"
	if _restart_button != null:
		_restart_button.visible = true
	_sync_mute_label()


func resume_game() -> void:
	_has_started = true
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var shop := get_parent().get_node_or_null("ShopMenu") as Control if get_parent() != null else null
		if shop != null and shop.visible:
			return
		if event.keycode == KEY_TAB and visible:
			_on_open_shop_pressed()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			if visible:
				if _has_started:
					resume_game()
			else:
				open_pause_menu()
			get_viewport().set_input_as_handled()


func _on_open_shop_pressed() -> void:
	visible = false
	var shop := get_parent().get_node_or_null("ShopMenu") as Control if get_parent() != null else null
	if shop != null and shop.has_method("open_shop"):
		shop.call("open_shop")


func _on_restart_pressed() -> void:
	resume_game()
	for ctrl in get_tree().get_nodes_in_group("tool_controller"):
		if ctrl.has_method("restart_game"):
			ctrl.call("restart_game")


func _on_reset_save_pressed() -> void:
	if GameManager != null:
		GameManager.reset_save()
	if AudioManager != null:
		AudioManager.play_sfx("crack", -4.0)


func _on_mute_pressed() -> void:
	if AudioManager != null:
		AudioManager.muted = not AudioManager.muted
	_sync_mute_label()


func _sync_mute_label() -> void:
	if _mute_button != null and AudioManager != null:
		_mute_button.text = "Audio: OFF" if AudioManager.muted else "Audio: ON"
	_sync_touch_mode_label()


func _on_touch_mode_pressed() -> void:
	for ctrl in get_tree().get_nodes_in_group("tool_controller"):
		if ctrl.has_method("cycle_mobile_controls_mode"):
			ctrl.call("cycle_mobile_controls_mode")
	_sync_touch_mode_label()


func _sync_touch_mode_label() -> void:
	if _touch_mode_button == null:
		return
	for ctrl in get_tree().get_nodes_in_group("tool_controller"):
		if ctrl.has_method("get_mobile_controls_label"):
			_touch_mode_button.text = str(ctrl.call("get_mobile_controls_label"))
			return
