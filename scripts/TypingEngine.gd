extends Node

signal word_matched(word_text, word_type)
signal char_typed(char, is_correct)

var current_input: String = ""

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if Global.is_game_active:
				Global.set_paused(not get_tree().paused)
			return
		if not Global.is_game_active or get_tree().paused:
			return
		var key_string = OS.get_keycode_string(event.keycode).to_upper()
		if key_string.length() == 1 and key_string >= "A" and key_string <= "Z":
			current_input += key_string
			GameFeel.play_key()
			check_input()
			update_highlights()
		elif event.keycode == KEY_BACKSPACE:
			current_input = current_input.substr(0, max(current_input.length() - 1, 0))
			Global.input_updated.emit(current_input, false)
			update_highlights()

func reset_input():
	current_input = ""
	Global.input_updated.emit(current_input, false)
	update_highlights()

func update_highlights():
	var main_game = get_node_or_null("/root/MainGame")
	if not main_game:
		return
	for item in get_tree().get_nodes_in_group("word_items"):
		if item.has_method("highlight"):
			item.highlight(current_input)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.has_method("highlight"):
			enemy.highlight(current_input)

func check_input():
	if current_input == "":
		return

	# 1) 敌人头顶的单词优先：整词打对就把这只敌人打掉（学单词的主玩法）
	var full_hits: Array = []
	var enemy_partial := false
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or bool(enemy.get("is_dying")):
			continue
		var enemy_word := String(enemy.get("word"))
		if enemy_word == "":
			continue
		if enemy_word == current_input:
			full_hits.append(enemy)
		elif enemy_word.begins_with(current_input):
			enemy_partial = true
	if not full_hits.is_empty():
		var victim = _most_urgent_enemy(full_hits)
		current_input = ""
		Global.input_updated.emit(current_input, false)
		update_highlights()
		if victim != null and victim.has_method("typed_kill"):
			victim.typed_kill()
		return

	# 2) 左右两列的技能 / 武器单词
	var wm = get_node_or_null("/root/MainGame/WordManager")
	if wm:
		var all_words = wm.active_words_left + wm.active_words_right
		var partial_matches = []
		var full_matches = []
		for word in all_words:
			if word.text.begins_with(current_input):
				partial_matches.append(word)
				if word.text == current_input:
					full_matches.append(word)
		if not full_matches.is_empty():
			var full_match = _choose_priority_match(full_matches)
			current_input = ""
			wm.remove_word_by_id(full_match.id)
			Global.input_updated.emit(current_input, false)
			word_matched.emit(full_match.text, full_match.type)
			if full_match.type == "WEAPON":
				Global.set_weapon(full_match.text)
			elif full_match.type == "SKILL":
				Global.activate_skill(full_match.text)
			update_highlights()
			return
		if not partial_matches.is_empty() or enemy_partial:
			Global.input_updated.emit(current_input, false)
			char_typed.emit(current_input, true)
			return

	# 3) 一个都对不上：算打错，清空
	current_input = ""
	GameFeel.on_typo()
	Global.input_updated.emit(current_input, true)
	char_typed.emit(current_input, false)
	update_highlights()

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
