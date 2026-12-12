extends SceneTree

# 视觉自检（真渲染）：
#  1) 波次清空 -> 敲词三选一卡片
#  2) 敲完一个卡片词 -> 「强化获得」横幅
#  3) 通关一关 -> 「第 N 关通关，进入第 N+1 关（X 个字母）」横幅
# 三张图给人工看布局有没有歪、文字有没有被挡住。

var game = null
var G = null
var WB = null
var US = null
var step := 0
var ticks := 0
var type_target := ""
var type_index := 0


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		US = root.get_node_or_null("/root/UpgradeSystem")
		if G == null or WB == null or US == null:
			return false
		root.size = Vector2i(1280, 720)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		G.is_game_active = true
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		return false

	ticks += 1
	match step:
		0:
			if ticks >= 30:
				_spawn(5)
				step = 1
				ticks = 0
		1:
			if ticks >= 25:
				_shot("res://tests/vis_play.png")
				# 清空一波：触发「敲词三选一」
				G.wave_target = 1
				G.wave_kills = 1
				G.wave_boss_active = false
				G.register_enemy_killed(true)
				step = 2
				ticks = 0
		2:
			if ticks >= 8:
				if not US.offering:
					print("WARN 强化卡没弹出来")
				else:
					print("卡片：", str(US.offers))
					type_target = String(US.offers[0])
					type_index = 0
				_shot("res://tests/vis_cards.png")
				step = 3
				ticks = 0
		3:
			if type_index < type_target.length():
				_send_key(type_target[type_index])
				type_index += 1
				return false
			step = 4
			ticks = 0
		4:
			if ticks >= 6:
				print("选中强化=", type_target, " paused=", paused)
				_shot("res://tests/vis_picked.png")
				# 把当前这一关剩下的词全部打对 3 次 -> 触发通关横幅
				for item in WB.get_lesson(WB.current_lesson_index).get("words", []):
					for i in range(WB.MASTERY_STREAK):
						WB.record_result(String(item.w), true)
				step = 5
				ticks = 0
		5:
			if ticks >= 6:
				print("关卡=", WB.lesson_summary())
				_shot("res://tests/vis_lesson.png")
				quit(0)
				return true
	return false


func _spawn(n: int) -> void:
	var sp = game.get_node_or_null("EnemySpawner")
	if sp == null:
		return
	for i in range(n):
		sp._on_spawn_timer_timeout()


func _send_key(ch: String) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = OS.find_keycode_from_string(ch)
	ev.unicode = ch.unicode_at(0)
	Input.parse_input_event(ev)


func _shot(path: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	if img == null:
		print("WARN 截图失败")
		return
	img.save_png(ProjectSettings.globalize_path(path))
	print("已截图 ", path)
