extends SceneTree

# 虚拟键盘 + 指法提示回归测试：
#  - 左栏底部出现 26 键的虚拟键盘，home row（ASDFJKL）单独标出来，F/J 有凸起圆点
#  - 每个键按手指着色：8 根手指 8 种颜色，左手暖色（红 > 蓝）/ 右手冷色（蓝 > 红）
#  - 高亮跟着「下一个该按的键」走：开局 = 候选词首字母，敲一位后 = 下一字母
#  - 敲键时对应格子真的闪（对 = 白，错 = 红），且错键不清空进度
#  - 游戏没在跑（菜单 / 结算）时高亮清空、键盘隐藏

const HOME_ROW_EXPECTED := ["A", "D", "F", "J", "K", "L", "S"]

var game = null
var G = null
var WB = null
var engine = null
var keyboard = null
var ticks := 0
var phase := "boot"
var failures: Array[String] = []
var _word := ""
var _first := ""
var _target = null
var _wrong_key := ""
var _to_type: Array = []
var step_ticks := 0
var _flash_alpha_after_ok := 0.0
var _flash_color_after_ok := Color(0, 0, 0, 0)


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		# 这个测试不测强化卡：关掉，免得清空波次时把整个测试暂停住
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay != null:
			overlay.hide()
		game._set_battlefield_chrome_visible(true)
		engine = game.get_node_or_null("TypingEngine")
		# 键盘现在挂在全屏悬浮层 KeyboardLayer 里（可拖动），按名字找更稳
		keyboard = game.find_child("VirtualKeyboard", true, false)
		print("TEST: booted, engine=", engine != null, " keyboard=", keyboard != null)
		return false

	match phase:
		"boot":
			if ticks >= 5:
				_check_keyboard_shape()
				phase = "wait_enemy"
				ticks = 0
		"wait_enemy":
			if ticks > 900:
				failures.append("900 帧内没等到可用于高亮的候选词")
				phase = "report"
				return false
			if ticks < 25:
				return false
			if engine.expected_keys().is_empty():
				return false
			# 广播在 TypingEngine._process 里，给两帧让它和键盘对齐
			phase = "settle_idle"
			step_ticks = 0
		"settle_idle":
			step_ticks += 1
			if step_ticks < 3:
				return false
			if engine.expected_keys().is_empty():
				step_ticks = 0
				phase = "wait_enemy"
				return false
			_check_idle_highlight()
			# 选一只活着、不在最底部（打字期间不会先漏掉）的带词敌人
			for e in get_nodes_in_group("enemies"):
				if not is_instance_valid(e) or bool(e.get("is_dying")):
					continue
				var w := String(e.get("word"))
				if w.length() < 2:
					continue
				if float(e.global_position.y) > 320.0:
					continue
				if _target == null or float(e.global_position.y) < float(_target.global_position.y):
					_target = e
			if _target == null:
				return false
			_word = String(_target.get("word"))
			_first = _word.substr(0, 1)
			_send_key(_first)
			step_ticks = 0
			phase = "after_first"
		"after_first":
			step_ticks += 1
			if step_ticks < 2:
				return false
			_check_after_first()
			phase = "wrong_key"
		"wrong_key":
			if _wrong_key == "":
				for cand in ["Q", "X", "Z", "J", "V"]:
					if not engine.expected_keys().has(cand):
						_wrong_key = cand
						break
				if _wrong_key == "":
					_wrong_key = "Q"
				_send_key(_wrong_key)
				step_ticks = 0
				return false
			step_ticks += 1
			if step_ticks < 2:
				return false
			_check_wrong_key()
			_to_type.clear()
			for i in range(1, _word.length()):
				_to_type.append(_word[i])
			phase = "type_rest"
			step_ticks = 0
		"type_rest":
			if not _to_type.is_empty():
				if step_ticks % 2 == 0:
					_send_key(String(_to_type.pop_front()))
				step_ticks += 1
				if _to_type.is_empty():
					step_ticks = 0
				return false
			step_ticks += 1
			if step_ticks < 10:
				return false
			_check_word_killed()
			phase = "game_over"
			step_ticks = 0
		"game_over":
			step_ticks += 1
			if step_ticks == 1:
				G.is_game_active = false
				game._set_battlefield_chrome_visible(false)
				return false
			if step_ticks < 6:
				return false
			_check_cleared()
			phase = "report"
		"report":
			_report()
			quit()
	return false


