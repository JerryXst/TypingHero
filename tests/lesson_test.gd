extends SceneTree

# 关卡推进回归测试（替代原来的「层级靠掌握推进」）：
#  1) 关卡表覆盖全部单词，按长度递增排列
#  2) 一关 6 个词各连续打对 3 次 -> 立刻通关进下一关，并发出 lesson_cleared
#  3) 漏过一次的词还能救回来（之后连对 3 次算掌握）
#     ——旧的「miss 必须为 0」规则会让漏过一次的词永久出局，关卡就卡死了
#  4) 抽词只从「当前关 + 上一关（复习）」里出
#  5) 3 个字母的关打完会进到 4 个字母，再打完会进到 5 个字母

const SAVE_PATH := "user://typing_progress.json"

var G = null
var WB = null
var US = null
var failures: Array[String] = []
var backup_exists := false
var backup_text := ""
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
		US.enabled = false          # 关卡测试不弹强化卡
	_backup_progress()
	WB.lesson_cleared.connect(func(cleared, nxt): cleared_events.append([cleared, nxt]))

	_test_lessons_exist()
	_test_clear_advances()
	_test_miss_can_be_recovered()
	_test_pick_word_scope()
	_test_letters_escalate()

	_restore_progress()
	_finish()
	return true


func _finish() -> void:
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)


# ------------------------------------------------------------------ 存档保护

## 测试会改写真实存档，先存下来，跑完原样写回去
func _backup_progress() -> void:
	backup_exists = FileAccess.file_exists(SAVE_PATH)
	if backup_exists:
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			backup_text = f.get_as_text()
			f.close()


func _restore_progress() -> void:
	if backup_exists:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(backup_text)
			f.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	# 关键：WordBank 退出时会把自己内存里的（测试用）进度写回去，
	# 所以先把内存重新从还原后的文件加载，并清掉「待保存」标记，否则真实存档会被测试数据冲掉。
	WB.mastery.clear()
	WB.current_lesson_index = 1
	WB.load_progress()
	WB._save_dirty = false


# ------------------------------------------------------------------ 用例

func _test_lessons_exist() -> void:
	WB.reset_progress()
	cleared_events.clear()
	if WB.lesson_count() < 20:
		failures.append("关卡数量太少：%d" % WB.lesson_count())
	var total_words := 0
	var last_tier := 0
	for lesson in WB.lessons:
		var count: int = (lesson.get("words", []) as Array).size()
		total_words += count
		if count <= 0 or count > WB.LESSON_SIZE:
			failures.append("第 %d 关词数异常：%d" % [int(lesson.index), count])
		if int(lesson.tier) < last_tier:
			failures.append("关卡没有按长度递增：第 %d 关" % int(lesson.index))
		last_tier = int(lesson.tier)
	if total_words != WB.words.size():
		failures.append("关卡词数合计 %d != 词库 %d" % [total_words, WB.words.size()])
	if WB.current_lesson_index != 1:
		failures.append("全新存档不是从第 1 关开始：%d" % WB.current_lesson_index)
	print("CHECK 关卡表 %d 关 / %d 词，初始第 1 关" % [WB.lesson_count(), total_words])


func _master_lesson(index: int) -> void:
	for item in WB.get_lesson(index).get("words", []):
		for i in range(WB.MASTERY_STREAK):
			WB.record_result(String(item.w), true)


func _test_clear_advances() -> void:
	WB.reset_progress()
	cleared_events.clear()
	_master_lesson(1)
	if WB.current_lesson_index != 2:
		failures.append("第 1 关全掌握后没有进第 2 关（当前 %d）" % WB.current_lesson_index)
	if cleared_events.is_empty():
		failures.append("通关没有发 lesson_cleared 信号")
	elif cleared_events[0] != [1, 2]:
		failures.append("lesson_cleared 参数不对：%s" % str(cleared_events[0]))
	if not WB.lesson_summary().contains("第2关"):
		failures.append("HUD 文案没更新到第 2 关：%s" % WB.lesson_summary())
	print("CHECK 第 1 关通关 -> 第 %d 关，HUD=%s" % [WB.current_lesson_index, WB.lesson_summary()])


func _test_miss_can_be_recovered() -> void:
	WB.reset_progress()
	var word := String((WB.get_lesson(1).get("words", []) as Array)[0].w)
	WB.record_result(word, false)
	if WB.is_mastered(word):
		failures.append("只打错一次就被判定掌握")
	# 旧的 miss==0 规则下，这一处会永远学不会 —— 现在连对 3 次要能救回来
	for i in range(WB.MASTERY_STREAK):
		WB.record_result(word, true)
	if not WB.is_mastered(word):
		failures.append("漏过一次的词连对 %d 次仍然不算掌握（关卡会卡死）" % WB.MASTERY_STREAK)
	print("CHECK 漏过的词 %s 连对 %d 次后已掌握" % [word, WB.MASTERY_STREAK])


func _test_pick_word_scope() -> void:
	WB.reset_progress()
	_master_lesson(1)          # 进到第 2 关，第 1 关变成复习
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


func _test_letters_escalate() -> void:
	WB.reset_progress()
	# 打完所有 3 个字母的关 -> 应该进入 4 个字母
	_master_lesson(1)
	while WB.current_tier() == 1 and WB.current_lesson_index < WB.lesson_count():
		_master_lesson(WB.current_lesson_index)
	if WB.current_tier() != 2:
		failures.append("打完 3 字母的关没有进入 4 字母层（tier=%d 关=%d）" % [WB.current_tier(), WB.current_lesson_index])
	if WB.lesson_progress().letters != "4":
		failures.append("关卡的字母数字提示不对：%s" % str(WB.lesson_progress().letters))
	print("CHECK 3 字母 -> 第 %d 关（%s 字母）" % [WB.current_lesson_index, str(WB.lesson_progress().letters)])

	# 再打完所有 4 个字母的关 -> 应该进入 5 个字母
	while WB.current_tier() == 2 and WB.current_lesson_index < WB.lesson_count():
		_master_lesson(WB.current_lesson_index)
	if WB.current_tier() != 3:
		failures.append("打完 4 字母的关没有进入 5 字母层（tier=%d 关=%d）" % [WB.current_tier(), WB.current_lesson_index])
	var five := 0
	for i in range(50):
		var picked: Dictionary = WB.pick_word(4, [])
		if picked.is_empty():
			break
		if String(picked.w).length() == 5:
			five += 1
	if five == 0:
		failures.append("到了 5 字母层却一个 5 字母词都抽不到")
	print("CHECK 4 字母 -> 第 %d 关（%s 字母），50 次抽词里 %d 个 5 字母词" % [WB.current_lesson_index, str(WB.lesson_progress().letters), five])
