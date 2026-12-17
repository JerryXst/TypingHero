extends Node

signal word_matched(word_text, word_type)
signal char_typed(char, is_correct)

var current_input: String = ""
## 上一次广播给虚拟键盘的「下一个该按哪些键」，用来去重
var _last_key_hints: Array = []


func _ready() -> void:
	# 「敲词三选一」是在暂停状态下选卡的：暂停时也必须能收到键盘
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	_refresh_key_hints()
	if current_input == "":
		return
	# 异步击杀或技能词过期后，不要让输入框留在已经不存在的目标上。
	# 注意：锁定目标只表示「现在瞄着谁」，不是「只能打谁」——
	# 它被别的技能打掉了不必清空输入，只要场上还有能接上的词，敲到一半的字母就继续有效。
	if not _has_prefix_match(current_input):
		_clear_stale_input()
		return
	# 待确认的短词（场上同时有 PEN / PENCIL）可能已经被打掉或掉到底部了
	if Global.typing_pending_exact and not _has_exact_match(current_input):
		check_input()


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
			GameFeel.play_key()
			_try_append_key(key_string)
		elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			# 输入的词刚好等于场上的短词、同时还有以它为前缀的长词时，
			# 按空格/回车确认「就是短词」，不必继续等长词的后半截。
			if current_input != "":
				check_input(true)
		elif event.keycode == KEY_BACKSPACE:
			# 退格后重新算一次瞄准/高亮（不再因为「锁定目标没了」把整串输入清空）
			current_input = current_input.substr(0, max(current_input.length() - 1, 0))
			Global.typing_pending_exact = false
			if current_input == "":
				_set_locked_enemy(null)
			Global.input_updated.emit(current_input, false)
			Global.typing_hint_updated.emit([])
			if current_input != "":
				check_input()
			update_highlights()

func reset_input():
	current_input = ""
	Global.typing_pending_exact = false
	_set_locked_enemy(null)
	Global.input_updated.emit(current_input, false)
	Global.typing_hint_updated.emit([])
	update_highlights()


func _try_append_key(letter: String) -> void:
	var candidate := current_input + letter
	if not _has_prefix_match(candidate):
		_report_typing_error()
		char_typed.emit(letter, false)
		update_highlights()
		return
	current_input = candidate
	Global.typing_pending_exact = false
	Global.typing_hint_updated.emit([])
	check_input()
	update_highlights()


func _clear_invalid_lock_if_needed() -> void:
	var previous_lock = Global.locked_enemy
	if previous_lock != null and _get_valid_locked_enemy() == null:
		_clear_stale_input()


func _clear_stale_input() -> void:
	current_input = ""
	Global.typing_pending_exact = false
	_set_locked_enemy(null)
	Global.input_updated.emit("", false)
	Global.typing_hint_updated.emit([])
	update_highlights()


func _candidate_words() -> Array[String]:
	var candidates: Array[String] = []
	if Global.upgrade_pending:
		var sys = get_node_or_null("/root/UpgradeSystem")
		if sys != null and sys.offering:
			for id in sys.offers:
				candidates.append(String(id))
		return candidates

	# 锁定只用来画准星 + 决定逐字母点射打谁，**不能**拿它缩小候选：
	# 一缩小，孩子想打的另一个词就永远敲不进去了（BUG：敲 SHE 却被拽去匹配 STUDENT）。

	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or bool(enemy.get("is_dying")):
			continue
		var enemy_word := String(enemy.get("word"))
		if enemy_word != "":
			candidates.append(enemy_word)
	var wm = get_node_or_null("/root/MainGame/WordManager")
	if wm != null:
		for word in wm.active_words_left + wm.active_words_right:
			candidates.append(String(word.text))
	return candidates


func _has_prefix_match(prefix: String) -> bool:
	if prefix == "":
		return true
	for word in _candidate_words():
		if word.begins_with(prefix):
			return true
	return false


func _next_expected_letters() -> Array[String]:
	var letters: Array[String] = []
	if current_input == "":
		return letters
	for word in _candidate_words():
		if not word.begins_with(current_input) or word.length() <= current_input.length():
			continue
		var letter := word.substr(current_input.length(), 1)
		if not letters.has(letter):
			letters.append(letter)
	letters.sort()
	return letters


