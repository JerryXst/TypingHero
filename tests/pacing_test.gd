extends SceneTree

# 节奏回归测试：波次长度、波次主题（急速/装甲/蜂群/精英）、主题对角色的影响
# 目标：一局 4~5 分钟、每波 20~30 秒，并且每波长得不一样，不再是一路匀速刷怪

var G = null
var failures: Array[String] = []
var ticks := 0
var done := false


func _process(_delta: float) -> bool:
	ticks += 1
	if G == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		_run()
		done = true
	if done:
		if failures.is_empty():
			print("TEST: PASS")
		else:
			for f in failures:
				print("TEST: FAIL - ", f)
		quit(0 if failures.is_empty() else 1)
		return true
	return false


func _fail(msg: String) -> void:
	failures.append(msg)


func _run() -> void:
	_check_wave_target()
	_check_modifier_rolls()
	_check_modifier_effects()
	_check_wave_stats()


# 1) 波目标：6~11 只，随波次增长，不下降
func _check_wave_target() -> void:
	G.wave_modifier = "NORMAL"
	var prev := 0
	for w in range(1, 21):
		var t: int = G.wave_target_for(w)
		if t < 3 or t > G.WAVE_TARGET_CAP:
			_fail("第 %d 波目标越界：%d" % [w, t])
		if t < prev:
			_fail("第 %d 波目标比上一波少：%d < %d" % [w, t, prev])
		prev = t
	print("TEST: 波目标 1..20 = ", range(1, 21).map(func(w): return G.wave_target_for(w)))


# 2) 主题轮换：第一波常规、之后不连续重复、BOSS 波固定常规
func _check_modifier_rolls() -> void:
	G.current_wave = 1
	G._roll_wave_modifier()
	if G.wave_modifier != "NORMAL":
		_fail("第一波应该是常规波，实际 %s" % G.wave_modifier)

	var seen := {}
	var last := ""
	var repeats := 0
	G.current_wave = 2
	for i in range(300):
		G._roll_wave_modifier()
		seen[G.wave_modifier] = true
		if last != "" and G.wave_modifier == last:
			repeats += 1
		last = G.wave_modifier
	if seen.size() < 4:
		_fail("主题种类太少：%s" % str(seen.keys()))
	if repeats > 0:
		_fail("连续两波主题重复 %d 次" % repeats)

	G.current_wave = G.BOSS_BATTLE_EVERY
	G._roll_wave_modifier()
	if G.wave_modifier != "NORMAL":
		_fail("BOSS 波不该再叠主题，实际 %s" % G.wave_modifier)
	print("TEST: 主题池 = ", str(seen.keys()))


# 3) 主题真的要作用到敌人身上：装甲更硬更慢、急速更快更脆
func _check_modifier_effects() -> void:
	var normal := _probe("NORMAL")
	var armor := _probe("ARMOR")
	var rush := _probe("RUSH")
	var swarm := _probe("SWARM")
	print("TEST: normal=", normal, " armor=", armor, " rush=", rush, " swarm=", swarm)
	if armor.hp <= normal.hp:
		_fail("装甲波血量没变厚：%d vs %d" % [armor.hp, normal.hp])
	if armor.speed >= normal.speed:
		_fail("装甲波速度没变慢：%.1f vs %.1f" % [armor.speed, normal.speed])
	if rush.speed <= normal.speed:
		_fail("急速波速度没变快：%.1f vs %.1f" % [rush.speed, normal.speed])
	if rush.hp >= normal.hp:
		_fail("急速波没变脆：%d vs %d" % [rush.hp, normal.hp])
	if swarm.hp >= normal.hp:
		_fail("蜂群波没变脆：%d vs %d" % [swarm.hp, normal.hp])
	# BOSS 不吃主题：两种主题下血量必须一样
	var boss_armor := _probe("ARMOR", "BOSS")
	var boss_normal := _probe("NORMAL", "BOSS")
	if boss_armor.hp != boss_normal.hp:
		_fail("BOSS 不该受波次主题影响：%d vs %d" % [boss_armor.hp, boss_normal.hp])


func _probe(mod: String, type: String = "STANDARD") -> Dictionary:
	G.wave_modifier = mod
	var e = load("res://scenes/Enemy.tscn").instantiate()
	e.setup(type)
	e.apply_difficulty(1.0)
	var r := {"hp": int(e.max_hp), "speed": float(e.speed)}
	e.free()
	return r


# 4) 波内统计：本波得分 = 总分 - 波开始分；换波时清零
func _check_wave_stats() -> void:
	G.wave_modifier = "NORMAL"
	G.elapsed_time = 120.0
	G.score = 500
	G._reset_wave_stats()
	G.score = 560
	if G.current_wave_score() != 60:
		_fail("本波得分算错：%d" % G.current_wave_score())
	G.elapsed_time = 145.5
	if absf(G.current_wave_seconds() - 25.5) > 0.01:
		_fail("本波用时应为 25.5s，实际 %.2f" % G.current_wave_seconds())
	G.wave_best_combo = 0
	G.word_combo = 4
	G.score += 10
	G.register_word_hit()
	if G.wave_best_combo < 4:
		_fail("本波最高连击没记录：%d" % G.wave_best_combo)
