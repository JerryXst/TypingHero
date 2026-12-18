extends SceneTree

## 自由选目标 + 道具真的生效：用户报的三个 bug 的回归测试。
##
## 1. 场上有 STUDENT 和 SHE 时，敲 S-H-E 必须打死 SHE（以前会被拽去匹配 STUDENT，H 直接被吞掉）
## 2. 打死 SHE 不能连带把别的词也打掉；同一个词敲完只死一只
## 3. 场上敌人和左边道具词同前缀时，道具词照样能敲完并生效（以前永远敲不进去）

var game = null
var G = null
var US = null
var WM = null
var TE = null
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
		TE = game.get_node("TypingEngine")
		WM = game.get_node("WordManager")
		return false
	if ticks < 8:
		return false
	_run_checks()
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for failure in failures:
			print("TEST: FAIL - ", failure)
	quit(0 if failures.is_empty() else 1)
	return true


func _run_checks() -> void:
	US.enabled = false
	game.get_node("EnemySpawner").spawn_timer.stop()
	WM.timer_left.stop()
	WM.timer_right.stop()
	upgrades_reset()
	_test_pick_shorter_word()
	_test_one_enemy_per_word()
	_test_side_word_with_enemy_same_prefix()
	_test_prefix_collision_confirm_short()
	_test_prefix_collision_type_long()
	_test_zap_damages_only()
	_test_power_upgrade_pushes_target()
	_test_skill_hud_shows_effect()
	_test_full_word_mastery_for_assist_kill()
	_test_upgrade_offer_clears_stale_input()


func upgrades_reset() -> void:
	G.upgrades.clear()
	G.word_combo = 0


func _spawn_enemy(word: String, y: float = 180.0):
	var enemy = load("res://scenes/Enemy.tscn").instantiate()
	enemy.setup("STANDARD")
	enemy.set_word_data({"w": word, "cn": "测试", "s": "Test " + word + ".", "tier": 1, "e": "🧪"})
	game.get_node("HBoxContainer/MiddlePanel").add_child(enemy)
	enemy.position = Vector2(220, y)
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


func _send_space() -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_SPACE
	TE._unhandled_input(event)


func _alive(enemy) -> bool:
	return is_instance_valid(enemy) and not bool(enemy.get("is_dying")) and not enemy.is_queued_for_deletion()


# ---------------------------------------------------------------- 具体用例


## 用户截图里的那一局：STUDENT 更靠近基地，SHE 在上边。
## 敲 S-H-E 必须打死 SHE——以前 S 一按下就锁到 STUDENT，H 被当成打错吞掉。
func _test_pick_shorter_word() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	var student = _spawn_enemy("STUDENT", 500.0)
	var she = _spawn_enemy("SHE", 200.0)
	_type("SHE")
	if _alive(she):
		_fail("敲完 SHE 却没打死 SHE（自由选目标失效）")
	if not _alive(student):
		_fail("敲 SHE 却把 STUDENT 也打掉了（串杀）")
	if TE.current_input != "":
		_fail("打完一个词后输入框没清空：%s" % TE.current_input)
	_clear_enemies()


## 场上两只同词的敌人：敲一次只应该死一只
func _test_one_enemy_per_word() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	var first = _spawn_enemy("CAT", 400.0)
	var second = _spawn_enemy("CAT", 200.0)
	_type("CAT")
	var dead := 0
	if not _alive(first):
		dead += 1
	if not _alive(second):
		dead += 1
	if dead != 1:
		_fail("一个词应该只打死一只敌人，实际死了 %d 只" % dead)
	_clear_enemies()


## 敌人和左侧道具词同前缀：道具词必须还能敲完并生效
func _test_side_word_with_enemy_same_prefix() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	var enemy = _spawn_enemy("SHE", 200.0)
	WM.active_words_left.append({"id": 9001, "spawn_order": 9001, "text": "SHIELD", "type": "SKILL"})
	_type("SHIELD")
	if not G.has_skill("SHIELD"):
		_fail("敲完 SHIELD 没有激活护盾（左侧道具词仍然被敌人抢输入）")
	if not _alive(enemy):
		_fail("敲 SHIELD 时把 SHE 一起打掉了")
	if not WM.active_words_left.is_empty():
		_fail("道具词被敲完后没有从左侧移除")
	G.active_skills.clear()
	_clear_enemies()


## PEN / PENCIL 同时在场上：敲完 PEN 先不杀，空格确认才杀短词
func _test_prefix_collision_confirm_short() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	var pen = _spawn_enemy("PEN", 500.0)
	var pencil = _spawn_enemy("PENCIL", 200.0)
	_type("PEN")
	if not G.typing_pending_exact:
		_fail("PEN 是 PENCIL 的前缀时应该进入「待确认」状态")
	if not _alive(pen):
		_fail("待确认状态下不该直接杀掉短词")
	if not String(game.input_label.text).contains("空格"):
		_fail("待确认时输入框没有提示「空格确认」")
	_send_space()
	if _alive(pen):
		_fail("按空格确认后短词 PEN 应该被消灭")
	if not _alive(pencil):
		_fail("确认短词时不该连带打死 PENCIL")
	_clear_enemies()


