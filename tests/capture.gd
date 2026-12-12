extends SceneTree

# 截图脚本：先截「敌人头顶带 emoji 的单词」，再打对它并截爆炸
var game = null
var ticks := 0
var G = null
var WB = null
var GF = null
var phase := "wait"
var snapshot: Dictionary = {}
var target = null
var saved := false


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		GF = root.get_node_or_null("/root/GameFeel")
		if G == null or WB == null:
			return false
		snapshot = WB.mastery.duplicate(true)
		WB.mastery = {}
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
		"wait":
			if ticks > 5400:
				print("SHOT 超时")
				_finish()
				return true
			if ticks < 200:
				return false
			var best = null
			for e in get_nodes_in_group("enemies"):
				if not is_instance_valid(e) or bool(e.get("is_dying")):
					continue
				var y: float = e.global_position.y
				if y < 170.0 or y > 430.0:
					continue
				if String(e.get("word_emoji")) == "":
					continue
				if best == null or String(e.get("word")).length() > String(best.get("word")).length():
					best = e
			if best == null:
				return false
			target = best
			print("SHOT 目标 word=", String(target.get("word")), " cn=", String(target.get("word_cn")), " emoji=", String(target.get("word_emoji")))
			var img: Image = root.get_texture().get_image()
			if img != null:
				img.save_png("res://tests/shot_alive.png")
				print("SHOT 存了存活帧")
			phase = "kill"
			ticks = 0
		"kill":
			if ticks < 2:
				return false
			if GF:
				GF.on_word_hit(1, 1.0)
			if is_instance_valid(target):
				target.typed_kill()
			phase = "shot"
			ticks = 0
		"shot":
			if ticks < 6:
				return false
			if saved:
				return true
			saved = true
			var img2: Image = root.get_texture().get_image()
			if img2 != null:
				img2.save_png("res://tests/shot_boom.png")
				print("SHOT 存了爆炸帧")
			_finish()
			return true
	return false


func _finish() -> void:
	WB.mastery = snapshot
	WB._save_dirty = false
	Engine.time_scale = 1.0
	quit()