## 虚拟键盘的「下一个该按哪些键」：没输入时给场上所有候选词的首字母，
## 有输入时给能接得上的下一字母（和错键提示同一套算法）。
## 游戏没在跑（菜单 / 结算）时返回空 —— 键盘回到待机外观。
func expected_keys() -> Array[String]:
	var letters: Array[String] = []
	if not Global.is_game_active and not Global.upgrade_pending:
		return letters
	if current_input != "":
		return _next_expected_letters()
	for word in _candidate_words():
		if word.length() == 0:
			continue
		var first := word.substr(0, 1).to_upper()
		if not letters.has(first):
			letters.append(first)
	letters.sort()
	return letters


## 每帧算一次「接下来该亮哪些键」，变了才广播（键盘据此点亮键 + 弹一下）
func _refresh_key_hints() -> void:
	var keys := expected_keys()
	if keys == _last_key_hints:
		return
	_last_key_hints = keys
	Global.key_hints_changed.emit(keys)


func _report_typing_error() -> void:
	GameFeel.on_typo()
	Global.input_updated.emit(current_input, true)
	Global.typing_hint_updated.emit(_next_expected_letters())


func _reject_invalid_suffix() -> void:
	if current_input != "":
		current_input = current_input.substr(0, current_input.length() - 1)
	_report_typing_error()
	char_typed.emit("", false)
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

func check_input(force_commit: bool = false) -> void:
	# 兼容测试和其它调用方直接更新 current_input 的入口；误加的末字母只丢掉这一位。
	if current_input != "" and not _has_prefix_match(current_input):
		_reject_invalid_suffix()
		return
	# 弹强化卡时：键盘只用来选卡，不去碰场上的敌人
	if Global.upgrade_pending:
		_handle_upgrade_input()
		return
	if current_input == "":
		_set_locked_enemy(null)
		Global.typing_pending_exact = false
		Global.typing_hint_updated.emit([])
		return

	# 把场上所有「以当前输入为前缀」的词一起收进来：敌人身上的 + 左右两列的技能/武器词。
	# 关键：不按「已经锁定了谁」缩小范围。一缩小，孩子想打的另一个词就敲不进去，
	# 会被强行拽去打离基地最近的那只（还会出现「敲了 SHE，死的却是 STUDENT」）。
	var matched_enemies: Array = []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or bool(enemy.get("is_dying")):
			continue
		var enemy_word := String(enemy.get("word"))
		if enemy_word != "" and enemy_word.begins_with(current_input):
			matched_enemies.append(enemy)

	var wm = get_node_or_null("/root/MainGame/WordManager")
	var matched_side: Array = []
	if wm != null:
		for word in wm.active_words_left + wm.active_words_right:
			if String(word.text).begins_with(current_input):
				matched_side.append(word)

	if matched_enemies.is_empty() and matched_side.is_empty():
		# 候选可能在检查期间消失；仍然只撤掉刚加入的末字母。
		_reject_invalid_suffix()
		return

	var has_exact := false
	var has_longer := false
	for enemy in matched_enemies:
		var word_text := String(enemy.get("word"))
		if word_text == current_input:
			has_exact = true
		elif word_text.length() > current_input.length():
			has_longer = true
	for word in matched_side:
		var side_text := String(word.text)
		if side_text == current_input:
			has_exact = true
		elif side_text.length() > current_input.length():
			has_longer = true

	# 1) 「连击斩杀」：这一批候选全都只差最后一个字母时，直接收掉
	if not has_exact:
		var quick = _quick_kill_target(matched_enemies, has_longer)
		if quick != null:
			_kill_enemy(quick)
			return

	# 2) 正好敲完一个词
	if has_exact:
		# 但它同时还是场上某个长词的前缀（PEN / PENCIL 在同一个单元里）：
		# 先别急——继续敲字母就是长词，按空格/回车就确认是短词。
		if has_longer and not force_commit:
			Global.typing_pending_exact = true
			_set_locked_enemy(_most_urgent_exact_enemy(matched_enemies))
			Global.input_updated.emit(current_input, false)
			Global.typing_hint_updated.emit([])
			return
		Global.typing_pending_exact = false
		var victim = _most_urgent_exact_enemy(matched_enemies)
		if victim != null:
			_kill_enemy(victim)
			return
		var full_match := _exact_side_word(matched_side)
		if not full_match.is_empty():
			_activate_side_word(full_match)
			return
		return

	# 3) 只是前缀：把准星和逐字母点射给「最该先解决」的那只，其余候选照样认
	Global.typing_pending_exact = false
	var target = _most_urgent_enemy(matched_enemies)
	_set_locked_enemy(target)
	Global.input_updated.emit(current_input, false)
	Global.typing_hint_updated.emit([])
	char_typed.emit(current_input, true)
	if target != null:
		Global.typing_target_hit.emit(target)


