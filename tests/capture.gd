extends SceneTree

# 临时截图脚本：跑一段真实游戏，连续打对两只单词制造连击，存 PNG 人工检查
var game = null
var ticks := 0
var G = null
var phase := "wait"
var killed := 0


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		G.is_game_active = true
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		return false

	match phase:
		"wait":
			if ticks < 260:
				return false
			# 抓两只走得比较低的敌人，依次打对，造出 2 连击
			var victims: Array = []
			for e in get_nodes_in_group("enemies"):
				if not is_instance_valid(e) or bool(e.get("is_dying")):
					continue
				if float(e.global_position.y) < 120.0:
					continue
				victims.append(e)
			if victims.size() < 2:
				ticks = 240
				return false
			victims.sort_custom(func(a, b): return a.global_position.y > b.global_position.y)
			for i in range(2):
				var e = victims[i]
				if is_instance_valid(e) and not bool(e.get("is_dying")):
					print("SHOT 打对 word=", String(e.get("word")), " cn=", String(e.get("word_cn")), " hp=", e.get("hp"))
					e.typed_kill()
					killed += 1
			# 留一只敌人活着，好看到炮火磨血的样子
			phase = "shot"
			ticks = 0
		"shot":
			if ticks < 3:
				return false
			var img: Image = root.get_texture().get_image()
			if img != null:
				img.save_png("res://tests/shot.png")
				print("SHOT saved size=", img.get_size(), " combo=", G.word_combo, " score=", G.score)
			quit()
			return true
	return false
