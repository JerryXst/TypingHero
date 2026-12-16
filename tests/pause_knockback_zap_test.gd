extends SceneTree

# 三项回归（对着用户报的三个 bug）：
#  1) PAUSE 之后敌人和侧栏道具必须**真的**停住。
#     根因：GameUI 根部以前是 PROCESS_MODE_ALWAYS，敌人/道具是它的子节点，一起继承了
#     ALWAYS，于是暂停面板挂着、战场照常往下掉。
#  2) 逐字母击退不能把敌人顶出战场顶部。
#     根因：击退直接给速度，还随「点射」强化和「力量」技能翻倍，叠满时每个字母顶回
#     300+ 设计像素，长词敲到第三个字母就飞出屏幕。
#  3) 电弧只削血、绝不秒杀：1 血的敌人、满血的 BOSS 都电不死。

const CANVAS := 2.0

var game = null
var G = null
var failures: Array[String] = []
var ticks := 0
var stage := 0
var until := 0
var enemy = null
var item = null
var y_enemy_paused := 0.0
var y_item_paused := 0.0
var y_enemy_resume := 0.0


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		return false
	if ticks < 10:
		return false

	if stage == 0:
		_start_pause_case()
		stage = 1
		until = ticks + 30
		return false

	if stage == 1 and ticks >= until:
		_check_pause_case()
		G.set_paused(false)
		stage = 2
		until = ticks + 30
		return false

	if stage == 2 and ticks >= until:
		_check_resume_case()
		stage = 3
		return false

	if stage == 3:
		_clear_enemies()
		_test_knockback_typing()
		_test_knockback_near_top()
		_test_zap_never_kills()
		_finish()
		return true
	return false


func _finish() -> void:
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)


# ---------------------------------------------------------------- 1) 暂停

func _start_pause_case() -> void:
	_clear_enemies()
	enemy = _spawn_enemy("STANDARD", "DOG", Vector2(400, 300))
	item = _spawn_word_item("HEAL", 120.0)
	if game.process_mode != Node.PROCESS_MODE_PAUSABLE:
		failures.append("GameUI 根部不是可暂停模式（子节点会继承 ALWAYS，暂停就失灵了）")
	G.set_paused(true)
	if not paused:
		failures.append("Global.set_paused(true) 没有真的暂停场景树")
	y_enemy_resume = enemy.position.y
	y_enemy_paused = enemy.position.y
	y_item_paused = item.position.y


func _check_pause_case() -> void:
	if not is_instance_valid(enemy) or not is_instance_valid(item):
		failures.append("暂停期间敌人/道具被销毁了，测不出来")
		return
	var enemy_shift: float = enemy.position.y - y_enemy_paused
	var item_shift: float = item.position.y - y_item_paused
	if absf(enemy_shift) > 0.01:
		failures.append("暂停中敌人仍在移动（%.2f 像素）" % enemy_shift)
	if absf(item_shift) > 0.01:
		failures.append("暂停中侧栏道具词仍在移动（%.2f 像素）" % item_shift)
	print("CHECK 暂停：敌人位移 %.2f / 道具位移 %.2f" % [enemy_shift, item_shift])


func _check_resume_case() -> void:
	if not is_instance_valid(enemy):
		failures.append("解除暂停后敌人不见了，测不出来")
		return
	var shift: float = enemy.position.y - y_enemy_resume
	if shift <= 0.5:
		failures.append("解除暂停后敌人没继续下落（%.2f 像素）—— 说明是敌人被别的逻辑卡死，不是暂停" % shift)
	print("CHECK 解除暂停：敌人继续下落 %.2f 像素" % shift)


# ---------------------------------------------------------------- 2) 击退

## 最坏情况：点射 Lv3 + 力量技能（击退翻倍），连敲 6 个字母
func _test_knockback_typing() -> void:
	G.upgrades.clear()
	G.active_skills.clear()
	G.upgrades["POWER"] = 3
	G.active_skills["POWER"] = true
	var e = _spawn_enemy("STANDARD", "ELEPHANT", Vector2(420, 700))
	var top: float = e.knockback_top_limit()
	var y0: float = e.position.y
	var worst_single := 0.0
	for i in range(6):
		var before: float = e.position.y
		e.on_typing_hit()
		e._process(0.05)
		worst_single = maxf(worst_single, before - e.position.y)
	if e.position.y < top - 0.5:
		failures.append("击退越过顶部上限（y=%.1f < %.1f）" % [e.position.y, top])
	var total: float = y0 - e.position.y
	if total > 45.0 * CANVAS + 3.0:
		failures.append("6 个字母总击退太远：%.1f 像素（应 ≤ %.1f）" % [total, 45.0 * CANVAS])
	if worst_single > 26.0 * CANVAS + 3.0:
		failures.append("单个字母击退太远：%.1f 像素（应 ≤ %.1f）" % [worst_single, 26.0 * CANVAS])
	if worst_single < 4.0:
		failures.append("单个字母几乎不击退（%.1f 像素），打击感没了" % worst_single)
	print("CHECK 击退：单字母 %.1f / 6 字母合计 %.1f（上限 %.1f）" % [worst_single, total, 45.0 * CANVAS])
	G.upgrades.clear()
	G.active_skills.clear()


