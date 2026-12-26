extends SceneTree

# 临时自动化测试：等敌人带词出现 -> 模拟逐字敲键盘 -> 断言敌人被消灭且记了“对”
var game = null
var ticks := 0
var typed_word := ""
var typed_index := 0
var target_enemy = null
var score_before := 0
var mastery_before := 0
var phase := "setup"
var hp_at_leak := 0
var failures: Array[String] = []


var G = null
var WB = null


func _initialize() -> void:
	pass


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		# 无头跑：先把视口尺寸定下来，否则面板高度为 0，敌人会被误判为漏怪
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		# 这个测试不测强化卡：关掉，免得清空波次时把整个测试暂停住
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		print("TEST: game started, wordbank words=", WB.words.size())
		return false
	match phase:
		"setup":
			if ticks > 5:
				G.is_game_active = true
				phase = "wait_enemy"
		"wait_enemy":
			if ticks > 600:
				failures.append("600 帧内没等到带词的敌人")
				phase = "report"
				return false
			if ticks < 20:
				return false
			# 选最靠上（最安全）的那只：打字期间它不会先漏到底部
			var freshest = null
			for e in get_nodes_in_group("enemies"):
				if not is_instance_valid(e) or String(e.get("word")) == "":
					continue
				if float(e.global_position.y) <= 60.0 or float(e.global_position.y) >= 260.0:
					continue
				if freshest == null or e.global_position.y < freshest.global_position.y:
					freshest = e
			if freshest != null:
				var e = freshest
				if true:
					target_enemy = e
					typed_word = String(e.get("word"))
					score_before = G.score
					var rec = WB.mastery.get(typed_word, {})
					mastery_before = int(rec.get("ok", 0)) if not rec.is_empty() else 0
					print("TEST: target word=", typed_word, " cn=", String(e.get("word_cn")), " label=", String(e.get_node("WordLabel").text))
					phase = "type"
		"type":
			if typed_index < typed_word.length():
				var ch := typed_word[typed_index]
				var ev := InputEventKey.new()
				ev.pressed = true
				ev.keycode = OS.find_keycode_from_string(ch)
				ev.unicode = ch.unicode_at(0)
				Input.parse_input_event(ev)
				typed_index += 1
				return false
			phase = "verify"
		"verify":
			if ticks % 20 != 0:
				return false
			var still_alive = is_instance_valid(target_enemy) and not bool(target_enemy.get("is_dying"))
			var rec = WB.mastery.get(typed_word, {})
			var ok_now = int(rec.get("ok", 0)) if not rec.is_empty() else 0
			var rec2 = WB.mastery.get(typed_word, {})
			ok_now = int(rec2.get("ok", 0)) if not rec2.is_empty() else 0
			print("TEST: enemy_alive=", still_alive, " ok_before=", mastery_before, " ok_after=", ok_now, " score=", G.score)
			if still_alive:
				failures.append("打对整词后敌人还活着")
			if ok_now <= mastery_before:
				failures.append("打对后没记 ok+1")
			if int(rec2.get("miss", 0)) != 0:
				failures.append("打对却记了 miss")
			phase = "leak"
			hp_at_leak = G.current_hp
			ticks = 0
			# 漏怪反向用例需要验证敌人的真实下落，关闭自动炮火避免击退或击杀改变结果。
			var turret = game.get_node_or_null("HBoxContainer/MiddlePanel/Turret")
			if turret != null:
				turret.can_fire = false
				if turret.fire_timer != null:
					turret.fire_timer.stop()
			G.set_enemy_speed_scale(2.0)
		"leak":
			# 反向用例：让剩余敌人跑到基地，应当扣基地血、记 miss。
			# 注意不能等「场上没敌人」：清场会自动补刷（节奏设计），永远等不到空场。
			if ticks > 1800:
				failures.append("没等到敌人漏到底部")
				phase = "report"
				return false
			if G.current_hp < hp_at_leak:
				var any_miss := false
				for k in WB.mastery.keys():
					if int(WB.mastery[k].get("miss", 0)) > 0:
						any_miss = true
						break
				if not any_miss:
					failures.append("漏怪扣了血却没记 miss")
				phase = "report"
		"report":
			if failures.is_empty():
				print("TEST: PASS")
			else:
				for f in failures:
					print("TEST: FAIL - ", f)
			quit(0 if failures.is_empty() else 1)
			return true
	return false
