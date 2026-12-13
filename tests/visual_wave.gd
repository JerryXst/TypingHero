extends SceneTree

# 视觉自检（真渲染）：抓「波次切换横幅」和「HUD 上的波次主题」，人工核对版面。
# 运行：Godot --path . --script res://tests/visual_wave.gd

var game = null
var G = null
var step := 0
var ticks := 0
var shots := 0


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		var us = root.get_node_or_null("/root/UpgradeSystem")
		if us != null:
			us.enabled = false   # 强化卡会暂停游戏，截图时先关掉
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		return false

	ticks += 1
	match step:
		0:
			if ticks >= 30:
				# 手动推进一波：触发「波清空统计 + 下一波主题」横幅
				G.wave_kills = G.wave_target
				G.advance_wave()
				step = 1
				ticks = 0
		1:
			if ticks >= 12:
				print("当前波=%d 主题=%s 目标=%d" % [G.current_wave, G.modifier_cn(), G.wave_target])
				print("HUD: ", game.get_node_or_null("GameUI"))
				_shot("res://tests/vis_wave_banner.png")
				step = 2
				ticks = 0
		2:
			if ticks >= 200:
				_shot("res://tests/vis_wave_hud.png")
				quit()
				return true
		3:
			pass
	return false


func _shot(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img and shots < 8:
		shots += 1
		img.save_png(path)
		print("存图 ", path, " ", img.get_size())