## 同一个局面继续敲字母：应该走长词 PENCIL
func _test_prefix_collision_type_long() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	var pen = _spawn_enemy("PEN", 500.0)
	var pencil = _spawn_enemy("PENCIL", 200.0)
	_type("PENCIL")
	if _alive(pencil):
		_fail("敲完 PENCIL 却没打死 PENCIL")
	if not _alive(pen):
		_fail("敲 PENCIL 过程中把 PEN 提前打掉了")
	_clear_enemies()


## 「连锁电弧」：只削血、绝不秒杀
## 以前是直接电死（连 BOSS 都一发电死），拿了这个强化整局就结束了
func _test_zap_damages_only() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	G.add_upgrade("ZAP")
	var victim = _spawn_enemy("DOG", 200.0)
	var target = _spawn_enemy("CAT", 400.0)
	var max0: int = victim.max_hp
	var hp0: int = victim.hp
	_type("CAT")
	if _alive(target):
		_fail("主目标 CAT 没被打死")
	if not _alive(victim):
		_fail("电弧把旁边的敌人秒杀了（电弧只能削血，人头必须靠打字）")
		_clear_enemies()
		return
	var lost: int = hp0 - victim.hp
	var want: int = int(round(float(max0) * 0.25))
	if lost != want:
		_fail("电弧 Lv1 应该削掉 25%% 最大血量：掉了 %d（应为 %d）" % [lost, want])
	_clear_enemies()


## 「点射击退」：每敲一个字母要把目标往上顶
func _test_power_upgrade_pushes_target() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	var enemy = _spawn_enemy("BAG", 200.0)
	_send_key("B")
	if absf(enemy.knockback_velocity.y) < 10.0:
		_fail("敲一个字母没有产生击退（knockback_velocity=%s）" % str(enemy.knockback_velocity))
	var base_push: float = absf(enemy.knockback_velocity.y)
	upgrades_reset()
	G.add_upgrade("POWER")
	G.add_upgrade("POWER")
	G.add_upgrade("POWER")
	enemy.knockback_velocity = Vector2.ZERO
	_send_key("A")
	if absf(enemy.knockback_velocity.y) <= base_push:
		_fail("点射 Lv3 的击退没有比基础更强（%.1f vs %.1f）" % [absf(enemy.knockback_velocity.y), base_push])
	_clear_enemies()


## 左侧道具生效时，HUD 上必须写出来是什么效果、还剩几秒
func _test_skill_hud_shows_effect() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	# 技能是开局注册好的（active_skills 里先占位），这里按真实路径：敲左侧道具词
	G.active_skills["SPEED"] = false
	WM.active_words_left.append({"id": 9002, "spawn_order": 9002, "text": "SPEED", "type": "SKILL"})
	_type("SPEED")
	if not G.has_skill("SPEED"):
		_fail("敲完 SPEED 没有激活加速")
		return
	var lines: PackedStringArray = G.get_active_effect_lines()
	if lines.is_empty():
		_fail("激活技能后「生效中」列表是空的")
		return
	if not String(lines[0]).contains("射速"):
		_fail("生效中列表没写清效果：%s" % str(lines))
	if not String(game.skill_label.text).contains("射速"):
		_fail("HUD 上没有显示生效中的效果：%s" % game.skill_label.text)
	G.active_skills.clear()


func _fail(message: String) -> void:
	failures.append(message)


## 波末弹「三选一」时，手里敲到一半的字母必须被清掉：
## 不清的话，卡面词接在旧字母后面永远对不上前缀，卡选不了，游戏就一直卡在暂停。
func _test_full_word_mastery_for_assist_kill() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	G.upgrades["FAST"] = 3
	G.word_combo = 3
	var target = _spawn_enemy("PLANE", 200.0)
	var wounded = _spawn_enemy("BAT", 300.0)
	wounded.hp = maxi(1, int(ceil(wounded.max_hp * 0.4)))
	_type("PLAN")
	if not _alive(wounded):
		_fail("FAST 在长词前缀阶段就辅助击杀，破坏完整拼写学习")
	_type("E")
	if _alive(wounded):
		_fail("完整拼出长词后未触发半血小怪助攻")
	if not bool(target.get("is_dying")):
		_fail("主目标没有因完整拼写被击败")
	_clear_enemies()

func _test_upgrade_offer_clears_stale_input() -> void:
	_clear_enemies()
	_clear_active_words()
	upgrades_reset()
	_spawn_enemy("BAG", 200.0)
	_send_key("B")
	US.start_offer()
	if not US.offering:
		_fail("强化卡没有弹出来")
		return
	if TE.current_input != "":
		_fail("弹强化卡时没有清掉手上的半截输入：%s" % TE.current_input)
	var picked := String(US.offers[0])
	_type(picked)
	if not G.has_upgrade(picked):
		_fail("敲卡面词没选中强化：%s" % picked)
	if US.offering:
		_fail("选完卡后强化界面没关，游戏会卡在暂停")
		US.cancel()
	_clear_enemies()