## 已经贴到顶部附近的敌人，继续敲也不能被顶出画面
func _test_knockback_near_top() -> void:
	G.upgrades.clear()
	G.active_skills.clear()
	G.upgrades["POWER"] = 3
	G.active_skills["POWER"] = true
	var e = _spawn_enemy("STANDARD", "ELEPHANT", Vector2(500, 130))
	var top: float = e.knockback_top_limit()
	for i in range(5):
		e.on_typing_hit()
		e._process(0.02)
	if e.position.y < top - 0.5:
		failures.append("顶部附近的敌人被击退越线（y=%.1f < %.1f）" % [e.position.y, top])
	if e.position.y <= 0.0:
		failures.append("敌人被击退出画面了（y=%.1f）" % e.position.y)
	print("CHECK 顶部敌人击退后 y=%.1f（地板线 %.1f）" % [e.position.y, top])
	G.upgrades.clear()
	G.active_skills.clear()


# ---------------------------------------------------------------- 3) 电弧

func _test_zap_never_kills() -> void:
	G.upgrades.clear()
	# 1 点血的普通怪：电弧也不能补刀
	var low = _spawn_enemy("STANDARD", "CAT", Vector2(420, 300))
	low.hp = 1
	low.take_zap_damage(3)
	if bool(low.get("is_dying")) or low.hp <= 0:
		failures.append("电弧补刀打死了 1 血的敌人（只能削血）")
	elif low.hp != 1:
		failures.append("电弧对 1 血敌人都扣了血（hp=%d）" % low.hp)

	# 满血 BOSS：一发电弧只能削掉 18% 最大血量
	var boss = _spawn_enemy("BOSS", "KING", Vector2(520, 400))
	var hp0: int = boss.hp
	var max0: int = boss.max_hp
	boss.take_zap_damage(3)
	if bool(boss.get("is_dying")) or boss.hp <= 0:
		failures.append("电弧把 BOSS 秒杀了")
	else:
		var want: int = int(round(float(max0) * 0.45 * 0.4))
		if hp0 - boss.hp != want:
			failures.append("BOSS 电弧伤害不对：掉了 %d（应为 %d）" % [hp0 - boss.hp, want])

	# 三档电弧都必须「削得动血、但绝不秒杀」
	for lv in [1, 2, 3]:
		var e = _spawn_enemy("STANDARD", "DOG", Vector2(600, 500))
		var before: int = e.hp
		e.take_zap_damage(lv)
		if bool(e.get("is_dying")) or e.hp <= 0:
			failures.append("电弧 Lv%d 秒杀了满血敌人" % lv)
		elif e.hp >= before:
			failures.append("电弧 Lv%d 一点血都没削（强化无感）" % lv)
	print("CHECK 电弧：1 血怪不补刀 / BOSS 只削 18%% / 三档都不秒杀")
	_clear_enemies()
	G.upgrades.clear()


# ---------------------------------------------------------------- 工具

func _clear_enemies() -> void:
	for n in get_nodes_in_group("enemies"):
		if is_instance_valid(n):
			n.remove_from_group("enemies")
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.queue_free()


func _spawn_enemy(enemy_type: String, word: String, pos: Vector2):
	var middle_panel = game.get_node("HBoxContainer/MiddlePanel")
	var e = load("res://scenes/Enemy.tscn").instantiate()
	e.setup(enemy_type)
	e.set_word_data({"w": word, "cn": "测试", "s": "Test " + word + ".", "tier": 1, "e": "🧪"})
	middle_panel.add_child(e)
	e.position = pos
	return e


func _spawn_word_item(text: String, y: float):
	var left_panel = game.get_node("HBoxContainer/LeftPanel")
	var item_node = load("res://scenes/WordItem.tscn").instantiate()
	left_panel.add_child(item_node)
	item_node.setup({"text": text, "translation": "治疗", "id": 9001, "type": "skill", "speed": 120.0})
	item_node.position = Vector2(40, y)
	return item_node
