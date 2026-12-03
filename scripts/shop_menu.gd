extends Control

enum ShopTab {
	TOOLS,
	FLOORS,
}

var _tools: Array[ToolData] = []
var _floors: Array[FloorData] = []
var _active_tab: ShopTab = ShopTab.TOOLS

var _balance_label: Label
var _best_label: Label
var _cards_container: VBoxContainer
var _close_button: Button
var _tools_tab_button: Button
var _floors_tab_button: Button
var _reset_save_button: Button
var _confirm_reset: bool = false
var _confirm_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_balance_label = find_child("BalanceLabel", true, false) as Label
	_best_label = find_child("BestLabel", true, false) as Label
	_cards_container = find_child("ToolsList", true, false) as VBoxContainer
	_close_button = find_child("CloseButton", true, false) as Button
	_tools_tab_button = find_child("ToolsTabButton", true, false) as Button
	_floors_tab_button = find_child("FloorsTabButton", true, false) as Button
	_reset_save_button = find_child("ResetSaveButton", true, false) as Button

	if _close_button != null:
		_close_button.pressed.connect(close_shop)
	if _tools_tab_button != null:
		_tools_tab_button.pressed.connect(_switch_tab.bind(ShopTab.TOOLS))
	if _floors_tab_button != null:
		_floors_tab_button.pressed.connect(_switch_tab.bind(ShopTab.FLOORS))
	if _reset_save_button != null:
		_reset_save_button.pressed.connect(_on_reset_save_pressed)

	if GameManager != null:
		GameManager.balance_changed.connect(_on_economy_changed)
		GameManager.best_score_changed.connect(_on_economy_changed)
		GameManager.tool_unlocked.connect(_on_item_changed)
		GameManager.equipped_tool_changed.connect(_on_item_changed)
		GameManager.floor_unlocked.connect(_on_item_changed)
		GameManager.equipped_floor_changed.connect(_on_item_changed)
		GameManager.save_reset.connect(_on_save_reset)

	_rebuild_cards()


func _process(delta: float) -> void:
	if _confirm_reset:
		_confirm_timer -= delta
		if _confirm_timer <= 0.0:
			_clear_reset_confirm()


func setup(tools: Array[ToolData], floors: Array[FloorData] = []) -> void:
	_tools = tools
	_floors = floors
	if is_node_ready():
		_rebuild_cards()


func set_floors(floors: Array[FloorData]) -> void:
	_floors = floors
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


func _switch_tab(tab: ShopTab) -> void:
	_active_tab = tab
	_rebuild_cards()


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


func _on_item_changed(_id: String) -> void:
	if visible:
		_rebuild_cards()


func _on_save_reset() -> void:
	_clear_reset_confirm()
	if visible:
		_rebuild_cards()


func _clear_reset_confirm() -> void:
	_confirm_reset = false
	_confirm_timer = 0.0
	if _reset_save_button != null:
		_reset_save_button.text = "Reset Save"


func _on_reset_save_pressed() -> void:
	if not _confirm_reset:
		_confirm_reset = true
		_confirm_timer = 3.0
		if _reset_save_button != null:
			_reset_save_button.text = "Confirm Reset?"
		return
	_clear_reset_confirm()
	if GameManager != null:
		GameManager.reset_save()
	if AudioManager != null:
		AudioManager.play_sfx("crack", -4.0)
	if SoundFX != null:
		SoundFX.play_equip()
	_rebuild_cards()


func _rebuild_cards() -> void:
	if _balance_label != null and GameManager != null:
		_balance_label.text = "Points Balance: %d pts" % GameManager.points_balance
	if _best_label != null and GameManager != null:
		_best_label.text = "Best Run Score: %d" % GameManager.best_score

	if _tools_tab_button != null:
		_tools_tab_button.button_pressed = (_active_tab == ShopTab.TOOLS)
	if _floors_tab_button != null:
		_floors_tab_button.button_pressed = (_active_tab == ShopTab.FLOORS)

	if _cards_container == null:
		return

	for child in _cards_container.get_children():
		child.queue_free()

	if _active_tab == ShopTab.TOOLS:
		for td in _tools:
			if td != null:
				_cards_container.add_child(_create_tool_card(td))
	else:
		if _floors.is_empty():
			var mgr := get_tree().get_first_node_in_group("floor_manager")
			if mgr != null and mgr.has_method("get_floor_catalog"):
				_floors = mgr.call("get_floor_catalog")
		for fd in _floors:
			if fd != null:
				_cards_container.add_child(_create_floor_card(fd))