func _send_key(ch: String) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = OS.find_keycode_from_string(ch)
	ev.unicode = ch.unicode_at(0)
	Input.parse_input_event(ev)


func _check_keyboard_shape() -> void:
	if keyboard == null:
		failures.append("场景里没有虚拟键盘节点 VirtualKeyboard")
		return
	if keyboard.key_count() != 26:
		failures.append("虚拟键盘应该有 26 个字母键，实际 %d" % keyboard.key_count())
	var homes: Array = keyboard.home_row_keys()
	if homes != HOME_ROW_EXPECTED:
		failures.append("home row 应该是 %s，实际 %s" % [str(HOME_ROW_EXPECTED), str(homes)])
	var fp: Dictionary = keyboard.fingerprint()
	if fp.size() != 26:
		failures.append("指法表应该覆盖 26 个字母，实际 %d" % fp.size())
	var fingers := {}
	var colors := {}
	for ch in fp.keys():
		var f := String(fp[ch])
		if f == "":
			failures.append("键 %s 没有对应手指" % ch)
			continue
		fingers[f] = true
		colors[keyboard.key_color(String(ch)).to_html(false)] = true
		var c: Color = keyboard.key_color(String(ch))
		if f.begins_with("L") and not (c.r > c.b):
			failures.append("左手键 %s 的颜色不是暖色（红应大于蓝）" % ch)
		if f.begins_with("R") and not (c.b > c.r):
			failures.append("右手键 %s 的颜色不是冷色（蓝应大于红）" % ch)
	if fingers.size() != 8:
		failures.append("应该用满 8 根手指，实际 %d 种手指" % fingers.size())
	if colors.size() != 8:
		failures.append("8 根手指应有 8 种不同颜色，实际 %d 种" % colors.size())
	# F/J 是 home row 的定位键（真键盘上有凸起）
	if String(fp.get("F", "")) != "L4" or String(fp.get("J", "")) != "R4":
		failures.append("F 应是左食指、J 应是右食指，实际 %s / %s" % [String(fp.get("F", "")), String(fp.get("J", ""))])
	if not keyboard.visible:
		failures.append("开局后虚拟键盘应该显示在左栏底部")
	print("CHECK 键盘: 26 键 / home row=%s / 手指=%d / 颜色=%d" % [str(homes), fingers.size(), colors.size()])


func _check_idle_highlight() -> void:
	var expected: Array = engine.expected_keys()
	var lit: Array = keyboard.highlighted()
	if lit != _sorted(expected):
		failures.append("开局高亮应是候选词首字母 %s，实际 %s" % [str(_sorted(expected)), str(lit)])
	if not keyboard.title_text().begins_with("下一个要按"):
		failures.append("有候选词时键盘标题应提示下一个键，实际「%s」" % keyboard.title_text())
	for l in expected:
		if not keyboard.is_lit(String(l)):
			failures.append("候选首字母 %s 没有被点亮" % l)
	# 没在候选里的键不该亮（找一个确定不在的字母）
	for cand in ["Q", "Z", "X", "J"]:
		if not expected.has(cand) and keyboard.is_lit(cand):
			failures.append("不该亮的键 %s 被点亮了" % cand)
			break
	print("CHECK 开局高亮: expected=%s keyboard=%s" % [str(_sorted(expected)), str(lit)])


