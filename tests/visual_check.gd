extends SceneTree

# 视觉自检（真渲染，非 headless）：
#  1) 大窗口下刷满敌人抓帧；
#  2) 缩回默认尺寸、等敌人重新排开后再抓帧；
#  3) 敲掉一个单词，抓「学到了」底部提示。
# 三张图给人工看，顺便把敌人坐标打印出来核对间距。

var game = null
var G = null
var WB = null
var step := 0
var ticks := 0
var typed_word := ""
var typed_index := 0


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		root.size = Vector2i(1704, 960)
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

	ticks += 1
	match step:
		0:
			if ticks >= 4:
				_spawn(14)
				step = 1
				ticks = 0
		1:
			if ticks >= 20:
				print("大窗口敌人数量=", get_nodes_in_group("enemies").size())
				_shot("res://tests/vis_big.png")
				root.size = Vector2i(1152, 648)
				step = 2
				ticks = 0
		2:
			if ticks >= 150:
				print("小窗口敌人数量=", get_nodes_in_group("enemies").size())
				_dump()
				_shot("res://tests/vis_small.png")
				_pick_target()
				step = 3
				ticks = 0
		3:
			if typed_index < typed_word.length():
				var ch := typed_word[typed_index]
				var ev := InputEventKey.new()
				ev.pressed = true
				ev.keycode = OS.find_keycode_from_string(ch)
				ev.unicode = ch.unicode_at(0)
				Input.parse_input_event(ev)
				typed_index += 1
				return false
			step = 4
			ticks = 0
		4:
			if ticks >= 8:
				print("打词后敌人数量=", get_nodes_in_group("enemies").size())
				_shot("res://tests/vis_toast.png")
				# 暂停：截图里要看到暂停面板 + 战场定住不动
				G.set_paused(true)
				step = 5
				ticks = 0
		5:
			if ticks >= 40:
				var frozen := 0
				for e in get_nodes_in_group("enemies"):
					if is_instance_valid(e):
						frozen += 1
				print("暂停 40 帧后敌人数量=", frozen)
				_shot("res://tests/vis_paused.png")
				quit()
	return false


func _spawn(n: int) -> void:
	var sp = game.get_node_or_null("EnemySpawner")
	var mid = game.get_node("HBoxContainer/MiddlePanel")
	print("mid rect=", mid.global_position, " size=", mid.size)
	for i in range(n):
		sp._on_spawn_timer_timeout()


func _dump() -> void:
	for e in get_nodes_in_group("enemies"):
		print("   ", e.get("word"), " pos=", (e as Node2D).position, " label_lines=", String(e.get_node("WordLabel").text).count("\n") + 1)


func _pick_target() -> void:
	var best = null
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or String(e.get("word")) == "":
			continue
		if best == null or (e as Node2D).position.y < (best as Node2D).position.y:
			best = e
	if best == null:
		print("没有可打的敌人")
		step = 4
		return
	typed_word = String(best.get("word"))
	print("敲的词=", typed_word)


func _shot(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img:
		img.save_png(path)
		print("存图 ", path, " ", img.get_size())
