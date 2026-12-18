extends SceneTree

# 强化叠层回归测试（构筑深度）
#  1) 卡池 9 张；每张都有 3 层文案；一张卡最多叠到 Lv3
#  2) 满级卡不再出现在候选里；全满后改出 3 张一次性补给，不会把游戏卡在暂停上
#  3) 数值真的按层数生效：WALL 减伤 / GOLD 加分 / FAST 阈值 / SHIELD 回血
#     / ZAP 削血比例 / POWER 点射伤害 / TIME 减速 / ICE 冰冻时长

var game = null
var G = null
var US = null
var failures: Array[String] = []
var ticks := 0


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		US = root.get_node_or_null("/root/UpgradeSystem")
		if G == null or US == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		return false
	if ticks < 6:
		return false
	US.enabled = true
	_clear_enemies()
	_test_pool()
	_test_levels()
	_test_maxed_offer()
	paused = false
	_test_wall_and_gold()
	_test_fast_threshold()
	_test_shield_heal()
	_test_zap_damages()
	_test_zap_boss_not_oneshot()
	_test_zap_no_chain()
	_test_power_shot()
	_test_time_slow()
	_test_ice_duration()
	_finish()
	return true


func _finish() -> void:
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.remove_from_group("enemies")
			if e.get_parent() != null:
				e.get_parent().remove_child(e)
			e.queue_free()


func _spawn(enemy_type: String, word: String, pos: Vector2):
	var middle_panel = game.get_node("HBoxContainer/MiddlePanel")
	var e = load("res://scenes/Enemy.tscn").instantiate()
	e.setup(enemy_type)
	e.set_word_data({"w": word, "cn": "测试", "s": "Test " + word + ".", "tier": 1, "e": "🧪"})
	middle_panel.add_child(e)
	e.position = pos
	return e


# ---------------------------------------------------------------- 用例

## 卡池：9 张、每张 3 层、首字母互不相同（否则敲首字母分不清选哪张）
func _test_pool() -> void:
	var ids: Array = US.DEFS.keys()
	if ids.size() != 9:
		failures.append("卡池应该是 9 张，实际 %d 张" % ids.size())
	var initials := {}
	for id in ids:
		var levels: Array = US.DEFS[id].get("levels", [])
		if levels.size() != US.MAX_LEVEL:
			failures.append("%s 的层数文案不是 %d 条（%d）" % [id, US.MAX_LEVEL, levels.size()])
		for d in levels:
			if String(d).strip_edges() == "":
				failures.append("%s 有一层文案是空的" % id)
		var initial := String(id).substr(0, 1)
		if initials.has(initial):
			failures.append("两张卡首字母相同：%s / %s" % [initials[initial], id])
		initials[initial] = id
	print("CHECK 卡池 %d 张、每张 %d 层、首字母互不相同" % [ids.size(), US.MAX_LEVEL])


## 一张卡最多叠到 Lv3，多拿不会超
func _test_levels() -> void:
	G.upgrades.clear()
	for i in range(6):
		G.add_upgrade("POWER")
	if G.upgrade_level("POWER") != US.MAX_LEVEL:
		failures.append("POWER 叠 6 次应该封顶在 %d，实际 %d" % [US.MAX_LEVEL, G.upgrade_level("POWER")])
	G.upgrades.clear()
	G.add_upgrade("ICE")
	if US.title_for("ICE") != "寒冰力场  Lv2":
		failures.append("卡面标题不对：%s" % US.title_for("ICE"))
	if not String(US.desc_for("ICE")).contains("3.5"):
		failures.append("卡面应该写下一层的数值（3.5 秒），实际：%s" % US.desc_for("ICE"))
	if not String(US.owned_summary()).contains("Lv1"):
		failures.append("HUD 的强化摘要没带层数：%s" % US.owned_summary())
	print("CHECK 强化可叠到 Lv3、卡面写的是「下一层」、摘要带层数")


## 全部满级后不卡死：改出 3 张不同首字母的一次性补给，敲词选中后恢复游戏
func _test_maxed_offer() -> void:
	G.upgrades.clear()
	for id in US.DEFS.keys():
		for i in range(US.MAX_LEVEL):
			G.add_upgrade(String(id))
	G.current_hp = 50
	US.start_offer()
	if not US.offering:
		failures.append("全部满级后没出一次性补给（游戏会没卡可选）")
	if not paused:
		failures.append("出补给卡时应暂停等待选择")
	var picked_offers: Array = US.offers.duplicate()
	if picked_offers.size() != US.OFFER_COUNT:
		failures.append("补给卡数量不对：%d（应为 %d）" % [picked_offers.size(), US.OFFER_COUNT])
	var initials := {}
	for id in picked_offers:
		if not US.SUPPLIES.has(id):
			failures.append("全部满级后出的不是补给卡：%s" % String(id))
		var ch := String(id).substr(0, 1)
		if initials.has(ch):
			failures.append("补给卡首字母重复：%s" % ch)
		initials[ch] = id
	var first := String(picked_offers[0]) if not picked_offers.is_empty() else ""
	if first == "" or not US.choose(first):
		failures.append("满级后的补给卡选不了：%s" % first)
	if paused:
		failures.append("选完补给卡后仍然暂停（会卡死）")
	if US.offering or G.upgrade_pending:
		failures.append("选完补给卡后仍处于等待选择状态")
	G.upgrades.clear()
	G.current_hp = 100
	print("CHECK 全部满级 -> 改出 3 张一次性补给，能选、选完恢复游戏")


