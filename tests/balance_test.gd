extends SceneTree

# 平衡回归测试：炮火只能打残、打对单词才能秒杀、连击累加
# 目标：孩子不读单词就过不了关，但敲错字母不给惩罚（只有漏怪断连击）

var done := false
var failures: Array[String] = []
var G = null

const ENEMY_PATH := "res://scenes/Enemy.tscn"


func _process(_delta: float) -> bool:
	if done:
		return true
	done = true
	G = root.get_node_or_null("/root/Global")
	if G == null:
		return true

	_test_artillery_cannot_kill()
	_test_typing_one_shots()
	_test_combo()

	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit()
	return true


## 模拟 PISTOL 连打 12 秒（约等于敌人从顶部走到底部的时间），STANDARD 必须活着
func _test_artillery_cannot_kill() -> void:
	var e = load(ENEMY_PATH).instantiate()
	root.add_child(e)
	e.setup("STANDARD")
	var hp0: int = e.hp
	# PISTOL: 5 伤害 / 2 发每秒，持续 12 秒
	var t := 0.0
	var shots := 0
	while t < 12.0:
		e._last_artillery_ms = -999999  # 让每发都通过限流检查
		e.take_damage(5)
		t += 0.5
		shots += 1
	print("CHECK 炮火 12 秒：初始 hp=%d 开火 %d 次 剩余 hp=%d" % [hp0, shots, e.hp])
	if e.hp <= 0 or bool(e.get("is_dying")):
		failures.append("炮火 12 秒就能打死 STANDARD，打字不再是主力")
	if e.hp >= hp0:
		failures.append("炮火完全没造成伤害，玩家会觉得武器是坏的")
	# 但确实要能磨血（伤害可见）
	var dealt: int = hp0 - int(e.hp)
	print("CHECK 炮火削掉的血量 = %d / %d（%.0f%%）" % [dealt, hp0, 100.0 * dealt / hp0])
	e.queue_free()


## 打对一个整词 = 瞬间秒杀，不管敌人还剩多少血
func _test_typing_one_shots() -> void:
	var e = load(ENEMY_PATH).instantiate()
	root.add_child(e)
	e.setup("TANK")
	e.set_word_data({"w": "ROCK", "cn": "岩石", "s": "The rock is hard.", "tier": 1})
	print("CHECK TANK 满血 hp=%d，打对整词后：" % e.hp)
	e.typed_kill()
	if not bool(e.get("is_dying")):
		failures.append("打对整词后 TANK 没被秒杀")
	e.queue_free()


## 连击：连续打对应该累加，漏怪归零
func _test_combo() -> void:
	G.word_combo = 0
	G.best_combo = 0
	var bonus_total := 0
	for i in range(3):
		var e = load(ENEMY_PATH).instantiate()
		root.add_child(e)
		e.setup("STANDARD")
		e.set_word_data({"w": "CAT", "cn": "猫", "s": "The cat naps.", "tier": 1})
		bonus_total += G.register_word_hit()
		e.queue_free()
	print("CHECK 连击=%d 最高=%d 奖励分合计=%d" % [G.word_combo, G.best_combo, bonus_total])
	if G.word_combo != 3:
		failures.append("连打 3 只是 %d 连击" % G.word_combo)
	if bonus_total <= 0:
		failures.append("连击没有奖励分，缺少正反馈")
	G.break_combo()
	print("CHECK 断连击后 combo=%d" % G.word_combo)
	if G.word_combo != 0:
		failures.append("漏怪后连击没归零")
	G.word_combo = 0
	G.best_combo = 0
