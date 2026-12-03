extends Control

var _tools: Array[ToolData] = []
var _balance_label: Label
var _best_label: Label
var _cards_container: VBoxContainer
var _close_button: Button
var _reset_button: Button
var _confirm_reset: bool = false
var _confirm_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_balance_label = find_child("BalanceLabel", true, false) as Label
	_best_label = find_child("BestLabel", true, false) as Label
	_cards_container = find_child("ToolsList", true, false) as VBoxContainer
	_close_button = find_child("CloseButton", true, false) as Button
	_reset_button = find_child("ResetSaveButton", true, false) as Button
	if _close_button != null:
		_close_button.pressed.connect(close_shop)
	if _reset_button != null:
		_reset_button.pressed.connect(_on_reset_pressed)

	if GameManager != null:
		GameManager.balance_changed.connect(_on_economy_changed)
		GameManager.best_score_changed.connect(_on_economy_changed)
		GameManager.tool_unlocked.connect(_on_tool_changed)
		GameManager.equipped_tool_changed.connect(_on_tool_changed)
		GameManager.save_reset.connect(_on_save_reset)

	_rebuild_cards()


func _process(delta: float) -> void:
	if _confirm_reset:
		_confirm_timer -= delta
		if _confirm_timer <= 0.0:
			_clear_reset_confirm()


func setup(tools: Array[ToolData]) -> void:
	_tools = tools
	if is_node_ready():
		_rebuild_cards()


func open_shop() -> void:
	_clear_reset_confirm()
	visible = true
	get_tree().paused = true
	if SoundFX != null:
		SoundFX.set_saw_hum(false)
	_rebuild_cards()


func close_shop() -> void:
	_clear_reset_confirm()
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB or event.keycode == KEY_ESCAPE:
			close_shop()
			get_viewport().set_input_as_handled()


func _on_economy_changed(_val: int) -> void:
	if visible:
		_rebuild_cards()


func _on_tool_changed(_id: String) -> void:
	if visible:
		_rebuild_cards()


func _on_save_reset() -> void:
	_clear_reset_confirm()
	if visible:
		_rebuild_cards()


func _clear_reset_confirm() -> void:
	_confirm_reset = false
	_confirm_timer = 0.0
	if _reset_button != null:
		_reset_button.text = "Reset Save"


func _on_reset_pressed() -> void:
	if not _confirm_reset:
		_confirm_reset = true
		_confirm_timer = 3.0
		if _reset_button != null:
			_reset_button.text = "Confirm Reset?"
		return
	_clear_reset_confirm()
	if GameManager != null:
		GameManager.reset_save()
	if SoundFX != null:
		SoundFX.play_equip()
	_rebuild_cards()


func _rebuild_cards() -> void:
	if _balance_label != null and GameManager != null:
		_balance_label.text = "Points Balance: %d pts" % GameManager.points_balance
	if _best_label != null and GameManager != null:
		_best_label.text = "Best Run Score: %d" % GameManager.best_score

	if _cards_container == null:
		return

	for child in _cards_container.get_children():
		child.queue_free()

	for td in _tools:
		if td == null:
			continue
		var card := _create_tool_card(td)
		_cards_container.add_child(card)


func _create_tool_card(td: ToolData) -> PanelContainer:
	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	margin.add_child(hbox)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 4)
	hbox.add_child(info_box)

	var title := Label.new()
	var cost_text := "FREE" if td.cost <= 0 else "%d pts" % td.cost
	title.text = "%s — %s" % [td.display_name, cost_text]
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	info_box.add_child(title)

	var mode_text := "Hold-to-Saw (%.2fs tick)" % td.tick_interval if td.is_continuous else "Swing"
	var stats := Label.new()
	stats.text = "Damage: %d  |  Hitbox: %.2f m  |  %s" % [td.damage, td.hitbox_radius, mode_text]
	stats.add_theme_font_size_override("font_size", 15)
	stats.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
	info_box.add_child(stats)

	if not td.description.is_empty():
		var desc := Label.new()
		desc.text = td.description
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 14)
		desc.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
		info_box.add_child(desc)

	var action_btn := Button.new()
	action_btn.name = "Action_" + td.tool_id
	action_btn.custom_minimum_size = Vector2(150, 44)
	action_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var unlocked := GameManager != null and GameManager.is_tool_unlocked(td.tool_id)
	var equipped := GameManager != null and GameManager.equipped_tool == td.tool_id

	if unlocked:
		if equipped:
			action_btn.text = "Equipped"
			action_btn.disabled = true
		else:
			action_btn.text = "Equip"
			action_btn.pressed.connect(_on_equip_pressed.bind(td.tool_id))
	else:
		action_btn.text = "Redeem (%d)" % td.cost
		action_btn.disabled = GameManager == null or not GameManager.can_redeem(td.tool_id, td.cost)
		action_btn.pressed.connect(_on_redeem_pressed.bind(td.tool_id, td.cost))

	hbox.add_child(action_btn)
	return panel


func _on_redeem_pressed(tool_id: String, cost: int) -> void:
	if GameManager != null and GameManager.redeem_tool(tool_id, cost):
		if SoundFX != null:
			SoundFX.play_redeem()
	_rebuild_cards()


func _on_equip_pressed(tool_id: String) -> void:
	if GameManager != null and GameManager.equip_tool(tool_id):
		if SoundFX != null:
			SoundFX.play_equip()
	_rebuild_cards()
