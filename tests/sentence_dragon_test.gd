extends SceneTree

# 句子机甲关卡回归：
#  主菜单入口 -> 场上只有一台机甲（无普通怪/无侧栏词）-> 整句输入（含空格、逗号、句号）
#  -> 错键不推进、退格可改、整句完成才消除整台机甲 -> 下一台出现 -> 5 台通关。
var game
var G
var TE
var failures := PackedStringArray()
var data_rows: Array = []
var row_index := 0

func _initialize():
	_run.call_deferred()

func _wait(n: int):
	for i in n: await process_frame

func _dragon():
	var list = get_nodes_in_group("sentence_dragons")
	for d in list:
		if is_instance_valid(d) and not d.is_queued_for_deletion():
			return d
	return null

func _dragon_count() -> int:
	var n := 0
	for d in get_nodes_in_group("sentence_dragons"):
		if is_instance_valid(d) and not d.is_queued_for_deletion(): n += 1
	return n

func _send_char(ch: String):
	var ev := InputEventKey.new()
	ev.pressed = true
	match ch:
		" ": ev.keycode = KEY_SPACE
		".": ev.keycode = KEY_PERIOD
		",": ev.keycode = KEY_COMMA
		"?": ev.keycode = KEY_QUESTION
		"!": ev.keycode = KEY_EXCLAM
		"'": ev.keycode = KEY_APOSTROPHE
		"-": ev.keycode = KEY_MINUS
		_: ev.keycode = OS.find_keycode_from_string(ch.to_upper())
	TE._unhandled_input(ev)

func _send_backspace():
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_BACKSPACE
	TE._unhandled_input(ev)

func _type_sentence(text: String, stop_before_last := false):
	var end := text.length() - 1 if stop_before_last else text.length()
	for i in range(end):
		_send_char(text.substr(i, 1))

