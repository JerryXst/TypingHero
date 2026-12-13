extends SceneTree

# 视觉自检（真渲染）：强化叠层
#  1) 已经拿了 Lv2/Lv1 时，左边 HUD 的「强化：」一行要带层数
#  2) 波间三张卡要写清「名称 + 拿了会变成第几层」和下一层数值
#  3) 拿到强化后的横幅要带层数

var game = null
var G = null
var US = null
var step := 0
var ticks := 0
var type_target := ""
var type_index := 0


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		US = root.get_node_or_null("/root/UpgradeSystem")
		if G == null or US == null:
			return false
		root.size = Vector2i(1280, 720)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		G.is_game_active = true
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		# 模拟「已经打到第 7 波」的状态
		G.upgrades.clear()
		G.upgrades["ICE"] = 2
		G.upgrades["GOLD"] = 1
		G.score = 1240
		if G.has_signal("upgrade_chosen"):
			G.upgrade_chosen.emit("ICE")
		return false

	ticks += 1
	match step:
		0:
			if ticks >= 30:
				G.wave_target = 1
				G.wave_kills = 1
				G.wave_boss_active = false
				G.register_enemy_killed(true)
				step = 1
				ticks = 0
		1:
			if ticks >= 10:
				if not US.offering:
					print("WARN 强化卡没弹出来")
					quit(1)
					return true
				print("卡片：", str(US.offers))
				_shot("res://tests/vis_level_cards.png")
				type_target = String(US.offers[0])
				type_index = 0
				step = 2
		2:
			if type_index < type_target.length():
				_send_key(type_target[type_index])
				type_index += 1
				return false
			step = 3
			ticks = 0
		3:
			if ticks >= 6:
				print("选中的卡：", type_target, " -> Lv", G.upgrade_level(type_target))
				_shot("res://tests/vis_level_banner.png")
				quit(0)
				return true
	return false


func _send_key(ch: String) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = OS.find_keycode_from_string(ch)
	ev.unicode = ch.unicode_at(0)
	Input.parse_input_event(ev)


func _shot(path: String) -> void:
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("SHOT ", path)
