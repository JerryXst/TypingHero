extends SceneTree

# 视觉自检（真渲染，要看窗口）：
#   1) 单词图鉴墙：主题分节 + 三种卡片状态
#   2) 主题挑战局的 HUD（顶栏显示「🐾 动物 挑战 · 最高分 N」）
# 分别存 tests/vis_album.png、tests/vis_theme_run.png
# 跑法：
#   /Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_album.gd
# 注意：带 --script 跑时 WordBank 用的是测试存档（user://typing_progress_test.json），不会污染真实进度。

var game = null
var G = null
var WB = null
var album = null
var step := 0
var ticks := 0


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		root.size = Vector2i(1400, 860)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		_seed_progress()
		album = game.get_node_or_null("Album")
		if album == null:
			print("WARN 找不到 Album 节点")
		return false

	ticks += 1
	match step:
		0:
			if ticks >= 15:
				album.open()
				step = 1
				ticks = 0
		1:
			if ticks >= 12:
				_shot("res://tests/vis_album.png")
				album.close()
				# 开一局主题挑战
				var overlay = game.get_node_or_null("MenuOverlay")
				if overlay:
					overlay.hide()
				G.start_game("animal")
				G.is_game_active = true
				_spawn(5)
				step = 2
				ticks = 0
		2:
			if ticks >= 70:
				_shot("res://tests/vis_theme_run.png")
				quit(0)
				return true
	return false


## 造一份「学了一半」的进度，图鉴才有三种状态可看
func _seed_progress() -> void:
	WB.reset_progress()
	var words: Array = WB.words
	for i in range(0, words.size(), 6):
		var word := String((words[i] as Dictionary).get("w", ""))
		for _n in 3:
			WB.record_result(word, true)
	for i in range(3, words.size(), 8):
		WB.record_result(String((words[i] as Dictionary).get("w", "")), true)
	print("TEST: seeded mastered=", WB.mastered_count(), " / ", words.size())
	# 主题挑战的最高分也造一个，确认 HUD / 图鉴会显示
	WB.record_theme_score("animal", 2480)
	WB.save_progress()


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