func _create_card_shell() -> Dictionary:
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
	return {"panel": panel, "hbox": hbox, "info": info_box}


func _create_tool_card(td: ToolData) -> PanelContainer:
	var shell := _create_card_shell()
	var info_box: VBoxContainer = shell["info"]
	var hbox: HBoxContainer = shell["hbox"]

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
			action_btn.pressed.connect(_on_equip_tool_pressed.bind(td.tool_id))
	else:
		action_btn.text = "Redeem (%d)" % td.cost
		action_btn.disabled = GameManager == null or not GameManager.can_redeem(td.tool_id, td.cost)
		action_btn.pressed.connect(_on_redeem_tool_pressed.bind(td.tool_id, td.cost))

	hbox.add_child(action_btn)
	return shell["panel"]


func _create_floor_card(fd: FloorData) -> PanelContainer:
	var shell := _create_card_shell()
	var info_box: VBoxContainer = shell["info"]
	var hbox: HBoxContainer = shell["hbox"]

	var title := Label.new()
	var cost_text := "FREE" if fd.cost <= 0 else "%d pts" % fd.cost
	title.text = "%s — %s" % [fd.display_name, cost_text]
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	info_box.add_child(title)

	var mod_text := "2x Roast Buff" if fd.roasts_nuts else ("Pin & Slow" if fd.linear_damping_on_touch > 0.0 else "Standard")
	var stats := Label.new()
	stats.text = "Bounce: %.2f  |  Friction: %.2f  |  %s" % [fd.bounce, fd.friction, mod_text]
	stats.add_theme_font_size_override("font_size", 15)
	stats.add_theme_color_override("font_color", Color(0.75, 0.95, 0.82))
	info_box.add_child(stats)

	if not fd.description.is_empty():
		var desc := Label.new()
		desc.text = fd.description
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 14)
		desc.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
		info_box.add_child(desc)

	var action_btn := Button.new()
	action_btn.name = "FloorAction_" + fd.floor_id
	action_btn.custom_minimum_size = Vector2(150, 44)
	action_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var unlocked := GameManager != null and GameManager.is_floor_unlocked(fd.floor_id)
	var equipped := GameManager != null and GameManager.equipped_floor == fd.floor_id

	if unlocked:
		if equipped:
			action_btn.text = "Active"
			action_btn.disabled = true
		else:
			action_btn.text = "Use Arena"
			action_btn.pressed.connect(_on_equip_floor_pressed.bind(fd.floor_id))
	else:
		action_btn.text = "Unlock (%d)" % fd.cost
		action_btn.disabled = GameManager == null or not GameManager.can_redeem_floor(fd.floor_id, fd.cost)
		action_btn.pressed.connect(_on_redeem_floor_pressed.bind(fd.floor_id, fd.cost))

	hbox.add_child(action_btn)
	return shell["panel"]


func _on_redeem_tool_pressed(tool_id: String, cost: int) -> void:
	if GameManager != null and GameManager.redeem_tool(tool_id, cost):
		if AudioManager != null:
			AudioManager.play_sfx("shop_buy", -2.0)
		if SoundFX != null:
			SoundFX.play_redeem()
	_rebuild_cards()


func _on_equip_tool_pressed(tool_id: String) -> void:
	if GameManager != null and GameManager.equip_tool(tool_id):
		if SoundFX != null:
			SoundFX.play_equip()
	_rebuild_cards()


func _on_redeem_floor_pressed(floor_id: String, cost: int) -> void:
	if GameManager != null and GameManager.redeem_floor(floor_id, cost):
		if AudioManager != null:
			AudioManager.play_sfx("shop_buy", -2.0)
	_rebuild_cards()


func _on_equip_floor_pressed(floor_id: String) -> void:
	if GameManager != null:
		GameManager.equip_floor(floor_id)
	_rebuild_cards()
