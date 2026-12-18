extends SceneTree

# 关卡推进回归测试（覆盖教材同步模式 + 经典长度阶梯模式）：
#  1) 默认教材同步模式：按小学→初中→高中分册与 Unit 顺序切关
#  2) 一关所有词各连续打对 mastery_streak 次 -> 立刻通关进下一关，并发出 lesson_cleared
#  3) 漏过一次的词还能救回来（之后连对 N 次算掌握）
#  4) 抽词只从「当前关 + 上一关（复习）」里出
#  5) 经典词长阶梯模式下 2-3 字母关打完进 4 字母，再打完进 5 字母

var G = null
var WB = null
var US = null
var failures: Array[String] = []
var started := false
var cleared_events: Array = []


func _process(_delta: float) -> bool:
	if started:
		return false
	started = true
	G = root.get_node_or_null("/root/Global")
	WB = root.get_node_or_null("/root/WordBank")
	US = root.get_node_or_null("/root/UpgradeSystem")
	if G == null or WB == null:
		failures.append("autoload 没加载（Global / WordBank）")
		_finish()
		return true
	if US != null:
		US.enabled = false
	WB.lesson_cleared.connect(func(cleared, nxt): cleared_events.append([cleared, nxt]))

	_test_curriculum_lessons_exist()
	_test_clear_advances()
	_test_miss_can_be_recovered()
	_test_pick_word_scope()
	_test_length_tier_escalate()

	WB.reset_progress(false)
	_finish()
	return true


func _finish() -> void:
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)


func _test_curriculum_lessons_exist() -> void:
	WB.reset_progress(false)
	WB.apply_config({"mode": "curriculum", "stage_filter": "all", "lesson_size": 6, "mastery_streak": 3})
	cleared_events.clear()
	if WB.lesson_count() < 400:
		failures.append("教材模式关卡数量偏少：%d" % WB.lesson_count())
	var first: Dictionary = WB.get_lesson(1)
	if String(first.get("mode", "")) != "curriculum":
		failures.append("默认模式不是 curriculum：%s" % str(first.get("mode", "")))
	if String(first.get("book_id", "")) != "pep-primary-g3-s1":
		failures.append("第 1 关不是三年级上册：%s" % str(first.get("book_id", "")))
	if WB.current_lesson_index != 1:
		failures.append("全新存档不是从第 1 关开始：%d" % WB.current_lesson_index)
	print("CHECK 教材模式共 %d 关，第 1 关=%s" % [WB.lesson_count(), WB.lesson_summary()])


func _master_lesson(index: int) -> void:
	for item in WB.get_lesson(index).get("words", []):
		for i in range(WB.mastery_streak_value()):
			WB.record_result(String(item.w), true)


func _test_clear_advances() -> void:
	WB.reset_progress(false)
	WB.apply_config({"mode": "curriculum", "lesson_size": 6, "mastery_streak": 3})
	cleared_events.clear()
	_master_lesson(1)
	if WB.current_lesson_index != 2:
		failures.append("第 1 关全掌握后没有进第 2 关（当前 %d）" % WB.current_lesson_index)
	if cleared_events.is_empty():
		failures.append("通关没有发 lesson_cleared 信号")
	elif cleared_events[0] != [1, 2]:
		failures.append("lesson_cleared 参数不对：%s" % str(cleared_events[0]))
	print("CHECK 教材第 1 关通关 -> 第 %d 关，HUD=%s" % [WB.current_lesson_index, WB.lesson_summary()])


func _test_miss_can_be_recovered() -> void:
	WB.reset_progress(false)
	WB.apply_config({"mode": "curriculum", "lesson_size": 6, "mastery_streak": 3})
	var word := String((WB.get_lesson(1).get("words", []) as Array)[0].w)
	WB.record_result(word, false)
	if WB.is_mastered(word):
		failures.append("只打错一次就被判定掌握")
	for i in range(WB.mastery_streak_value()):
		WB.record_result(word, true)
	if not WB.is_mastered(word):
		failures.append("漏过一次的词连对 %d 次仍然不算掌握" % WB.mastery_streak_value())
	print("CHECK 漏过的词 %s 连对 %d 次后已掌握" % [word, WB.mastery_streak_value()])


