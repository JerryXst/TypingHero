extends SceneTree

# 敌人推进速度回归测试。
#
# 目标用户是「键盘都还不熟」的小朋友：读一个词、再低头找键，一个 4 字母的词
# 至少要 4~6 秒。所以不只是「看起来慢」，要断言真实的秒数预算：
#
#   预算 = (面板底部 - 出生点) / 敌人每帧位移
#
# 断言内容：
#   1) 最坏情况（后期难度 + 急速波 + 最短词）下，最快的敌人也有足够秒数读完敲完
#   2) 每个字母能分到的秒数够用（按 3 字母短词算，最抠的那种情况）
#   3) 长词确实比短词走得慢（ELEPHANT 不该和 CAT 一样快）
#   4) 开局前 60 秒比后期慢（新手减速真的生效）
#   5) 全局油门生效：所有敌人都比「未经减速的类型基础值」慢
#
# 运行：
#   Godot --headless --path . --script res://tests/speed_test.gd

## 最坏情况下，最快敌人从出生到压到底线至少要有的秒数
const MIN_TOTAL_BUDGET := 7.0
## 每个字母平均能分到的秒数（含读词 + 找键）
const MIN_SECONDS_PER_LETTER := 1.9
## 后期最坏情况（难度倍率 × 急速波）下，任何敌人每帧位移的上限（像素/秒）
const MAX_FALL_SPEED := 130.0

var G = null
var failures: Array[String] = []
var ticks := 0
var done := false
var game = null


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		# headless 下窗口尺寸默认是 0，先给画布尺寸再挂场景，布局才算得出来
		root.size = Vector2i(2304, 1296)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		return false
	ticks += 1
	if ticks < 4:
		# 等 MainGame 完成布局，才量得到真实的面板高度
		return false
	if not done:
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
	var panel_bottom := _panel_bottom()
	if panel_bottom <= 200.0:
		_fail("量不到战场高度（%.0f），无法判断速度预算" % panel_bottom)
		return
	print("TEST: 战场高度 = %.0f，出生点 y = %.0f" % [panel_bottom, 104.0 * G.CANVAS_SCALE])

	_check_worst_case(panel_bottom)
	_check_word_length(panel_bottom)
	_check_rookie(panel_bottom)
	_check_global_scale(panel_bottom)


func _panel_bottom() -> float:
	var panel = game.get_node_or_null("HBoxContainer/MiddlePanel")
	if panel == null:
		return 0.0
	return panel.size.y


## 造一只敌人，返回它的每帧位移（像素/秒）
func _fall_speed(type: String, word: String, modifier: String, elapsed: float, diff: float) -> float:
	var saved_mod: String = G.wave_modifier
	var saved_time: float = G.elapsed_time
	G.wave_modifier = modifier
	G.elapsed_time = elapsed
	var e = load("res://scenes/Enemy.tscn").instantiate()
	e.setup(type)
	e.apply_difficulty(diff)
	if word != "":
		e.set_word_data({"w": word, "cn": "测试", "s": "", "tier": 1, "e": ""})
	var result := float(e.fall_step())
	var raw := float(e.speed)
	e.free()
	G.wave_modifier = saved_mod
	G.elapsed_time = saved_time
	if word == "":
		pass
	return result


func _check_worst_case(panel_bottom: float) -> void:
	# 后期最坏情况：难度倍率吃满（1.75）+ 急速波 + 3 字母最短词
	for type in G.GameConfig.ENEMY_TYPES.keys():
		if type == "BOSS":
			continue
		var px_per_sec := _fall_speed(String(type), "CAT", "RUSH", 400.0, 1.75)
		var travel: float = panel_bottom - 18.0 - 104.0 * G.CANVAS_SCALE
		var seconds: float = travel / maxf(px_per_sec, 0.01)
		print("TEST: %s 最坏情况 = %.1f px/s → %.1fs、每字母 %.2fs" % [
			type, px_per_sec, seconds, seconds / 3.0])
		if px_per_sec > MAX_FALL_SPEED:
			_fail("%s 后期太快：%.1f px/s（上限 %.0f）" % [type, px_per_sec, MAX_FALL_SPEED])
		if seconds < MIN_TOTAL_BUDGET:
			_fail("%s 从出生到压到底线只有 %.1fs（至少要 %.1fs）" % [type, seconds, MIN_TOTAL_BUDGET])
		if seconds / 3.0 < MIN_SECONDS_PER_LETTER:
			_fail("%s 每个字母只分到 %.2fs（至少要 %.2fs）" % [
				type, seconds / 3.0, MIN_SECONDS_PER_LETTER])


func _check_word_length(panel_bottom: float) -> void:
	var short_px := _fall_speed("STANDARD", "CAT", "NORMAL", 400.0, 1.0)
	var long_px := _fall_speed("STANDARD", "ELEPHANT", "NORMAL", 400.0, 1.0)
	print("TEST: 3 字母 %.1f px/s vs 8 字母 %.1f px/s" % [short_px, long_px])
	if long_px >= short_px:
		_fail("长词没有变慢：%.1f vs %.1f" % [long_px, short_px])
	# 长词不能反而变快，但也不必和短词一样抠：只要总预算和每字母预算都够用就行
	var long_total := panel_bottom / long_px
	var long_per_letter := long_total / 8.0
	print("TEST: 8 字母词总预算 %.1fs、每字母 %.2fs" % [long_total, long_per_letter])
	if long_total < 12.0:
		_fail("8 字母词总预算只有 %.1fs（至少要 12s）" % long_total)
	if long_per_letter < 2.0:
		_fail("8 字母词每字母只有 %.2fs（至少要 2.0s）" % long_per_letter)


func _check_rookie(panel_bottom: float) -> void:
	var early_px := _fall_speed("SCOUT", "CAT", "NORMAL", 2.0, 1.0)
	var later_px := _fall_speed("SCOUT", "CAT", "NORMAL", 200.0, 1.0)
	print("TEST: 开局 2s 时 %.1f px/s vs 200s 时 %.1f px/s" % [early_px, later_px])
	if early_px >= later_px:
		_fail("开局新手减速没生效：%.1f vs %.1f" % [early_px, later_px])
	var early_seconds: float = (panel_bottom - 18.0 - 104.0 * G.CANVAS_SCALE) / early_px
	print("TEST: 开局最快的敌人也有 %.1fs 预算" % early_seconds)
	if early_seconds < 10.0:
		_fail("开局最快敌人只有 %.1fs 预算（至少要 10s）" % early_seconds)


func _check_global_scale(panel_bottom: float) -> void:
	# 全局油门必须真的比类型表里的原始值慢
	var saved_mod: String = G.wave_modifier
	var saved_time: float = G.elapsed_time
	G.wave_modifier = "NORMAL"
	G.elapsed_time = 400.0
	for type in G.GameConfig.ENEMY_TYPES.keys():
		var e = load("res://scenes/Enemy.tscn").instantiate()
		e.setup(String(type))
		var raw: float = float(G.GameConfig.ENEMY_TYPES[type].get("speed", 0.0))
		if float(e.speed) > raw:
			_fail("%s 没被减速：%.1f > 类型基础值 %.1f" % [type, float(e.speed), raw])
		e.free()
	G.wave_modifier = saved_mod
	G.elapsed_time = saved_time
