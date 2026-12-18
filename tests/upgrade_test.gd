extends SceneTree

# 方案 B 回归测试：波间「敲词三选一」+
#  1) 清空一波会弹 3 张卡并暂停，三张卡首字母互不相同
#  2) 把卡片上的英文词敲出来就选中它，游戏恢复、强化生效
#  3) 敲错不算数（清空重来，不选中任何卡）
#  4) 六种强化真的有效果：POWER 加伤、ZAP 溅射、ICE/TIME 减速、FAST 斩杀阈值

var game = null
var G = null
var US = null
var TE = null
var ticks := 0
var phase := "boot"
var failures: Array[String] = []
var offers: Array = []
var type_target := ""
var type_index := 0
var picked_id := ""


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
		TE = game.get_node_or_null("TypingEngine")
		return false
	if TE == null:
		TE = game.get_node_or_null("TypingEngine")

	match phase:
		"boot":
			if ticks < 6:
				return false
			_clear_enemies()
			_test_wave_clear_offers()
			phase = "type_pick"
		"type_pick":
			# 逐帧敲完第一张卡的单词
			if type_index < type_target.length():
				_send_key(type_target[type_index])
				type_index += 1
				return false
			phase = "verify_pick"
		"verify_pick":
			_verify_pick()
			_test_wrong_letter()
			phase = "type_wrong"
		"type_wrong":
			if type_index < type_target.length():
				_send_key(type_target[type_index])
				type_index += 1
				return false
			phase = "verify_wrong"
		"verify_wrong":
			_verify_wrong_letter()
			US.cancel()
			_test_effects()
			_test_mastery_and_rush()
			_finish()
			return true
	return false


func _test_mastery_and_rush() -> void:
	G.upgrades.clear()
	G.upgrades["FAST"] = 3
	G.word_combo = 3
	if not G.quick_kill_ready(5) or G.quick_kill_ready(4):
		failures.append("FAST 必须限长词且在达标连击生效")
	G.upgrades["RUSH"] = 2
	if absf(G.get_fire_rate_multiplier() - 1.25) > 0.001:
		failures.append("弹幕狂热 Lv2 未提升射速 25%")
	G.upgrades["GOLD"] = 2
	G.upgrades["WALL"] = 3
	if absf(G.get_score_multiplier() - 1.5) > 0.001 or absf(G.get_base_damage_multiplier() - 0.55) > 0.001:
		failures.append("金库或铁壁倍率不符")
	G.upgrades["SHIELD"] = 1
	G.current_hp = G.max_hp - 20
	US.enabled = true
	G.advance_wave(true)
	if G.current_hp != G.max_hp - 12:
		failures.append("胜利后护盾未回复 8 HP")
	US.cancel()
	for id in US.DEFS.keys():
		G.upgrades[id] = US.MAX_LEVEL
	G.advance_wave(true)
	if not US.offering or US.offers.size() != 3:
		failures.append("全满级未补足三张补给卡")
	US.cancel()
	G.reset_game_state()
	if not G.upgrades.is_empty():
		failures.append("重开后强化构筑未清零")

func _finish() -> void:
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)


func _send_key(ch: String) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = OS.find_keycode_from_string(ch)
	ev.unicode = ch.unicode_at(0)
	Input.parse_input_event(ev)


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

## 清空一波应该弹卡并暂停（这也是真实玩法里的入口）
func _test_wave_clear_offers() -> void:
	US.enabled = true
	G.upgrades.clear()
	G.wave_target = 3
	G.wave_kills = 3
	G.wave_boss_active = false
	G.register_enemy_killed(true)
	if not US.offering:
		failures.append("清空一波后没有弹出强化卡")
		return
	if not paused:
		failures.append("弹强化卡时游戏没有暂停")
	if not G.upgrade_pending:
		failures.append("upgrade_pending 没有置位，键盘不会去选卡")
	offers = US.offers.duplicate()
	if offers.size() != 3:
		failures.append("卡片数量不是 3：%d" % offers.size())
	var initials := {}
	for id in offers:
		var initial := String(id).substr(0, 1)
		if initials.has(initial):
			failures.append("两张卡首字母相同（%s），敲字母分不清选哪张" % initial)
		initials[initial] = true
	type_target = String(offers[0])
	type_index = 0
	picked_id = type_target
	print("CHECK 清空一波 -> 弹 %d 张卡 %s，游戏已暂停" % [offers.size(), str(offers)])


