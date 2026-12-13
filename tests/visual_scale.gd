extends SceneTree

# 验证「1080P 电脑上的大小」：不手动设窗口尺寸，完全交给 Global._fit_window_to_screen()
# 决定，抓真实渲染帧检查元素放大后的实际观感。
#   tests/vis_scale_menu.png  主菜单
#   tests/vis_scale_play.png  战场（放大后）

var game = null
var G = null
var step := 0
var ticks := 0


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		var screen := DisplayServer.window_get_current_screen()
		print("屏幕可用区=", DisplayServer.screen_get_usable_rect(screen).size)
		print("实际窗口=", DisplayServer.window_get_size(), " root=", root.size,
			" 逻辑视口=", root.get_visible_rect().size)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		step = 1
		ticks = 0
		return false
	match step:
		1:
			if ticks >= 24:
				_shot("res://tests/vis_scale_menu.png")
				var us = root.get_node_or_null("/root/UpgradeSystem")
				if us != null:
					us.enabled = false
				# 走真实入口（等价于点 START RUN），别再手动 start_game()：
				# 那样会跳过 GameUI 的初始化，侧栏技能/武器词不会出现。
				game._on_start_pressed()
				step = 2
				ticks = 0
		2:
			# 等侧栏出词（WordManager 左栏 2.8s / 右栏 3.4s）+ 第一批敌人飘下来
			if ticks >= 330:
				_shot("res://tests/vis_scale_play.png")
				quit()
	return false


func _shot(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img:
		img.save_png(path)
		print("存图 ", path, " ", img.get_size())
