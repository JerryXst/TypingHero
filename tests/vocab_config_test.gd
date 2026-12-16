extends SceneTree

## 词库选择、教学配置、单单元挑战与外部词库导入回归测试

var WB = null
var G = null
var failures: Array[String] = []
var done := false


func _process(_delta: float) -> bool:
	if done:
		return false
	done = true
	WB = root.get_node_or_null("/root/WordBank")
	G = root.get_node_or_null("/root/Global")
	if WB == null or G == null:
		failures.append("autoload 没加载")
		return _report()

	_test_manual_curriculum_selection()
	_test_unit_challenge_run()
	_test_rule_configuration()
	_test_custom_csv_and_json_import()
	_test_vocab_overlay_ui()

	WB.reset_progress(false)
	WB.load_bank()
	return _report()


func _report() -> bool:
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
	return true


func _test_manual_curriculum_selection() -> void:
	WB.reset_progress(false)
	WB.apply_config({"mode": "curriculum", "stage_filter": "all", "lesson_size": 6, "mastery_streak": 3})
	var idx: int = WB.select_curriculum_target("pep-junior-g7-s1", "u2")
	var p: Dictionary = WB.lesson_progress()
	if String(p.get("book_id", "")) != "pep-junior-g7-s1" or String(p.get("unit_id", "")) != "u2":
		failures.append("手动选择七上 Unit 2 失败：实际 %s / %s" % [p.get("book_id"), p.get("unit_id")])
	if idx <= 1:
		failures.append("手动跳转到七上 Unit 2 关号应该 > 1，实际 %d" % idx)

	var u_words := {}
	for it in WB.unit_word_items("pep-junior-g7-s1", "u2"):
		u_words[String(it.w)] = true
	var picked: Dictionary = WB.pick_word(4, [])
	if not u_words.has(String(picked.get("w", ""))):
		# 允许上一关复习词；检查关闭复习词时必出当前单元词
		WB.apply_config({"review_weight": 0.0})
		picked = WB.pick_word(4, [])
		if not u_words.has(String(picked.get("w", ""))):
			failures.append("关闭复习词后抽到的 %s 不在七上 Unit 2 中" % picked.get("w"))
	print("CHECK 手动定位七上 Unit 2 -> 第 %d 关，HUD=%s" % [idx, WB.lesson_summary()])


func _test_unit_challenge_run() -> void:
	WB.reset_progress(false)
	var before_idx := int(WB.current_lesson_index)
	G.start_game("", "pep-primary-g4-s1::u1")
	if not WB.is_unit_run():
		failures.append("start_game 传入 unit_key 后 WordBank.is_unit_run() 为 false")
	var allowed := {}
	for it in WB.unit_word_items("pep-primary-g4-s1", "u1"):
		allowed[String(it.w)] = true
	for i in range(60):
		var wd: Dictionary = WB.pick_word(4, [])
		if not allowed.has(String(wd.get("w", ""))):
			failures.append("单单元自由挑战抽到非本单元词：%s" % wd.get("w"))
			break
	# 即使本单元全掌握，自由练习不应推进主线关卡
	for w in allowed.keys():
		for _n in 3:
			WB.record_result(String(w), true)
	if int(WB.current_lesson_index) != before_idx:
		failures.append("单单元挑战改动了主线关卡：%d -> %d" % [before_idx, int(WB.current_lesson_index)])
	WB.record_unit_score("pep-primary-g4-s1::u1", 880)
	if WB.unit_best_score("pep-primary-g4-s1::u1") != 880:
		failures.append("单单元最高分未记录")
	G.reset_game_state(false)
	print("CHECK 单单元自由挑战作用域与计分正确")


