extends Node

## 句子机甲关卡控制：每次只生成一台机甲（场上仅此一个怪物），
## 肩甲承载一整句英语，整句输入完成才消除整台机甲；共挑战若干台机甲。
## 句子按教材单元索引：data/sentence_dragons.json 的 units[book_id::unit_id]。
const DragonScript = preload("res://scripts/SentenceDragon.gd")
const DATA_PATH := "res://data/sentence_dragons.json"

var units: Dictionary = {}
var unit_key := ""
var unit_title := ""
var pool: Array = []
var total := 0
var next_index := 0
var spawned_count := 0
var cleared_count := 0
var active_dragon = null
var finished := false
var pending_delay := -1.0
var current_sentence := ""
var current_cn := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if not Global.game_started.is_connected(_on_game_started):
		Global.game_started.connect(_on_game_started)
	if not Global.game_over.is_connected(_on_global_game_over):
		Global.game_over.connect(_on_global_game_over)
	_load_units()


func _load_units() -> void:
	if not units.is_empty():
		return
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary and parsed.get("units") is Dictionary:
			units = (parsed.units as Dictionary).duplicate(true)


## 该教材单元是否有可玩的句子关卡
func can_play_unit(key: String) -> bool:
	_load_units()
	var k := String(key).strip_edges()
	if k == "" or not units.has(k):
		return false
	var u = units[k]
	return u is Dictionary and u.get("items", []) is Array and not (u.get("items", []) as Array).is_empty()


func unit_title_for(key: String) -> String:
	_load_units()
	var k := String(key).strip_edges()
	if units.has(k) and units[k] is Dictionary:
		return String((units[k] as Dictionary).get("title", k))
	return k


## 第一个可玩的句子单元：优先同册教材，其次全局第一个有句子的单元。
func first_playable_unit(preferred_book_id: String = "") -> String:
	_load_units()
	var pref := String(preferred_book_id).strip_edges()
	if pref != "":
		for k in units.keys():
			var key := String(k)
			if key.begins_with(pref + "::") and can_play_unit(key):
				return key
	for k in units.keys():
		var key := String(k)
		if can_play_unit(key):
			return key
	return ""


func _load_pool() -> void:
	units.clear()
	_load_units()


func _on_game_started() -> void:
	_load_pool()
	_clear_dragons()
	finished = false
	pending_delay = -1.0
	pool = []
	unit_key = ""
	unit_title = ""
	if not Global.sentence_mode:
		return
	unit_key = String(Global.sentence_unit_key).strip_edges()
	if not can_play_unit(unit_key):
		# 不偷偷换成别的单元：没有对应句库就明确结束并提示去选关。
		finished = true
		var ui_fail = get_parent()
		if ui_fail != null and ui_fail.has_method("_show_skill_toast"):
			ui_fail._show_skill_toast("该单元暂无句子关卡，请回到词库页重新选择")
		Global.finish_sentence_run(false)
		return
	var u: Dictionary = units[unit_key]
	unit_title = String(u.get("title", unit_key))
	for it in (u.get("items", []) as Array):
		if it is Dictionary and String(it.get("en", "")).strip_edges() != "":
			pool.append({"en": String(it.en), "cn": String(it.get("cn", ""))})
	if pool.is_empty():
		finished = true
		Global.finish_sentence_run(false)
		return
	total = mini(Global.SENTENCE_DRAGONS_PER_RUN, pool.size())
	next_index = 0
	spawned_count = 0
	cleared_count = 0
	Global.sentence_cleared_count = 0
	Global.sentence_victory = false
	_spawn_next()


func _clear_dragons() -> void:
	for dragon in get_tree().get_nodes_in_group("sentence_dragons"):
		if is_instance_valid(dragon):
			dragon.queue_free()
	active_dragon = null


