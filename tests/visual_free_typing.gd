extends SceneTree

## 视觉自检（真渲染）：这一轮三个 bug 的画面验证
##  1) 场上有 STUDENT 和 SHE 时敲 S/H —— 两个词都还能接，输入不被抢走
##  2) 敲完 SHE —— 只死 SHE，STUDENT 不动
##  3) 左侧道具词生效 —— HUD 上写清「生效中：加速 射速×2 Xs」+ 横幅
##  4) 连锁电弧 —— 闪电画出来，另一只被电死

var game = null
var G = null
var TE = null
var WM = null
var US = null
var step := 0
var ticks := 0
var student = null
var she = null
var bat = null
var cat = null


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		US = root.get_node_or_null("/root/UpgradeSystem")
		if G == null or US == null:
			return false
		root.size = Vector2i(1704, 960)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		US.enabled = false
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		TE = game.get_node("TypingEngine")
		WM = game.get_node("WordManager")
		return false

	ticks += 1
	match step:
		0:
			if ticks < 4:
				return false
			game.get_node("EnemySpawner").spawn_timer.stop()
			WM.timer_left.stop()
			WM.timer_right.stop()
			for e in get_nodes_in_group("enemies"):
				e.queue_free()
			WM.active_words_left.clear()
			WM.active_words_right.clear()
			student = _spawn("STUDENT", Vector2(300, 560))
			she = _spawn("SHE", Vector2(560, 240))
			WM.active_words_left.append({"id": 7001, "spawn_order": 7001, "text": "SPEED", "type": "SKILL"})
			_key("S")
			_key("H")
			step = 1
			ticks = 0
		1:
			if ticks < 3:
				return false
			print("敲了 SH：输入=", TE.current_input, " 锁定=", G.locked_enemy.word if G.locked_enemy else "无",
				" SHE前缀色=", String(she.get_node("WordLabel").text).contains("[color=#5cff9d]S"),
				" STUDENT前缀色=", String(student.get_node("WordLabel").text).contains("[color=#5cff9d]S"))
			_shot("res://tests/vis_free_prefix.png")
			_key("E")
			step = 2
			ticks = 0
		2:
			if ticks < 6:
				return false
			print("敲完 SHE：SHE 死=", _dead(she), " STUDENT 还活着=", not _dead(student), " 输入='", TE.current_input, "'")
			_shot("res://tests/vis_free_kill.png")
			_type("SPEED")
			step = 3
			ticks = 0
		3:
			if ticks < 6:
				return false
			print("敲完 SPEED：加速生效=", G.has_skill("SPEED"), " HUD=", game.skill_label.text)
			_shot("res://tests/vis_skill_hud.png")
			# 同时生效两个技能，再把窗口缩到默认 1152，检查 HUD 会不会撑出左栏
			G.active_skills["ICE"] = false
			G.activate_skill("ICE")
			root.size = Vector2i(1152, 648)
			step = 5
			ticks = 0
		5:
			if ticks < 6:
				return false
			print("两个技能同时生效 HUD=", game.skill_label.text)
			_shot("res://tests/vis_skill_hud_small.png")
			root.size = Vector2i(1704, 960)
			# 电弧：给 ZAP，再打掉一只，另一只应该被电死
			G.add_upgrade("ZAP")
			var zap_a = _spawn("BAT", Vector2(360, 300))
			var zap_b = _spawn("CAT", Vector2(640, 420))
			bat = zap_a
			cat = zap_b
			_type("CAT")
			step = 4
			ticks = 0
		4:
			if ticks < 2:
				return false
			print("电弧：CAT 死=", _dead(cat), " BAT 被电死=", _dead(bat))
			_shot("res://tests/vis_zap.png")
			quit()
	return false


func _spawn(word: String, pos: Vector2):
	var enemy = load("res://scenes/Enemy.tscn").instantiate()
	enemy.setup("STANDARD")
	enemy.set_word_data({"w": word, "cn": "测试", "s": "Test " + word + ".", "tier": 1, "e": "🧪"})
	game.get_node("HBoxContainer/MiddlePanel").add_child(enemy)
	enemy.position = pos
	return enemy


func _dead(enemy) -> bool:
	return not is_instance_valid(enemy) or bool(enemy.get("is_dying")) or enemy.is_queued_for_deletion()


func _key(letter: String) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = OS.find_keycode_from_string(letter.to_upper())
	event.unicode = letter.unicode_at(0)
	TE._unhandled_input(event)


func _type(text: String) -> void:
	for i in range(text.length()):
		_key(text.substr(i, 1))


func _shot(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img:
		img.save_png(path)
		print("存图 ", path, " ", img.get_size())