func _run():
	await _wait(5)
	root.size = Vector2i(1152, 648)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/sentence_dragons.json"))
	var units: Dictionary = parsed.get("units", {})
	game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	await _wait(10)
	G = root.get_node("Global")
	TE = game.get_node("TypingEngine")
	root.get_node("UpgradeSystem").enabled = false
	var wb = root.get_node("WordBank")
	var prog: Dictionary = wb.lesson_progress()
	var current_key := "%s::%s" % [String(prog.get("book_id", "")), String(prog.get("unit_id", ""))]
	if not units.has(current_key):
		failures.append("当前教材单元没有对应句库：" + current_key)
		_finish()
		return
	var unit_data: Dictionary = units[current_key]
	data_rows = unit_data.get("items", [])
	if data_rows.size() < G.SENTENCE_DRAGONS_PER_RUN:
		failures.append("当前单元句子不足 %d 句" % G.SENTENCE_DRAGONS_PER_RUN)
		_finish()
		return
	var menu_btn: Button = game.find_child("SentenceDragonButton", true, false)
	if menu_btn == null:
		failures.append("主菜单缺少句子机甲关卡入口")
		_finish()
		return
	menu_btn.pressed.emit()
	await _wait(6)
	if not G.sentence_mode or not G.is_game_active:
		failures.append("点击入口后没有进入句子机甲关卡")
		_finish()
		return
	if game.menu_overlay.visible:
		failures.append("进入句子关卡后主菜单没有隐藏")
	if not game.get_node("EnemySpawner").spawn_timer.is_stopped():
		failures.append("句子模式中普通刷怪计时器未停止")
	if _dragon_count() != 1:
		failures.append("开局应只有 1 台机甲，实际 %d" % _dragon_count())
	# 验证第一句与肩甲词牌布局：从左到右就是完整句子
	var dragon = _dragon()
	var first_en := String(data_rows[0].get("en", ""))
	if dragon == null or String(dragon.sentence) != first_en:
		failures.append("第一台机甲没有使用 data/sentence_dragons.json 的第一句")
		_finish()
		return
	var rebuilt := PackedStringArray()
	for wl in dragon.word_layouts: rebuilt.append(String(wl.text))
	if " ".join(rebuilt) != first_en:
		failures.append("肩甲词牌没有组成完整句子：" + " ".join(rebuilt))
	if (dragon.word_layouts as Array).size() < 2:
		failures.append("肩甲词牌数量异常")
	else:
		var first_x: float = float(dragon.word_layouts[0].x)
		var last_x: float = float(dragon.word_layouts[dragon.word_layouts.size() - 1].x)
		if not (first_x < last_x):
			failures.append("肩甲句子没有按从左到右从左到右排列")
		# 词牌不重叠：每块词牌宽度按实际字形宽度计算，词与词之间保留安全间距
		for wi in range((dragon.word_layouts as Array).size()):
			var lay = dragon.word_layouts[wi]
			if float(lay.w) <= 0.0:
				failures.append("词牌宽度为 0：" + String(lay.text))
			if wi + 1 < (dragon.word_layouts as Array).size():
				var nxt = dragon.word_layouts[wi + 1]
				var gap_px: float = float(nxt.x) - (float(lay.x) + float(lay.w))
				if gap_px < 12.0:
					failures.append("词牌「%s」与「%s」间距不足/会遮挡（%.1f px）" % [lay.text, nxt.text, gap_px])
	if not String(game.hint_label.text).contains("句子机甲"):
		failures.append("句子模式左侧提示未切换：" + game.hint_label.text)
	if not String(game.tier_label.text).contains(String(unit_data.get("title", ""))):
		failures.append("句子模式 HUD 没有显示教材单元：" + game.tier_label.text)
	# 等待一段时间：普通怪物和侧栏词都不能出现，始终只有一台机甲
	var max_dragons := 0
	for i in 45:
		await process_frame
		max_dragons = maxi(max_dragons, _dragon_count())
		if get_nodes_in_group("enemies").size() > 0:
			failures.append("句子模式混入了普通怪物")
			break
		if get_nodes_in_group("word_items").size() > 0:
			failures.append("句子模式混入了侧栏道具/武器词")
			break
	if max_dragons != 1:
		failures.append("等待期间场上龙数量应始终为 1，实际最大 %d" % max_dragons)

	# 错键不推进；空格/逗号/句号按真实按键输入
	_send_char("X" if first_en.substr(0, 1) != "X" else "Z")
	if TE.current_input != "" or dragon.typed_prefix != "":
		failures.append("错键推进了句子输入：" + TE.current_input)
	if bool(dragon.solved):
		failures.append("错键不应消除机甲")
	_send_char(first_en.substr(0, 1))
	_send_char(first_en.substr(1, 1))
	if TE.current_input != first_en.substr(0, 2).to_upper():
		failures.append("正确字符没有推进句子输入：" + TE.current_input)
	if not String(game.input_label.text).contains("下一字符"):
		failures.append("输入回显没有显示下一字符提示：" + game.input_label.text)
	# 退格恢复
	_send_backspace()
	if TE.current_input != first_en.substr(0, 1).to_upper() or dragon.typed_prefix != TE.current_input:
		failures.append("退格没有回退句子和肩甲高亮")
	_send_char(first_en.substr(1, 1))
	# 敲完但差最后一个字符：整台机甲必须仍在
	_type_sentence(first_en.substr(2), true)
	await process_frame
	if bool(dragon.solved) or _dragon_count() != 1:
		failures.append("还差最后一个字符就消除了整台机甲")
	# 补上最后一个字符（句号）：整台机甲才消除
	_send_char(first_en.substr(first_en.length() - 1, 1))
	if not bool(dragon.solved):
		failures.append("整句输入完成后机甲没有进入击破状态")
	if TE.current_input != "":
		failures.append("整句完成后输入没有清空")
	# 过渡期间最多只能有一台机甲，随后第二台机甲出现
	var max_seen := _dragon_count()
	# 击破淡出 0.6 秒 + 下一台机甲间隔 0.45 秒，按真实秒等待。
	# 固定帧数在高帧率 headless 环境下可能短于这段动画。
	await create_timer(1.2, true, false, true).timeout
	max_seen = maxi(max_seen, _dragon_count())
	var next_dragon = _dragon()
	if next_dragon == dragon:
		next_dragon = null
	if max_seen > 1:
		failures.append("切龙期间场上同时出现了 %d 台机甲" % max_seen)
	if next_dragon == null:
		failures.append("整句击破后没有生成下一台句子机甲")
		_finish()
		return
	if String(next_dragon.sentence) != String(data_rows[1].get("en", "")):
		failures.append("第二台机甲句子不是预期的下一句")
	# 第二句含逗号也测试完整输入
	var second_en := String(next_dragon.sentence).to_lower()
	var lower_sentence := String(next_dragon.sentence)
	# 逐字输入第二句（大小写按键等效，逗号/空格照常）
	for ch in lower_sentence:
		_send_char(ch)
	await process_frame
	if not bool(next_dragon.solved):
		failures.append("含逗号的第二句没有完整匹配并击破")
	# 等第三条出现后，用正常输入跑完剩余 3 条
	for expect in range(2, mini(G.SENTENCE_DRAGONS_PER_RUN, data_rows.size())):
		await create_timer(1.2, true, false, true).timeout
		var d3 = _dragon()
		if d3 == next_dragon:
			d3 = null
		if d3 == null:
			failures.append("第 %d 台机甲没有出现" % (expect + 1))
			_finish()
			return
		if _dragon_count() != 1:
			failures.append("第 %d 台机甲时场上数量异常：%d" % [expect + 1, _dragon_count()])
			break
		var expected := String(data_rows[expect].get("en", ""))
		if String(d3.sentence) != expected:
			failures.append("第 %d 台机甲句子不对：%s" % [expect + 1, d3.sentence])
		_type_sentence(expected)
		await process_frame
		if not bool(d3.solved):
			failures.append("第 %d 台机甲整句输入后没有击破" % (expect + 1))
		next_dragon = d3
	# 全部击破后进入通关结算
	await create_timer(1.2, true, false, true).timeout
	if not bool(G.sentence_victory):
		failures.append("五台机甲全部击破后没有判定通关")
	if G.is_game_active:
		failures.append("通关后游戏仍在运行")
	if not game.game_over_panel.visible:
		failures.append("通关后没有显示结算面板")
	var over_text: String = game.game_over_panel.get_node("Label").text
	if not over_text.contains("通关"):
		failures.append("句子关卡结算文字没有写明通关：" + over_text)
	if _dragon_count() != 0:
		failures.append("通关后场上仍有残留机甲")
	print("CHECK 句子机甲：肩甲=%d 词牌 / 通关=%s / 结算=%s" % [
		dragon_find_words(first_en), str(G.sentence_victory), over_text.replace("\n", " | ")])
	if failures.is_empty():
		print("SENTENCE_DRAGON: PASS")
	else:
		for f in failures: print("SENTENCE_DRAGON: FAIL - ", f)
	_finish()

func dragon_find_words(text: String) -> int:
	return text.split(" ", false).size()

func _finish():
	if not failures.is_empty():
		for f in failures: print("SENTENCE_DRAGON: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
