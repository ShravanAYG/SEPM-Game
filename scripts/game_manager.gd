extends Node

signal balance_changed(new_balance: int)
signal best_score_changed(new_best: int)
signal tool_unlocked(tool_id: String)
signal equipped_tool_changed(tool_id: String)
signal save_reset

const DEFAULT_SAVE_PATH := "user://save.cfg"
const STARTER_TOOL := "iron_rod"

var save_path: String = DEFAULT_SAVE_PATH
var points_balance: int = 0
var best_score: int = 0
var unlocked_tools: Array[String] = [STARTER_TOOL]
var equipped_tool: String = STARTER_TOOL


func _ready() -> void:
	load_data()


func add_points(amount: int) -> void:
	if amount <= 0:
		return
	points_balance += amount
	balance_changed.emit(points_balance)
	save_data()


func update_best_score(run_score: int) -> void:
	if run_score > best_score:
		best_score = run_score
		best_score_changed.emit(best_score)
		save_data()


func is_tool_unlocked(tool_id: String) -> bool:
	return unlocked_tools.has(tool_id)


func can_redeem(tool_id: String, cost: int) -> bool:
	return not is_tool_unlocked(tool_id) and points_balance >= cost


func redeem_tool(tool_id: String, cost: int) -> bool:
	if is_tool_unlocked(tool_id) or points_balance < cost:
		return false
	points_balance -= cost
	unlocked_tools.append(tool_id)
	equipped_tool = tool_id
	balance_changed.emit(points_balance)
	tool_unlocked.emit(tool_id)
	equipped_tool_changed.emit(equipped_tool)
	save_data()
	return true


func equip_tool(tool_id: String) -> bool:
	if not is_tool_unlocked(tool_id):
		return false
	if equipped_tool == tool_id:
		return true
	equipped_tool = tool_id
	equipped_tool_changed.emit(equipped_tool)
	save_data()
	return true


func save_data() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("economy", "points_balance", points_balance)
	cfg.set_value("economy", "best_score", best_score)
	cfg.set_value("economy", "unlocked_tools", unlocked_tools)
	cfg.set_value("economy", "equipped_tool", equipped_tool)
	cfg.save(save_path)


func load_data() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(save_path)
	if err != OK:
		points_balance = 0
		best_score = 0
		unlocked_tools = [STARTER_TOOL]
		equipped_tool = STARTER_TOOL
		return

	points_balance = maxi(0, int(cfg.get_value("economy", "points_balance", 0)))
	best_score = maxi(0, int(cfg.get_value("economy", "best_score", 0)))

	var loaded_tools = cfg.get_value("economy", "unlocked_tools", [STARTER_TOOL])
	unlocked_tools = [STARTER_TOOL]
	if loaded_tools is Array:
		for item in loaded_tools:
			var tid := str(item)
			if not tid.is_empty() and not unlocked_tools.has(tid):
				unlocked_tools.append(tid)

	var loaded_equipped := str(cfg.get_value("economy", "equipped_tool", STARTER_TOOL))
	equipped_tool = loaded_equipped if is_tool_unlocked(loaded_equipped) else STARTER_TOOL


func reset_save() -> void:
	points_balance = 0
	best_score = 0
	unlocked_tools = [STARTER_TOOL]
	equipped_tool = STARTER_TOOL
	save_data()
	balance_changed.emit(points_balance)
	best_score_changed.emit(best_score)
	equipped_tool_changed.emit(equipped_tool)
	save_reset.emit()