## 场上是否已经有词正好等于这段输入（用来判断「待确认短词」还有没有必要等）
func _has_exact_match(prefix: String) -> bool:
	if prefix == "":
		return false
	for word in _candidate_words():
		if word == prefix:
			return true
	return false


## 敲完的那个词是哪只敌人：多只同词时先打最靠近基地的那只
func _most_urgent_exact_enemy(enemies: Array):
	var hits: Array = []
	for enemy in enemies:
		if String(enemy.get("word")) == current_input:
			hits.append(enemy)
	return _most_urgent_enemy(hits)


func _exact_side_word(side: Array) -> Dictionary:
	var hits: Array = []
	for word in side:
		if String(word.text) == current_input:
			hits.append(word)
	if hits.is_empty():
		return {}
	return _choose_priority_match(hits)


## 打掉一只敌人：先让炮台朝它补一发光束，再结算（顺序不能反，反了目标就没了）
func _kill_enemy(enemy) -> void:
	Global.typing_pending_exact = false
	current_input = ""
	_set_locked_enemy(null)
	Global.input_updated.emit(current_input, false)
	Global.typing_hint_updated.emit([])
	update_highlights()
	Global.typing_target_hit.emit(enemy)
	if enemy != null and enemy.has_method("typed_kill"):
		enemy.typed_kill()


## 敲完左/右两列的道具词：技能立刻生效 / 换武器
func _activate_side_word(word: Dictionary) -> void:
	Global.typing_pending_exact = false
	current_input = ""
	_set_locked_enemy(null)
	var wm = get_node_or_null("/root/MainGame/WordManager")
	if wm != null:
		wm.remove_word_by_id(word.id)
	Global.input_updated.emit(current_input, false)
	Global.typing_hint_updated.emit([])
	word_matched.emit(word.text, word.type)
	if word.type == "WEAPON":
		Global.set_weapon(word.text)
	elif word.type == "SKILL":
		Global.activate_skill(word.text)
	update_highlights()


## 「连击斩杀」的目标：连击够高时，长单词少敲最后一个字母也算打对。
## 要求这批候选里没有更长的词（has_longer 为 false），否则会把还能继续敲的长词误杀。
func _quick_kill_target(enemies: Array, has_longer: bool):
	if has_longer or current_input == "" or enemies.is_empty():
		return null
	var best = null
	for enemy in enemies:
		if not _quick_kill_match(String(enemy.get("word")), current_input):
			return null
		if best == null or enemy.global_position.y > best.global_position.y:
			best = enemy
	return best


## 「敲词三选一」的输入处理：把卡片上的短词敲出来即选中
func _handle_upgrade_input() -> void:
	var sys = get_node_or_null("/root/UpgradeSystem")
	if sys == null or not sys.offering:
		Global.input_updated.emit("", false)
		Global.typing_hint_updated.emit([])
		return
	if current_input == "":
		Global.input_updated.emit("", false)
		Global.typing_hint_updated.emit([])
		return
	for id in sys.offers:
		if String(id) == current_input:
			var picked := String(id)
			current_input = ""
			Global.input_updated.emit("", false)
			Global.typing_hint_updated.emit([])
			if sys.choose(picked):
				GameFeel.on_word_hit(1, 1.0)
			return
	for id in sys.offers:
		if String(id).begins_with(current_input):
			Global.input_updated.emit(current_input, false)
			Global.typing_hint_updated.emit([])
			return
	# 正常键盘事件会在加入前校验候选；这里保留兼容调用方的纠错语义。
	_reject_invalid_suffix()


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
