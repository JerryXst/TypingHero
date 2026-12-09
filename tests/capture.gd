extends SceneTree

# 临时截图脚本：跑一段真实游戏，等敌人走下来后射一发激光，存 PNG 人工检查
var game = null
var ticks := 0
var G = null
var phase := "spawn"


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
		"spawn":
			# 等敌人走到画面中段，单词标签才看得清
			var low = null
			for e in get_nodes_in_group("enemies"):
				if not is_instance_valid(e) or bool(e.get("is_dying")):
					continue
				if float(e.global_position.y) < 150.0:
					continue
				if low == null or e.global_position.y > low.global_position.y:
					low = e
			if low == null:
				if ticks > 1800:
					print("SHOT no enemy low enough")
					quit()
					return true
				return false
			var turret = game.get_node("HBoxContainer/MiddlePanel/Turret")
			print("SHOT target word=", String(low.get("word")), " cn=", String(low.get("word_cn")), " at ", low.global_position)
			turret.rotation = (low.global_position - turret.global_position).angle() + PI / 2
			turret.fire_instant(low, G.weapon_stats["LASER"].duplicate(true))
			phase = "shoot"
			ticks = 0
		"shoot":
			if ticks < 2:
				return false
			var img: Image = root.get_texture().get_image()
			if img != null:
				img.save_png("res://tests/shot.png")
				print("SHOT saved size=", img.get_size())
			quit()
			return true
	return false