func _test_wall_and_gold() -> void:
	G.upgrades.clear()
	G.current_hp = 100
	G.take_base_damage(20)
	var lv0: int = 100 - G.current_hp
	G.current_hp = 100
	G.upgrades["WALL"] = 1
	G.take_base_damage(20)
	var lv1: int = 100 - G.current_hp
	G.current_hp = 100
	G.upgrades["WALL"] = 3
	G.take_base_damage(20)
	var lv3: int = 100 - G.current_hp
	if lv0 != 20 or lv1 != 17 or lv3 != 11:
		failures.append("WALL 减伤不对：无强化 %d / Lv1 %d / Lv3 %d（应为 20/17/11）" % [lv0, lv1, lv3])

	G.current_hp = 100
	G.upgrades.clear()
	G.score = 0
	G.add_score(100)
	var base_score: int = G.score
	G.score = 0
	G.upgrades["GOLD"] = 2
	G.add_score(100)
	var gold_score: int = G.score
	if base_score != 100 or gold_score != 150:
		failures.append("GOLD 加分不对：无强化 %d / Lv2 %d（应为 100/150）" % [base_score, gold_score])
	G.upgrades.clear()
	print("CHECK WALL 减伤 %d/%d/%d、GOLD 加分 %d/%d" % [lv0, lv1, lv3, base_score, gold_score])


func _test_fast_threshold() -> void:
	G.upgrades.clear()
	G.word_combo = 3
	if G.quick_kill_ready(5):
		failures.append("没拿 FAST 也会斩杀")
	G.upgrades["FAST"] = 1
	if G.quick_kill_ready(5):
		failures.append("FAST Lv1 在连击 3 就斩杀了（应该要连击 5）")
	G.word_combo = 5
	if not G.quick_kill_ready(5):
		failures.append("FAST Lv1 连击 5 应该能斩杀")
	G.upgrades["FAST"] = 3
	G.word_combo = 3
	if not G.quick_kill_ready(5):
		failures.append("FAST Lv3 连击 3 应该能斩杀")
	G.word_combo = 0
	G.upgrades.clear()
	print("CHECK FAST 阈值 Lv1=5 / Lv3=3")


func _test_shield_heal() -> void:
	G.upgrades.clear()
	G.current_hp = 50
	G.upgrades["SHIELD"] = 2
	US._on_wave_cleared(1)
	var healed: int = G.current_hp
	if healed != 62:
		failures.append("SHIELD Lv2 每波应该回 12 点（50 -> 62），实际 %d" % healed)
	US.cancel()
	paused = false
	G.current_hp = 100
	G.upgrades.clear()
	print("CHECK SHIELD Lv2 每波回血 50 -> %d" % healed)


## 电弧：以前只是「电掉一部分血」——可这游戏打死敌人全靠打字，血条掉多少孩子根本看不出来，
## 强化拿了像没拿。现在改成直接电死，层数决定电死几只。
## 电弧：只削血、绝不秒杀（以前是 execute() 直接电死，连 BOSS 都是一发电死）
func _test_zap_damages() -> void:
	G.upgrades.clear()
	G.upgrades["ZAP"] = 3
	var a = _spawn("STANDARD", "BAT", Vector2(200, 100))
	var b = _spawn("STANDARD", "CAT", Vector2(240, 140))
	var c = _spawn("STANDARD", "DOG", Vector2(280, 180))
	var before := {b: b.hp, c: c.hp}
	a.typed_kill()
	# Lv3 = 电最近的三只，这里只剩两只可电
	for pair in [b, c]:
		if bool(pair.get("is_dying")) or pair.hp <= 0:
			failures.append("电弧把 %s 秒杀了（电弧只能扣血，人头必须靠打字）" % String(pair.get("word")))
			continue
		var want: int = int(round(float(pair.max_hp) * 0.45))
		var got: int = int(before[pair]) - pair.hp
		if got != want:
			failures.append("电弧 Lv3 应该削掉 45%% 最大血量（%s 掉了 %d，应为 %d）" % [String(pair.get("word")), got, want])
	_clear_enemies()
	G.upgrades.clear()
	print("CHECK ZAP Lv3 只削血 45%%、不秒杀")


