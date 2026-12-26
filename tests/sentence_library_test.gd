extends SceneTree

# 教材句子关卡库验收：
# 1) sentence_dragons.json 的 units 与 2024 新版教材词库的 93 个单元一一对应；
# 2) 每个单元都有 5 句完整英文 + 中文，句子不含中文/非法字符，标题与教材册次单元一致；
# 3) 句库中出现的全部字符（字母/空格 . , ? ! ' -）都能被句子模式按键映射打出。

var failures := PackedStringArray()

func _initialize():
	_run.call_deferred()

func _run():
	for i in 3: await process_frame
	var path := "res://data/sentence_dragons.json"
	if not FileAccess.file_exists(path):
		failures.append("缺少 sentence_dragons.json")
		_finish()
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or not (parsed.get("units") is Dictionary):
		failures.append("sentence_dragons.json 结构不是 {units:{...}}")
		_finish()
		return
	var units: Dictionary = parsed.units
	var wb = root.get_node("WordBank")
	var expected_keys: Dictionary = {}
	var total_sentences := 0
	var all_chars: Dictionary = {}
	var allowed_re := "^[A-Za-z .,?!'\\-]+$"
	var re := RegEx.new()
	re.compile(allowed_re)

	for b in wb.books:
		# 只验收 2024 新版教材；旧版高中 2019 册次不在“新版教材”句库范围内
		if String(b.get("edition", "")) != "pep2024":
			continue
		var bid := String(b.id)
		var bshort := String(b.get("short", ""))
		for u in b.get("units", []):
			var uid := String(u.id)
			var key := "%s::%s" % [bid, uid]
			expected_keys[key] = true
			if not units.has(key):
				failures.append("教材单元缺句子关卡：" + key)
				continue
			var data = units[key]
			if not (data is Dictionary):
				failures.append("单元数据格式错误：" + key)
				continue
			var title := String(data.get("title", ""))
			if not title.contains(String(u.name)) or (bshort != "" and not title.contains(bshort)):
				failures.append("%s 标题与教材不一致：%s（应为 %s · %s）" % [key, title, bshort, String(u.name)])
			var items = data.get("items", [])
			if not (items is Array) or items.size() < 5:
				failures.append("%s 句子不足 5 句" % key)
				continue
			var seen: Dictionary = {}
			for it in items:
				if not (it is Dictionary):
					failures.append("%s 句子项格式错误" % key)
					continue
				var en := String(it.get("en", "")).strip_edges()
				var cn := String(it.get("cn", "")).strip_edges()
				if en == "" or cn == "":
					failures.append("%s 存在空英文/中文句子" % key)
				if en in seen:
					failures.append("%s 句子重复：%s" % [key, en])
				seen[en] = true
				if re.search(en) == null:
					failures.append("%s 句子含不支持字符：%s" % [key, en])
				if en.length() < 6 or en.length() > 90:
					failures.append("%s 句子长度异常(%d)：%s" % [key, en.length(), en])
				var last := en.substr(en.length() - 1, 1)
				if not (last in [".", "?", "!"]):
					failures.append("%s 句子结尾不是句末标点：%s" % [key, en])
				for ch in en:
					all_chars[ch] = true
				total_sentences += 1

	for key in units.keys():
		if not expected_keys.has(key):
			failures.append("句库存在教材里没有的单元：" + String(key))

	# 每个出现过的字符都必须能被句子模式按键映射还原
	var TE = load("res://scripts/TypingEngine.gd").new()
	for ch in all_chars.keys():
		var c := String(ch)
		var ev := InputEventKey.new()
		match c:
			" ": ev.keycode = KEY_SPACE
			".": ev.keycode = KEY_PERIOD
			",": ev.keycode = KEY_COMMA
			"?": ev.keycode = KEY_QUESTION
			"!": ev.keycode = KEY_EXCLAM
			"'": ev.keycode = KEY_APOSTROPHE
			"-": ev.keycode = KEY_MINUS
			_: ev.keycode = OS.find_keycode_from_string(c.to_upper())
		var expect := c.to_upper() if c != " " else " "
		var got := String(TE._sentence_key_char(ev))
		if got != expect:
			failures.append("按键映射不支持字符 %s（得到 %s）" % [c, got])
	# 真实键盘的 Shift 标点：keycode 是基础键，unicode 才是实际字符
	for pair in [["?", KEY_SLASH, 63, "?"], ["!", KEY_1, 33, "!"]]:
		var real_ev := InputEventKey.new()
		real_ev.pressed = true
		real_ev.shift_pressed = true
		real_ev.keycode = int(pair[1])
		real_ev.unicode = int(pair[2])
		var real_got := String(TE._sentence_key_char(real_ev))
		if real_got != String(pair[3]):
			failures.append("真实 Shift 标点无法输入 %s（得到 %s）" % [String(pair[3]), real_got])
		# 即使 unicode 缺失，也要能靠 keycode + Shift 兜底
		var fallback_ev := InputEventKey.new()
		fallback_ev.pressed = true
		fallback_ev.shift_pressed = true
		fallback_ev.keycode = int(pair[1])
		var fallback_got := String(TE._sentence_key_char(fallback_ev))
		if fallback_got != String(pair[3]):
			failures.append("Shift 标点兜底映射失败 %s（得到 %s）" % [String(pair[3]), fallback_got])
	TE.free()

	var missing := 0
	for key in expected_keys.keys():
		if not units.has(key):
			missing += 1
	print("CHECK 句子关卡库：单元=%d/%d 句数=%d" % [units.size(), expected_keys.size(), total_sentences])
	if missing == 0 and units.size() != expected_keys.size():
		failures.append("单元数量不一致：句库 %d，教材 %d" % [units.size(), expected_keys.size()])
	_finish()

func _finish():
	if failures.is_empty():
		print("SENTENCE_LIBRARY: PASS")
	else:
		for f in failures:
			print("SENTENCE_LIBRARY: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
