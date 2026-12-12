extends SceneTree

# 视觉自检（真渲染）：敌人身体 = 单词 emoji。
# 存 tests/vis_bodies.png
# 跑法：/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_bodies.gd
# 带 --script 跑时 WordBank 用测试存档（user://typing_progress_test.json），不污染真实进度。

var game = null
var G = null
var step := 0
var ticks := 0


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		root.size = Vector2i(1400, 860)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		return false

	ticks += 1
	match step:
		0:
			if ticks >= 12:
				G.start_game("animal")
				G.is_game_active = true
				_spawn(6)
				step = 1
				ticks = 0
		1:
			if ticks >= 40:
				_shot("res://tests/vis_bodies.png")
				quit(0)
				return true
	return false


func _spawn(n: int) -> void:
	var spawner = game.get_node_or_null("EnemySpawner")
	if spawner == null:
		print("WARN 找不到 EnemySpawner")
		return
	for i in n:
		spawner.call("_on_spawn_timer_timeout")


func _shot(path: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	if img == null:
		print("WARN 截图失败")
		return
	img.save_png(ProjectSettings.globalize_path(path))
	print("已截图 ", path)