func _test_pick_word_scope() -> void:
	WB.reset_progress(false)
	WB.apply_config({"mode": "curriculum", "lesson_size": 6, "mastery_streak": 3, "review_weight": 0.45})
	_master_lesson(1)
	var allowed := {}
	for item in WB.get_lesson(1).get("words", []):
		allowed[String(item.w)] = true
	for item in WB.get_lesson(2).get("words", []):
		allowed[String(item.w)] = true
	var from_current := 0
	var current_set := {}
	for item in WB.get_lesson(2).get("words", []):
		current_set[String(item.w)] = true
	for i in range(200):
		var picked: Dictionary = WB.pick_word(4, [])
		if picked.is_empty():
			failures.append("pick_word 返回空")
			break
		var word := String(picked.w)
		if not allowed.has(word):
			failures.append("抽到不属于当前关/上一关的词：%s" % word)
			break
		if current_set.has(word):
			from_current += 1
	if from_current < 100:
		failures.append("当前关的词占比太低：200 次只抽到 %d 次" % from_current)
	print("CHECK 抽词范围正确，200 次里 %d 次来自当前关" % from_current)


func _test_length_tier_escalate() -> void:
	WB.reset_progress(false)
	WB.apply_config({"mode": "length_tier", "lesson_size": 6, "mastery_streak": 3})
	var total_words := 0
	for lesson in WB.lessons:
		total_words += (lesson.get("words", []) as Array).size()
	if total_words != WB.words.size():
		failures.append("词长模式词数 %d != 词库 %d" % [total_words, WB.words.size()])

	# 阶梯：每层先出 1 小关，走完 2-3 → 4 → 5 → 6+ 字母；
	# 之后再把各层剩下的词补上。大词库里第 1 层有 282 词，不这么排要 47 关才见到 4 字母。
	var per_tier: int = 1
	for index in [2, 3]:
		for item in WB.get_lesson(index).words:
			if String(item.w).length() != index + 2:
				failures.append("第 %d 关词长错误: %s" % [index, item.w])
	var ladder := PackedInt32Array()
	for i in range(1, per_tier * 4 + 1):
		ladder.append(int(WB.get_lesson(i).tier))
	for i in range(1, per_tier * 4 + 1):
		var expect_tier: int = 1 + (i - 1) / per_tier
		if ladder[i - 1] != expect_tier:
			failures.append("阶梯第 %d 关应在 tier %d，实际 %d" % [i, expect_tier, ladder[i - 1]])
	if WB.lesson_count() < per_tier * 4 + 1:
		failures.append("词长模式关卡太少：%d" % WB.lesson_count())
	else:
		var later_tier: int = int(WB.get_lesson(per_tier * 4 + 1).tier)
		if later_tier != 1:
			failures.append("阶梯走完后应回到剩余词（tier 1），实际 tier %d" % later_tier)

	_master_lesson(1)
	if not WB.lesson_summary().contains("第2关"):
		failures.append("经典模式 HUD 文案没更新到第 2 关：%s" % WB.lesson_summary())

	# 逐层推进：2-3 字母 → 4 字母（第 2 关）→ 5 字母（第 3 关），
	# 再走完 → 6+ 字母（第 4 关）。这是用户报的「4 字母打完没有 5 字母」的直接锁。
	var expected_tiers := {1: 1, per_tier + 1: 2, per_tier * 2 + 1: 3, per_tier * 3 + 1: 4}
	for target_lesson in [per_tier + 1, per_tier * 2 + 1, per_tier * 3 + 1]:
		var guard := 0
		while WB.current_lesson_index < target_lesson and guard <= WB.lesson_count():
			_master_lesson(WB.current_lesson_index)
			guard += 1
		if WB.current_lesson_index != target_lesson:
			failures.append("推进到第 %d 关失败，停在 %d" % [target_lesson, WB.current_lesson_index])
			break
		var want_tier: int = expected_tiers[target_lesson]
		if WB.current_tier() != want_tier:
			failures.append("第 %d 关应在 tier %d，实际 %d" % [target_lesson, want_tier, WB.current_tier()])
		var want_letters: String = WB.tier_letters(want_tier)
		if WB.lesson_progress().letters != want_letters:
			failures.append("第 %d 关字母提示应为 %s，实际 %s" % [target_lesson, want_letters, str(WB.lesson_progress().letters)])
		print("CHECK 词长阶梯 第 %d 关 -> %s 字母（tier %d）" % [WB.current_lesson_index, str(WB.lesson_progress().letters), WB.current_tier()])