func _check_after_first() -> void:
	var expected: Array = engine.expected_keys()
	if String(engine.current_input) != _first:
		failures.append("敲了首字母 %s 后输入框是「%s」" % [_first, String(engine.current_input)])
	var next_letter := _word.substr(1, 1)
	if not expected.has(next_letter):
		failures.append("敲了 %s 后下一个该按的键应包含 %s，实际 %s" % [_first, next_letter, str(expected)])
	if keyboard.highlighted() != _sorted(expected):
		failures.append("敲一位后键盘高亮没跟上：应为 %s，实际 %s" % [str(_sorted(expected)), str(keyboard.highlighted())])
	if not keyboard.title_text().contains(_sorted(expected)[0] if not expected.is_empty() else "#"):
		failures.append("键盘标题没显示下一个键：「%s」" % keyboard.title_text())
	_flash_alpha_after_ok = keyboard.flash_alpha(_first)
	_flash_color_after_ok = keyboard.flash_color(_first)
	if _flash_alpha_after_ok <= 0.02:
		failures.append("敲对键后 %s 那格没有闪光（alpha=%.3f）" % [_first, _flash_alpha_after_ok])
	if _flash_color_after_ok.r < 0.9 or _flash_color_after_ok.g < 0.9:
		failures.append("敲对键的闪光应该是白色，实际 %s" % str(_flash_color_after_ok))
	print("CHECK 敲首字母 %s: 下一步=%s 白闪 alpha=%.2f" % [_first, str(keyboard.highlighted()), _flash_alpha_after_ok])


func _check_wrong_key() -> void:
	var c: Color = keyboard.flash_color(_wrong_key)
	if c.r < 0.9 or c.g > 0.5:
		failures.append("敲错键 %s 应该红闪，实际颜色 %s" % [_wrong_key, str(c)])
	if String(engine.current_input) != _first:
		failures.append("敲错键不该清空已敲对的前缀（现在「%s」）" % String(engine.current_input))
	if not engine.expected_keys().has(_word.substr(1, 1)):
		failures.append("敲错键后候选前缀丢了：" + str(engine.expected_keys()))
	print("CHECK 敲错键 %s: 红闪=%s 前缀保留=%s" % [_wrong_key, str(c), String(engine.current_input)])


func _check_word_killed() -> void:
	var alive := is_instance_valid(_target) and not bool(_target.get("is_dying"))
	if alive:
		failures.append("敲完整词 %s 后目标还活着" % _word)
	if keyboard.highlighted() != _sorted(engine.expected_keys()):
		failures.append("击杀后键盘高亮没和候选同步：%s vs %s" % [str(keyboard.highlighted()), str(_sorted(engine.expected_keys()))])
	print("CHECK 打完 %s: 敌人消灭=%s" % [_word, not alive])


func _check_cleared() -> void:
	if keyboard.visible:
		failures.append("离开战场（结算 / 菜单）后虚拟键盘应该隐藏")
	if not keyboard.highlighted().is_empty():
		failures.append("游戏没在跑时键盘不该还亮着键：%s" % str(keyboard.highlighted()))
	if keyboard.title_text() != "指法键盘 · 等词出现":
		failures.append("空闲时键盘标题应回到待机文案，实际「%s」" % keyboard.title_text())
	if not engine.expected_keys().is_empty():
		failures.append("游戏没在跑时 expected_keys 应为空")
	print("CHECK 结束清场: visible=%s lit=%s title=「%s」" % [keyboard.visible, str(keyboard.highlighted()), keyboard.title_text()])


func _sorted(arr: Array) -> Array:
	var out: Array = []
	for x in arr:
		var s := String(x).to_upper()
		if not out.has(s):
			out.append(s)
	out.sort()
	return out


func _report() -> void:
	if failures.is_empty():
		print("KEYBOARD_HINT_TEST: PASS")
		return
	print("KEYBOARD_HINT_TEST: FAIL")
	for f in failures:
		print("  FAIL: ", f)