func _test_rule_configuration() -> void:
	WB.reset_progress(false)
	WB.apply_config({
		"mode": "curriculum",
		"stage_filter": "senior",
		"lesson_size": 8,
		"mastery_streak": 2,
		"review_weight": 0.0,
		"skip_mastered_repeats": false,
	})
	for lesson in WB.lessons:
		if String(lesson.get("stage", "")) != "senior":
			failures.append("stage_filter=senior 下出现非高中关卡：%s" % lesson.get("stage"))
			break
		if (lesson.get("words", []) as Array).size() > 8:
			failures.append("lesson_size=8 但出现 %d 词的关" % (lesson.get("words", []) as Array).size())
			break

	# mastery_streak = 2 验证
	var first_word := String((WB.get_lesson(1).get("words", []) as Array)[0].w)
	WB.record_result(first_word, true)
	if WB.is_mastered(first_word):
		failures.append("mastery_streak=2 时打对 1 次不应算掌握")
	WB.record_result(first_word, true)
	if not WB.is_mastered(first_word):
		failures.append("mastery_streak=2 时打对 2 次应当算掌握")

	# 配置持久化验证
	WB.save_progress()
	WB.config = WB.DEFAULT_CONFIG.duplicate(true)
	WB.load_progress()
	var cfg: Dictionary = WB.get_config()
	if int(cfg.get("lesson_size", 0)) != 8 or int(cfg.get("mastery_streak", 0)) != 2 or String(cfg.get("stage_filter", "")) != "senior":
		failures.append("配置未正确持久化恢复：%s" % str(cfg))
	print("CHECK 规则配置与持久化正确")


func _test_custom_csv_and_json_import() -> void:
	WB.reset_progress(false)
	var csv := "unit,en,zh\nUnit 1,T-shirt,T恤衫\nUnit 1,ice-cream,冰淇淋\nUnit 2,robot,机器人\nUnit 2,good morning,忽略短语\n"
	var res: Dictionary = WB.import_custom_bank_from_text(csv, "csv", "我的测试词库")
	if not bool(res.get("ok", false)):
		failures.append("CSV 导入失败：%s" % res.get("error"))
		return
	if int(res.get("word_count", 0)) != 3:
		failures.append("CSV 清洗去短语后应有 3 个词，实际 %d" % int(res.get("word_count", 0)))

	WB.apply_config({"source": String(res.source), "mode": "curriculum"})
	if WB.words.size() != 3:
		failures.append("切换到自定义词库后词数应为 3，实际 %d" % WB.words.size())
	if WB.lookup("TSHIRT").is_empty() or WB.lookup("ICECREAM").is_empty():
		failures.append("连字符词未正确清洗入库（TSHIRT / ICECREAM）")

	var json_txt := "[{\"w\":\"GALAXY\",\"cn\":\"星系\",\"unit\":\"Space\"},{\"w\":\"COMET\",\"cn\":\"彗星\",\"unit\":\"Space\"}]"
	var res2: Dictionary = WB.import_custom_bank_from_text(json_txt, "json", "太空词单")
	if not bool(res2.get("ok", false)) or int(res2.get("word_count", 0)) != 2:
		failures.append("JSON 数组导入失败：%s" % str(res2))

	# 切回内置并清理自定义词库
	WB.delete_custom_bank(String(res.bank_id))
	WB.delete_custom_bank(String(res2.bank_id))
	if String(WB.get_config().get("source", "")) != "builtin" or WB.words.size() < 3500:
		failures.append("删除激活的自定义词库后未能回退内置词库")
	print("CHECK CSV/JSON 自定义词库导入、切换、回退正确")


func _test_vocab_overlay_ui() -> void:
	var ov = load("res://scripts/VocabOverlay.gd").new()
	root.add_child(ov)
	ov.open()
	if not ov.is_open():
		failures.append("VocabOverlay 打不开")
	ov.switch_tab("settings")
	ov.switch_tab("import")
	ov.switch_tab("curriculum")
	ov.close()
	if ov.is_open():
		failures.append("VocabOverlay 关不掉")
	ov.queue_free()
	print("CHECK VocabOverlay UI 三标签页切换正常")
