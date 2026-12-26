extends SceneTree

# 填空挑战回归：敌人显示中文 + 部分挖空的提示字母；至少保留 1 个可见字母，
# 但可见字母也要玩家自己敲（输入完整单词）；BOSS、道具、提示、模式切换都验证。
var game = null
var G = null
var WB = null
var US = null
var WM = null
var TE = null
var failures: Array[String] = []
var ticks := 0


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		US = root.get_node_or_null("/root/UpgradeSystem")
		if G == null or WB == null or US == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		# 每个测试脚本单独进程，确保默认是普通模式
		G.set_fill_blank_mode(false)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		TE = game.get_node("TypingEngine")
		WM = game.get_node("WordManager")
		return false
	if ticks < 8:
		return false
	_run_checks()
	if failures.is_empty():
		print("FILL_BLANK: PASS")
	else:
		for f in failures:
			print("FILL_BLANK: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
	return true


func _run_checks() -> void:
	US.enabled = false
	game.get_node("EnemySpawner").spawn_timer.stop()
	WM.timer_left.stop()
	WM.timer_right.stop()
	game.menu_overlay.hide()
	G.is_game_active = true
	_check_toggle_ui()
	_check_enemy_flow()
	_check_two_letter_words()
	_check_side_word_still_full()
	_check_boss_flow()
	_check_toggle_back()
	G.set_fill_blank_mode(false)


func _check_toggle_ui() -> void:
	var menu_btn: Button = game.find_child("FillModeButton", true, false)
	var pause_btn: Button = game.find_child("PauseFillModeButton", true, false)
	if menu_btn == null or pause_btn == null:
		_fail("缺少难度切换按钮")
		return
	if not menu_btn.text.contains("普通") or not pause_btn.text.contains("填空"):
		_fail("默认按钮文案异常：%s / %s" % [menu_btn.text, pause_btn.text])
	menu_btn.pressed.emit()
	if not G.fill_blank_mode:
		_fail("点难度按钮没有开启填空挑战")
	if not menu_btn.text.contains("填空") or not pause_btn.text.contains("普通"):
		_fail("开启后按钮文案未更新：%s / %s" % [menu_btn.text, pause_btn.text])
	if not game.hint_label.text.contains("填空挑战") or not game.hint_label.text.contains("保留"):
		_fail("侧栏提示未切到填空规则：" + game.hint_label.text)
	print("CHECK 填空 UI：", menu_btn.text, " / ", pause_btn.text)


func _check_enemy_flow() -> void:
	_clear_enemies()
	_clear_active_words()
	TE.reset_input()
	G.score = 0
	G.word_combo = 0
	var word := "CONCERT"
	var before_ok: int = int(WB.mastery.get(word, {}).get("ok", 0))
	var enemy = _spawn_enemy(word, "音乐会", 190.0)
	var answer: String = enemy.get_input_word()
	if answer != word:
		_fail("填空模式也要输入完整单词：期望 %s，实际 %s" % [word, answer])
		return
	var hidden_n: int = enemy.fill_hidden.size()
	if hidden_n < 1 or hidden_n >= word.length():
		_fail("CONCERT 挖空数量异常：hidden=%s（至少保留 1 个可见字母）" % str(enemy.fill_hidden))
		return
	var rebuilt := ""
	for idx in enemy.fill_hidden:
		rebuilt += word.substr(idx, 1)
	if rebuilt != enemy.fill_answer:
		_fail("fill_answer 与挖空位置不一致：%s vs %s" % [enemy.fill_answer, rebuilt])
	var parsed: String = enemy.get_node("WordLabel").get_parsed_text()
	if not parsed.contains("音乐会"):
		_fail("填空标签缺少中文释义：" + parsed)
	if parsed.contains(word):
		_fail("填空标签直接泄露了完整英文：" + parsed)
	if parsed.count("_") != hidden_n:
		_fail("空格数量不对：pattern=%s hidden=%d" % [parsed, hidden_n])
	var keys: Array = TE.expected_keys()
	if keys.is_empty() or String(keys[0]) != word.substr(0, 1):
		_fail("键盘提示应指向整词首字母 %s，实际 %s" % [word.substr(0, 1), str(keys)])
	var bad := "A" if word.substr(0, 1) != "A" else "B"
	_send_key(bad)
	if TE.current_input != "":
		_fail("敲错字母不应推进填空输入：" + TE.current_input)
	if not _alive(enemy):
		_fail("敲错字母不应击杀敌人")
	# 先敲可见的提示字母：也算输入进度，但不应直接完成整词或减少空位
	_send_key(word.substr(0, 1))
	if TE.current_input != word.substr(0, 1):
		_fail("可见的提示字母没有进入输入：" + TE.current_input)
	var parsed_mid: String = enemy.get_node("WordLabel").get_parsed_text()
	if parsed_mid.count("_") != hidden_n:
		_fail("敲入可见提示字母不应越位减少空位：" + parsed_mid)
	if parsed_mid.contains(word) or not _alive(enemy):
		_fail("只敲一个字母不应直接完成整词")
	# 退格恢复
	_send_backspace()
	if TE.current_input != "":
		_fail("退格没有清掉已填字母")
	if enemy.get_node("WordLabel").get_parsed_text().count("_") != hidden_n:
		_fail("退格后空格未恢复")
	# 逐个输入完整单词；最后一下才击杀并记录整词
	for i in range(word.length() - 1):
		_send_key(word.substr(i, 1))
	if not _alive(enemy):
		_fail("还没敲完最后一个字母就击杀了")
	_send_key(word.substr(word.length() - 1, 1))
	if _alive(enemy):
		_fail("完整单词输入完后敌人没有消灭")
	if int(G.score) <= 0 or int(G.word_combo) < 1:
		_fail("完成填空没有正常加分/连击")
	var after_ok: int = int(WB.mastery.get(word, {}).get("ok", 0))
	if after_ok <= before_ok:
		_fail("完成填空没有记录整词学习进度")
	print("CHECK 填空敌人：CONCERT -> 输入完整 %d 字母（其中 %d 个挖空，至少保留 1 个可见提示）" % [word.length(), hidden_n])


func _check_two_letter_words() -> void:
	_clear_enemies()
	_clear_active_words()
	var us = _spawn_enemy("US", "我们", 260.0)
	var so = _spawn_enemy("SO", "所以；因此", 190.0)
	WM.active_words_left.append({"id": 9100, "spawn_order": 9100, "text": "SPEED", "type": "SKILL"})
	for enemy in [us, so]:
		var preview: String = enemy.get_node("WordLabel").get_parsed_text()
		if preview.count("_") != 1:
			_fail("两字母词应保留 1 个可见字母 + 1 个空位：" + enemy.word + " -> " + preview)
		if not preview.contains(String(enemy.word).substr(0, 1)):
			_fail("两字母词未显示保留的首字母：" + enemy.word + " -> " + preview)
	if TE.expected_keys() != ["S", "U"]:
		_fail("US、SO 和 SPEED 同屏时首键应为 S、U")
	_send_key("S")
	if not _alive(us) or not _alive(so) or TE.expected_keys() != ["O", "P"]:
		_fail("S 应保留 SO 和 SPEED 两个候选，不应击杀 US")
	_send_key("O")
	if _alive(so) or not _alive(us):
		_fail("SO 应只击破‘因此’")
	_send_key("U")
	if TE.expected_keys() != ["S"] or us.get_node("WordLabel").get_parsed_text().count("_") != 1:
		_fail("U 后应只剩一个空位并提示 S")
	_send_key("S")
	if _alive(us) or not TE.current_input.is_empty() or WM.active_words_left.size() != 1:
		_fail("US 应击破‘我们’且保留侧栏技能")
	_clear_active_words()


func _check_side_word_still_full() -> void:
	_clear_enemies()
	_clear_active_words()
	TE.reset_input()
	G.active_skills["SPEED"] = false
	WM.active_words_left.append({"id": 9101, "spawn_order": 9101, "text": "SPEED", "type": "SKILL"})
	_type("SPEED")
	if not G.has_skill("SPEED"):
		_fail("填空模式下侧栏道具没有按完整单词生效")
	G.active_skills["SPEED"] = false
	_clear_active_words()


func _check_boss_flow() -> void:
	_clear_enemies()
	_clear_active_words()
	TE.reset_input()
	var boss = load("res://scenes/Enemy.tscn").instantiate()
	boss.setup("BOSS")
	boss.set_boss_words([
		{"w": "DRAGON", "cn": "龙", "s": "A dragon flies.", "tier": 2, "e": ""},
		{"w": "PLANET", "cn": "行星", "s": "A blue planet.", "tier": 2, "e": ""},
	])
	game.get_node("HBoxContainer/MiddlePanel").add_child(boss)
	boss.position = Vector2(300, 190)
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	var ans1: String = boss.get_input_word()
	var p1: String = boss.get_node("WordLabel").get_parsed_text()
	if ans1 != "DRAGON" or not p1.contains("龙") or p1.contains("DRAGON") or p1.count("_") >= "DRAGON".length():
		_fail("BOSS 第一词填空标签异常：" + p1)
		return
	_type(ans1)
	if int(boss.boss_word_index) != 1 or not _alive(boss):
		_fail("BOSS 输入完整第一词后没有推进到下一层护甲")
		return
	var ans2: String = boss.get_input_word()
	var p2: String = boss.get_node("WordLabel").get_parsed_text()
	if ans2 != "PLANET" or not p2.contains("行星") or p2.contains("PLANET") or p2.count("_") >= "PLANET".length():
		_fail("BOSS 换词后填空模式未刷新：" + p2)
		return
	_type(ans2)
	if _alive(boss):
		_fail("BOSS 最后一个词输入完整后没有击破")
	print("CHECK 填空 BOSS：DRAGON(%s) -> PLANET(%s) 完整输入逐层击破" % [ans1, ans2])


func _check_toggle_back() -> void:
	_clear_enemies()
	TE.reset_input()
	var enemy = _spawn_enemy("PLANET", "行星", 190.0)
	var menu_btn: Button = game.find_child("FillModeButton", true, false)
	menu_btn.pressed.emit()
	if G.fill_blank_mode:
		_fail("再次点击按钮没有切回普通模式")
	if enemy.get_input_word() != "PLANET":
		_fail("切回普通模式后输入目标未恢复整词")
	var parsed: String = enemy.get_node("WordLabel").get_parsed_text()
	if not parsed.contains("PLANET") or parsed.contains("_"):
		_fail("切回普通模式后标签未恢复完整英文：" + parsed)
	if not game.hint_label.text.contains("敲敌人头上的单词"):
		_fail("切回普通模式后提示未恢复：" + game.hint_label.text)


func _spawn_enemy(word: String, cn: String, y: float):
	var enemy = load("res://scenes/Enemy.tscn").instantiate()
	enemy.setup("STANDARD")
	enemy.set_word_data({"w": word, "cn": cn, "s": "Test " + word + ".", "tier": 1, "e": ""})
	game.get_node("HBoxContainer/MiddlePanel").add_child(enemy)
	enemy.position = Vector2(220, y)
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	return enemy


func _clear_enemies() -> void:
	for enemy in get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemies")
			enemy.queue_free()
	TE.reset_input()


func _clear_active_words() -> void:
	WM.active_words_left.clear()
	WM.active_words_right.clear()
	for item in get_nodes_in_group("word_items"):
		if is_instance_valid(item):
			item.remove_from_group("word_items")
			item.queue_free()


func _type(text: String) -> void:
	for i in range(text.length()):
		_send_key(text.substr(i, 1))


func _send_key(letter: String) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = OS.find_keycode_from_string(letter.to_upper())
	TE._unhandled_input(event)


func _send_backspace() -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_BACKSPACE
	TE._unhandled_input(event)


func _alive(enemy) -> bool:
	return is_instance_valid(enemy) and not bool(enemy.get("is_dying")) and not enemy.is_queued_for_deletion()


func _fail(message: String) -> void:
	failures.append(message)
