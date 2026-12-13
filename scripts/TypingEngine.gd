extends Node

signal word_matched(word_text, word_type)
signal char_typed(char, is_correct)

var current_input: String = ""


func _ready() -> void:
	# 「敲词三选一」是在暂停状态下选卡的：暂停时也必须能收到键盘
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			# 弹强化卡时 ESC 不能把游戏从暂停里放出来
			if Global.upgrade_pending:
				return
			if Global.is_game_active:
				Global.set_paused(not get_tree().paused)
			return
		if not Global.is_game_active:
			return
		if get_tree().paused and not Global.upgrade_pending:
			return
		var key_string = OS.get_keycode_string(event.keycode).to_upper()
		if key_string.length() == 1 and key_string >= "A" and key_string <= "Z":
			current_input += key_string
			GameFeel.play_key()
			check_input()
			update_highlights()
		elif event.keycode == KEY_BACKSPACE:
			current_input = current_input.substr(0, max(current_input.length() - 1, 0))
			if current_input == "":
				_set_locked_enemy(null)
			Global.input_updated.emit(current_input, false)
			update_highlights()

func reset_input():
	current_input = ""
	_set_locked_enemy(null)
	Global.input_updated.emit(current_input, false)
	update_highlights()

func _get_valid_locked_enemy():
	var locked = Global.locked_enemy
	if is_instance_valid(locked) and not bool(locked.get("is_dying")):
		return locked
	if locked != null:
		Global.locked_enemy = null
	return null

func _set_locked_enemy(enemy) -> void:
	if Global.locked_enemy == enemy:
		return
	Global.locked_enemy = enemy
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e.has_method("set_locked"):
			e.set_locked(e == enemy)

func update_highlights():
	var main_game = get_node_or_null("/root/MainGame")
	if not main_game:
		return
	var locked = _get_valid_locked_enemy()
	for item in get_tree().get_nodes_in_group("word_items"):
		if item.has_method("highlight"):
			item.highlight(current_input)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			if enemy.has_method("set_locked"):
				enemy.set_locked(enemy == locked)
			if enemy.has_method("highlight"):
				enemy.highlight(current_input)

func check_input():
	# 弹强化卡时：键盘只用来选卡，不去碰场上的敌人
	if Global.upgrade_pending:
		_handle_upgrade_input()
		return
	if current_input == "":
		_set_locked_enemy(null)
		return

	# 1a) 如果已经锁定了某只敌人，优先沿该目标继续匹配
	var locked = _get_valid_locked_enemy()
	if locked != null:
		var locked_word := String(locked.get("word"))
		if locked_word == current_input or _quick_kill_match(locked_word, current_input):
			Global.typing_target_hit.emit(locked)
			current_input = ""
			_set_locked_enemy(null)
			Global.input_updated.emit(current_input, false)
			update_highlights()
			if locked.has_method("typed_kill"):
				locked.typed_kill()
			return
		elif locked_word.begins_with(current_input):
			Global.input_updated.emit(current_input, false)
			char_typed.emit(current_input, true)
			Global.typing_target_hit.emit(locked)
			return
		else:
			# 输入偏离了当前锁定目标，解除锁定以便尝试匹配其他敌人或技能/武器词
			_set_locked_enemy(null)

	# 1b) 未锁定时，在敌人中按首字母/前缀锁定最靠近基地的那只
	var full_hits: Array = []
	var partial_hits: Array = []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or bool(enemy.get("is_dying")):
			continue
		var enemy_word := String(enemy.get("word"))
		if enemy_word == "":
			continue
		if enemy_word == current_input:
			full_hits.append(enemy)
		elif enemy_word.begins_with(current_input):
			partial_hits.append(enemy)
	if not full_hits.is_empty():
		var victim = _most_urgent_enemy(full_hits)
		Global.typing_target_hit.emit(victim)
		current_input = ""
		_set_locked_enemy(null)
		Global.input_updated.emit(current_input, false)
		update_highlights()
		if victim != null and victim.has_method("typed_kill"):
			victim.typed_kill()
		return

	# 2) 左右两列的技能 / 武器单词
	var wm = get_node_or_null("/root/MainGame/WordManager")
	var partial_matches = []
	var full_matches = []
	if wm:
		var all_words = wm.active_words_left + wm.active_words_right
		for word in all_words:
			if word.text.begins_with(current_input):
				partial_matches.append(word)
				if word.text == current_input:
					full_matches.append(word)
		if not full_matches.is_empty():
			var full_match = _choose_priority_match(full_matches)
			current_input = ""
			_set_locked_enemy(null)
			wm.remove_word_by_id(full_match.id)
			Global.input_updated.emit(current_input, false)
			word_matched.emit(full_match.text, full_match.type)
			if full_match.type == "WEAPON":
				Global.set_weapon(full_match.text)
			elif full_match.type == "SKILL":
				Global.activate_skill(full_match.text)
			update_highlights()
			return

	if not partial_hits.is_empty():
		var target = _most_urgent_enemy(partial_hits)
		_set_locked_enemy(target)
		Global.input_updated.emit(current_input, false)
		char_typed.emit(current_input, true)
		Global.typing_target_hit.emit(target)
		return

	if not partial_matches.is_empty():
		Global.input_updated.emit(current_input, false)
		char_typed.emit(current_input, true)
		return

	# 3) 一个都对不上：算打错，清空
	current_input = ""
	_set_locked_enemy(null)
	GameFeel.on_typo()
	Global.input_updated.emit(current_input, true)
	char_typed.emit(current_input, false)
	update_highlights()

## 「敲词三选一」的输入处理：把卡片上的短词敲出来即选中
func _handle_upgrade_input() -> void:
	var sys = get_node_or_null("/root/UpgradeSystem")
	if sys == null or not sys.offering:
		Global.input_updated.emit("", false)
		return
	if current_input == "":
		Global.input_updated.emit("", false)
		return
	for id in sys.offers:
		if String(id) == current_input:
			var picked := String(id)
			current_input = ""
			Global.input_updated.emit("", false)
			if sys.choose(picked):
				GameFeel.on_word_hit(1, 1.0)
			return
	for id in sys.offers:
		if String(id).begins_with(current_input):
			Global.input_updated.emit(current_input, false)
			return
	# 敲错不算惩罚（对小朋友），只清掉重敲
	current_input = ""
	GameFeel.on_typo()
	Global.input_updated.emit("", true)


## 「连击斩杀」：连击够高时，5 个字母以上的长单词少敲最后一个字母也算打对
func _quick_kill_match(word: String, input: String) -> bool:
	if input == "" or word == "":
		return false
	# 四字母词本来就很短，再省掉一个字母会显得像输入错误也能击杀。
	if word.length() < 5:
		return false
	if not Global.quick_kill_ready(word.length()):
		return false
	if input.length() != word.length() - 1:
		return false
	return word.begins_with(input)


## 同时多只敌人的词都一样时，先打最靠近基地的那只
func _most_urgent_enemy(enemies: Array):
	var chosen = null
	for enemy in enemies:
		if chosen == null or enemy.global_position.y > chosen.global_position.y:
			chosen = enemy
	return chosen

func _choose_priority_match(matches: Array) -> Dictionary:
	var chosen = matches[0]
	for candidate in matches:
		if candidate.get("spawn_order", 0) < chosen.get("spawn_order", 0):
			chosen = candidate
	return chosen