func _spawn_next() -> void:
	if finished or not Global.is_game_active or not Global.sentence_mode:
		return
	if active_dragon != null and is_instance_valid(active_dragon):
		return
	if spawned_count >= total:
		_finish(cleared_count >= total)
		return
	_ensure_single_dragon()
	var panel := get_parent().get_node_or_null("HBoxContainer/MiddlePanel") as Control
	if panel == null:
		return
	var data: Dictionary = pool[next_index]
	current_sentence = String(data.get("en", ""))
	current_cn = String(data.get("cn", ""))
	next_index += 1
	spawned_count += 1
	var engine = get_parent().get_node_or_null("TypingEngine")
	if engine != null and engine.has_method("reset_input"):
		engine.reset_input()
	var design_w: float = panel.size.x / Global.CANVAS_SCALE
	var dragon = DragonScript.new()
	dragon.name = "SentenceMech"
	dragon.setup(current_sentence, current_cn, design_w, 186.0 * Global.CANVAS_SCALE, 338.0 * Global.CANVAS_SCALE)
	dragon.position.x = panel.size.x * 0.5
	panel.add_child(dragon)
	dragon.add_to_group("sentence_dragons")
	dragon.defeated.connect(_on_dragon_defeated)
	dragon.escaped.connect(_on_dragon_escaped)
	active_dragon = dragon
	Global.input_updated.emit("", false)
	_update_hud()


func _ensure_single_dragon() -> void:
	# 双保险：新机甲出现前清掉任何残留的同组龙，确保同一时刻只有一条。
	for dragon in get_tree().get_nodes_in_group("sentence_dragons"):
		if is_instance_valid(dragon) and dragon != active_dragon:
			dragon.queue_free()


func _update_hud() -> void:
	var ui = get_parent()
	if ui == null:
		return
	if ui.get("tier_label") != null:
		var tag := unit_title
		if tag.length() > 26:
			tag = tag.substr(0, 25) + "…"
		ui.tier_label.text = "句子机甲 · %s · %d/%d · 已击破 %d" % [tag, mini(spawned_count, total), total, cleared_count]
	if ui.get("wave_label") != null:
		ui.wave_label.text = "整句输入 · 从左到右 · 还剩 %d 台" % maxi(0, total - cleared_count)


func _on_dragon_defeated() -> void:
	if finished or not Global.sentence_mode or not Global.is_game_active:
		return
	active_dragon = null
	cleared_count += 1
	Global.sentence_cleared_count = cleared_count
	var combo_bonus: int = Global.register_word_hit()
	var gain: int = 80 + current_sentence.length() * 2 + combo_bonus
	Global.add_score(gain)
	GameFeel.on_word_hit(Global.word_combo, 1.25)
	var ui = get_parent()
	if ui != null and ui.has_method("_show_skill_toast"):
		ui._show_skill_toast("整句击破！ +%d 分" % gain)
	_update_hud()
	# 等旧机甲彻底消失后再生成下一台，保证画面中从不超过一台机甲。
	pending_delay = 0.45


func _on_dragon_escaped() -> void:
	if finished or not Global.sentence_mode or not Global.is_game_active:
		return
	active_dragon = null
	Global.break_combo()
	GameFeel.on_leak()
	Global.take_base_damage(18)
	if not Global.is_game_active:
		finished = true
		return
	var ui = get_parent()
	if ui != null and ui.has_method("_show_skill_toast"):
		ui._show_skill_toast("机甲冲到基地！基地 -18 HP")
	_update_hud()
	pending_delay = 0.35


func _on_global_game_over() -> void:
	if Global.sentence_mode:
		finished = true
		pending_delay = -1.0


func _process(delta: float) -> void:
	if finished or not Global.sentence_mode or not Global.is_game_active:
		return
	if pending_delay > 0.0:
		# 转场等待按真实时间走。成句击破会触发顿帧，转场不能因此拖长数倍。
		pending_delay -= delta / maxf(Engine.time_scale, 0.001)
		if pending_delay <= 0.0:
			pending_delay = -1.0
			_spawn_next()


func _finish(victory: bool) -> void:
	if finished:
		return
	finished = true
	Global.finish_sentence_run(victory)


func dragon_count() -> int:
	var n := 0
	for dragon in get_tree().get_nodes_in_group("sentence_dragons"):
		if is_instance_valid(dragon) and not dragon.is_queued_for_deletion():
			n += 1
	return n