## BOSS 更不能被电弧秒：一条电弧只能削掉 18% 最大血量（45% × 0.4）
func _test_zap_boss_not_oneshot() -> void:
	G.upgrades.clear()
	G.upgrades["ZAP"] = 3
	var a = _spawn("STANDARD", "BAT", Vector2(200, 100))
	var boss = _spawn("BOSS", "KING", Vector2(240, 140))
	var hp0: int = boss.hp
	var max0: int = boss.max_hp
	a.typed_kill()
	if bool(boss.get("is_dying")) or boss.hp <= 0:
		failures.append("电弧把 BOSS 秒杀了")
	else:
		var want: int = int(round(float(max0) * 0.45 * 0.4))
		if hp0 - boss.hp != want:
			failures.append("BOSS 电弧伤害不对：掉了 %d（应为最大血量的 18%% = %d）" % [hp0 - boss.hp, want])
	_clear_enemies()
	G.upgrades.clear()
	print("CHECK ZAP 对 BOSS 只削 18%%、不秒杀")


## 电弧不能无限连锁：被电到的不能再触发电弧，否则一敲就清屏
func _test_zap_no_chain() -> void:
	G.upgrades.clear()
	G.upgrades["ZAP"] = 3
	var a = _spawn("STANDARD", "BAT", Vector2(200, 100))
	var b = _spawn("STANDARD", "CAT", Vector2(240, 140))
	var c = _spawn("STANDARD", "DOG", Vector2(260, 160))
	var d = _spawn("STANDARD", "EGG", Vector2(280, 180))
	var e = _spawn("STANDARD", "FOX", Vector2(300, 200))
	var before := {b: b.hp, c: c.hp, d: d.hp, e: e.hp}
	a.typed_kill()
	for other in [b, c, d, e]:
		if bool(other.get("is_dying")):
			failures.append("电弧把 %s 也电死了（只能削血）" % String(other.get("word")))
	# 最近三只（b/c/d）各掉一次 45%，最远的 e 不该被碰到（也不能被连电两次）
	var out_ranges := {b: 0.45, c: 0.45, d: 0.45, e: 0.0}
	var zapped := 0
	for other in [b, c, d, e]:
		var lost: int = int(before[other]) - other.hp
		if lost > 0:
			zapped += 1
		var want: int = int(round(float(other.max_hp) * float(out_ranges[other])))
		if lost != want:
			failures.append("电弧连锁范围/次数不对：%s 掉了 %d（应为 %d）" % [String(other.get("word")), lost, want])
	_clear_enemies()
	G.upgrades.clear()
	print("CHECK ZAP 只电最近的 3 只、不连锁（实际电到 %d 只）" % zapped)


func _test_power_shot() -> void:
	G.upgrades.clear()
	var e = _spawn("TANK", "DOG", Vector2(300, 120))
	var before: int = e.hp
	e.on_typing_hit()
	var chip1: int = before - e.hp
	G.upgrades["POWER"] = 3
	var before3: int = e.hp
	e.on_typing_hit()
	var chip3: int = before3 - e.hp
	if chip1 != 1 or chip3 != 4:
		failures.append("POWER 点射伤害不对：无强化 %d / Lv3 %d（应为 1/4）" % [chip1, chip3])
	_clear_enemies()
	G.upgrades.clear()
	print("CHECK POWER 点射 %d -> %d" % [chip1, chip3])


func _test_time_slow() -> void:
	G.upgrades.clear()
	var base_e = _spawn("STANDARD", "BAT", Vector2(400, 100))
	var y0: float = base_e.position.y
	base_e._process(0.1)
	var base_delta: float = base_e.position.y - y0
	G.upgrades["TIME"] = 2
	var slow_e = _spawn("STANDARD", "BAT", Vector2(500, 100))
	var sy0: float = slow_e.position.y
	slow_e._process(0.1)
	var slow_delta: float = slow_e.position.y - sy0
	if abs(slow_delta - base_delta * 0.78) > 0.6:
		failures.append("TIME Lv2 应该减速 22%%（%.2f vs %.2f）" % [slow_delta, base_delta * 0.78])
	_clear_enemies()
	G.upgrades.clear()
	print("CHECK TIME Lv2 每帧位移 %.2f vs 无强化 %.2f" % [slow_delta, base_delta])


func _test_ice_duration() -> void:
	G.upgrades.clear()
	G.upgrades["ICE"] = 1
	var e1 = _spawn("STANDARD", "BAT", Vector2(600, 100))
	e1._age = 4.0          # Lv1 只冻结 2.5 秒，4 秒后应该恢复正常速度
	var y1: float = e1.position.y
	e1._process(0.1)
	var d1: float = e1.position.y - y1
	G.upgrades["ICE"] = 3   # Lv3 冻结 5 秒，4 秒时还在半速
	var e3 = _spawn("STANDARD", "BAT", Vector2(700, 100))
	e3._age = 4.0
	var y3: float = e3.position.y
	e3._process(0.1)
	var d3: float = e3.position.y - y3
	if d1 <= 0.0 or d3 <= 0.0:
		failures.append("ICE 测位移异常（d1=%.2f d3=%.2f）" % [d1, d3])
	elif abs(d3 - d1 * 0.5) > 0.3:
		failures.append("ICE Lv3 在 4 秒时应该还在半速（%.2f vs %.2f）" % [d3, d1 * 0.5])
	_clear_enemies()
	G.upgrades.clear()
	print("CHECK ICE Lv1 4 秒已解冻 %.2f / Lv3 仍在半速 %.2f" % [d1, d3])
