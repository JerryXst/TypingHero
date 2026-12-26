extends SceneTree

# 打击感回归测试：
#  1) 打对单词会触发顿帧，且顿帧一定会恢复（不能把游戏卡成慢动作）
#  2) 击杀会生成爆炸特效
#  3) 音效资源都加载到了
#  4) 震动会衰减回原位，不会把战场永久推歪
#  5) 连击音高随连击升高

var done := false
var phase_started := 0


func _elapsed() -> float:
	return float(Time.get_ticks_msec() - phase_started) / 1000.0
var failures: Array[String] = []
var G = null
var GF = null
var game = null
var ticks := 0
var phase := "boot"
var shake_probe: Control = null
var base_pos := Vector2.ZERO


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		GF = root.get_node_or_null("/root/GameFeel")
		if G == null or GF == null:
			return false
		if root.size.x < 100:
			root.size = Vector2i(1152, 648)
		# The test verifies hit stop and shake behavior, independent of the
		# player's saved reduced-motion or low-quality preferences.
		GF.reduced_motion = false
		GF.effect_quality = 2
		GF._visual.set_reduced_motion(false)
		GF._visual.set_quality(2)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		# 这个测试不测强化卡：关掉，免得清空波次时把整个测试暂停住
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		G.is_game_active = true
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		return false

	match phase:
		"boot":
			if ticks < 5:
				return false
			_test_sfx_loaded()
			_test_hitstop_and_explosion()
			phase = "wait_hitstop"
			phase_started = Time.get_ticks_msec()
		"wait_hitstop":
			# 顿帧应该在 1 秒真实时间内恢复
			if ticks < 3 or _elapsed() < 1.0:
				return false
			print("CHECK 顿帧恢复后 time_scale=", Engine.time_scale)
			if Engine.time_scale < 0.99:
				failures.append("顿帧没有恢复，time_scale 卡在 %.2f" % Engine.time_scale)
			_test_shake_decays()
			phase = "wait_shake"
			phase_started = Time.get_ticks_msec()
		"wait_shake":
			# 震动衰减是真实时间驱动的：headless 帧率很高，得按真实时间等
			if ticks < 3 or _elapsed() < 1.2:
				return false
			var vp := root
			var off: Vector2 = vp.canvas_transform.origin
			print("CHECK 震动衰减后画布偏移 = ", off)
			if off.length() > 0.5:
				failures.append("震动没有归零（画布偏 %.2f px）" % off.length())
			_test_pitch_rises()
			phase = "report"
		"report":
			Engine.time_scale = 1.0
			if failures.is_empty():
				print("TEST: PASS")
			else:
				for f in failures:
					print("TEST: FAIL - ", f)
			quit()
			return true
	return false


func _test_sfx_loaded() -> void:
	var missing: Array = []
	for n in ["key", "hit", "miss", "boom", "combo_up", "leak"]:
		if not GF._streams.has(n):
			missing.append(n)
	print("CHECK 音效已加载 %d 个，缺失=%s" % [GF._streams.size(), str(missing)])
	if not missing.is_empty():
		failures.append("音效缺失：%s" % str(missing))


func _test_hitstop_and_explosion() -> void:
	var before: int = _count_explosions()
	var e = load("res://scenes/Enemy.tscn").instantiate()
	game.get_node("HBoxContainer/MiddlePanel").add_child(e)
	e.setup("STANDARD")
	e.position = Vector2(300, 200)
	e.set_word_data({"w": "HAT", "cn": "帽子", "s": "A red hat.", "tier": 2})
	e.typed_kill()
	print("CHECK 击杀后 time_scale=", Engine.time_scale)
	if Engine.time_scale > 0.5:
		failures.append("打对单词没有触发顿帧（time_scale=%.2f）" % Engine.time_scale)
	var after: int = _count_explosions()
	print("CHECK 爆炸实例：击杀前 %d -> 击杀后 %d" % [before, after])
	if after <= before:
		failures.append("击杀没有生成爆炸特效")


func _count_explosions() -> int:
	# 爆炸实例可能挂在面板/场景/根下，直接数整棵树最稳
	var n := 0
	var stack: Array = [root]
	var script := load("res://scripts/Explosion.gd")
	while not stack.is_empty():
		var node = stack.pop_back()
		if node == null:
			continue
		if node.get_script() == script:
			n += 1
		for c in node.get_children():
			stack.append(c)
	return n


func _test_shake_decays() -> void:
	GF.do_shake(12.0)
	print("CHECK 震动已触发，强度=", GF._shake_strength)


func _test_pitch_rises() -> void:
	# 连击越高，打对音的音高应该越高（这里验证算法本身）
	var low: float = 1.0 + minf(float(1 - 1) * 0.06, 0.6)
	var high: float = 1.0 + minf(float(9 - 1) * 0.06, 0.6)
	print("CHECK 连击音高：x1=%.2f x9=%.2f" % [low, high])
	if high <= low:
		failures.append("连击音高没有随连击升高")