func _verify_pick() -> void:
	if US.offering:
		failures.append("敲完卡片单词后仍在选卡状态")
	if not G.has_upgrade(picked_id):
		failures.append("敲完卡片单词没有拿到强化 %s" % picked_id)
	if paused:
		failures.append("选完强化后游戏还停着")
	if G.upgrade_pending:
		failures.append("选完强化后 upgrade_pending 没复位")
	print("CHECK 敲 %s -> 选中强化 %s，游戏恢复" % [picked_id, picked_id])


## 敲一个不在任何卡片上的字母：不算选中，也不会卡住
func _test_wrong_letter() -> void:
	G.upgrades.clear()
	US.start_offer()
	if not US.offering:
		failures.append("第二次弹卡失败")
		return
	var used := {}
	for id in US.offers:
		used[String(id).substr(0, 1)] = true
	var wrong := ""
	for ch in ["Q", "W", "X", "Y", "U", "O", "P", "J", "K", "L"]:
		if not used.has(ch):
			wrong = ch
			break
	type_target = wrong
	type_index = 0


func _verify_wrong_letter() -> void:
	if not US.offering:
		failures.append("敲了无关字母却退出了选卡")
	if String(TE.current_input) != "":
		failures.append("敲错字母后输入没有清空：%s" % String(TE.current_input))
	print("CHECK 敲无关字母「%s」不选中任何卡，输入已清空" % type_target)


func _test_effects() -> void:
	US.enabled = false
	G.upgrades.clear()
	_clear_enemies()

	# POWER：每敲一个字母的伤害翻倍
	var e = _spawn("TANK", "ROCK", Vector2(220, 220))
	var hp0: int = e.hp
	G.add_upgrade("POWER")
	e.on_typing_hit()
	if hp0 - e.hp != 2:
		failures.append("POWER 没让点射伤害翻倍（%d -> %d）" % [hp0, e.hp])
	_clear_enemies()

	# ZAP：打掉一只时给最近的另一只来一下
	var victim = _spawn("TANK", "ROCK", Vector2(240, 220))
	var victim_hp0: int = victim.hp
	# SCOUT 有 20% 闪避，用 STANDARD 当凶手，别把闪避当成 ZAP 失效
	var killer = _spawn("STANDARD", "ZAP", Vector2(200, 220))
	G.add_upgrade("ZAP")
	# artillery=false：炮火那条路有限流和大面积折扣，这里只想测 ZAP
	killer.take_damage(999, false)
	if victim.hp >= victim_hp0:
		failures.append("ZAP 击杀后没电到最近的敌人（%d -> %d）" % [victim_hp0, victim.hp])
	_clear_enemies()

	# FAST：连击够了，4 字母以上的词少敲最后一个字母也算打对
	G.upgrades.clear()
	G.word_combo = 0
	if G.quick_kill_ready(5):
		failures.append("没拿 FAST 也能斩杀")
	G.add_upgrade("FAST")
	G.word_combo = G.QUICK_KILL_COMBO
	if not G.quick_kill_ready(5):
		failures.append("FAST 在连击达标时没生效")
	if G.quick_kill_ready(3):
		failures.append("FAST 对 3 字母的短词也生效了（应该只对 4 字母以上）")

	# ICE / TIME：同类型敌人走同样时间，位移应该按比例变小
	G.upgrades.clear()
	var base_e = _spawn("SCOUT", "RUN", Vector2(200, 100))
	var y0: float = base_e.position.y
	base_e._process(0.1)
	var base_delta: float = base_e.position.y - y0

	G.add_upgrade("ICE")
	var ice_e = _spawn("SCOUT", "RUN", Vector2(300, 100))
	var ice_y0: float = ice_e.position.y
	ice_e._process(0.1)
	var ice_delta: float = ice_e.position.y - ice_y0
	if abs(ice_delta - base_delta * 0.5) > 0.6:
		failures.append("ICE 没让新生敌人减速一半（%.2f vs %.2f）" % [ice_delta, base_delta * 0.5])

	G.upgrades.clear()
	G.add_upgrade("TIME")
	var time_e = _spawn("SCOUT", "RUN", Vector2(400, 100))
	var time_y0: float = time_e.position.y
	time_e._process(0.1)
	var time_delta: float = time_e.position.y - time_y0
	if abs(time_delta - base_delta * 0.85) > 0.6:
		failures.append("TIME 没让敌人整体减速 15%%（%.2f vs %.2f）" % [time_delta, base_delta * 0.85])
	_clear_enemies()
	G.upgrades.clear()
	print("CHECK 六种强化效果均生效")
