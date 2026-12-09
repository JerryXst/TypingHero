extends SceneTree

# 难度曲线回归测试：层级由「掌握」推进，不由「熬时间」推进
# 1) 全新存档停在 Lv1，哪怕打很久
# 2) 掌握够数量的低层词后解锁下一层（不需要等时间）
# 3) 开局热身期退一层
# 4) pick_word 不越过当前层，且已掌握的词几乎不再出现

var done := false
var failures: Array[String] = []
var WB = null
var snapshot: Dictionary = {}


func _process(_delta: float) -> bool:
	if done:
		return true
	done = true
	WB = root.get_node_or_null("/root/WordBank")
	if WB == null:
		return true
	snapshot = WB.mastery.duplicate(true)

	_test_fresh_stays_low()
	_test_mastery_unlocks()
	_test_warmup()
	_test_pick_respects_tier()
	_test_mastered_words_retire()

	# 还原：不把测试用的掌握记录留在玩家存档里
	WB.mastery = snapshot
	WB._save_dirty = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://typing_progress.json"))

	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit()
	return true


func _clear() -> void:
	WB.mastery = {}


func _master_words_in_tier(tier: int, count: int) -> void:
	var words: Array = WB._by_tier.get(tier, [])
	for i in range(mini(count, words.size())):
		WB.mastery[String(words[i].w).to_upper()] = {"ok": 3, "miss": 0, "seen": 3}


func _test_fresh_stays_low() -> void:
	_clear()
	var at_0: int = WB.current_tier(0.0)
	var at_600: int = WB.current_tier(600.0)
	var at_3600: int = WB.current_tier(3600.0)
	print("CHECK 全新存档：0s=Lv%d 600s=Lv%d 3600s=Lv%d" % [at_0, at_600, at_3600])
	if at_3600 != 1:
		failures.append("什么都没掌握，熬到 1 小时却升到 Lv%d（又变成熬时间了）" % at_3600)


func _test_mastery_unlocks() -> void:
	_clear()
	var need: int = int(WB.TIER_UNLOCK_REQUIRED.get(1, 8))
	_master_words_in_tier(1, need - 1)
	var before: int = WB.unlocked_tier()
	_master_words_in_tier(1, need)
	var after: int = WB.unlocked_tier()
	print("CHECK 掌握 %d 个 Lv1 词前=Lv%d，掌握 %d 个后=Lv%d（门槛 %d）" % [need - 1, before, need, after, need])
	if before != 1:
		failures.append("掌握 %d 个就提前解锁了" % (need - 1))
	if after != 2:
		failures.append("掌握够了却没解锁下一层")
	# 时间不应该影响解锁结果
	if WB.current_tier(999.0) != 2:
		failures.append("解锁后 current_tier 没跟上")


func _test_warmup() -> void:
	_clear()
	_master_words_in_tier(1, int(WB.TIER_UNLOCK_REQUIRED.get(1, 8)))
	var early: int = WB.current_tier(1.0)
	var later: int = WB.current_tier(WB.WARMUP_SECONDS + 1.0)
	print("CHECK 热身：开局 1s=Lv%d，%ds 后=Lv%d" % [early, int(WB.WARMUP_SECONDS) + 1, later])
	if early != 1:
		failures.append("开局热身没退一层")
	if later != 2:
		failures.append("过了热身期没回到 Lv2")


func _test_pick_respects_tier() -> void:
	_clear()
	var max_tier: int = 2
	var too_high := 0
	var empty := 0
	for i in range(300):
		var wd: Dictionary = WB.pick_word(max_tier, [])
		if wd.is_empty():
			empty += 1
			continue
		if int(wd.get("tier", 1)) > max_tier:
			too_high += 1
	print("CHECK 300 次抽词：超出 Lv%d 的 = %d，空 = %d" % [max_tier, too_high, empty])
	if too_high > 0:
		failures.append("pick_word 抽到了当前层以上的词（%d 次）" % too_high)
	if empty > 0:
		failures.append("pick_word 抽到空结果（%d 次）" % empty)


func _test_mastered_words_retire() -> void:
	_clear()
	# 把 Lv1 大半都标成已掌握，只留几个没学
	var words: Array = WB._by_tier.get(1, [])
	var mastered_n: int = maxi(1, words.size() - 3)
	for i in range(mastered_n):
		WB.mastery[String(words[i].w).to_upper()] = {"ok": 3, "miss": 0, "seen": 3}
	var mastered_hits := 0
	var picks := 200
	for i in range(picks):
		var wd: Dictionary = WB.pick_word(1, [])
		if wd.is_empty():
			continue
		if WB.is_mastered(String(wd.get("w", ""))):
			mastered_hits += 1
	var pct: float = 100.0 * float(mastered_hits) / float(picks)
	print("CHECK 已掌握 %d/%d 个 Lv1 词，200 次抽词里命中已掌握的比例 = %.1f%%" % [mastered_n, words.size(), pct])
	if pct > 15.0:
		failures.append("已掌握的词还在大量出现（%.1f%%），孩子学不到新词" % pct)
