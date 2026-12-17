extends SceneTree

# 视觉自检（真渲染，非 headless）：虚拟键盘 + 主题舞台
#  1) 动物主题局：战场背景换成绿色舞台、敌人是毛绒轮廓、左栏底部有指法键盘
#  2) 敲一个首字母：键盘上「下一个该按的键」亮起来
#  3) 食物主题局：暖橙色舞台 + 波浪轮廓
#  4) 主线关卡：回到灰底、没有装饰
# 图片给人工看，顺便打印键盘 / 面板的矩形核对有没有压到提示文字。

var game = null
var G = null
var WB = null
var step := 0
var ticks := 0
var typed := false


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		root.size = Vector2i(1400, 800)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		game._set_battlefield_chrome_visible(true)
		G.start_game("animal")
		_dump_layout()
		return false

	ticks += 1
	match step:
		0:
			if ticks >= 20:
				_spawn(4)
				step = 1
				ticks = 0
		1:
			if ticks >= 18:
				_shot("res://tests/vis_stage_animal.png")
				_type_first_letter()
				step = 2
				ticks = 0
		2:
			if ticks >= 3:
				_shot("res://tests/vis_keyboard_lit.png")
				_clear_enemies()
				G.start_game("food")
				step = 3
				ticks = 0
		3:
			if ticks >= 16:
				_spawn(4)
				step = 4
				ticks = 0
		4:
			if ticks >= 18:
				_shot("res://tests/vis_stage_food.png")
				_clear_enemies()
				G.start_game()
				step = 5
				ticks = 0
		5:
			if ticks >= 16:
				_spawn(3)
				step = 6
				ticks = 0
		6:
			if ticks >= 18:
				_shot("res://tests/vis_stage_base.png")
				quit()
	return false


func _spawn(n: int) -> void:
	var sp = game.get_node_or_null("EnemySpawner")
	for i in range(n):
		sp._on_spawn_timer_timeout()


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.free()


func _type_first_letter() -> void:
	var target = null
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or String(e.get("word")) == "":
			continue
		if target == null or (e as Node2D).position.y < (target as Node2D).position.y:
			target = e
	if target == null:
		return
	var ch := String(target.get("word")).substr(0, 1)
	print("敲首字母=", ch, "（目标词 ", String(target.get("word")), "）")
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = OS.find_keycode_from_string(ch)
	ev.unicode = ch.unicode_at(0)
	Input.parse_input_event(ev)
	typed = true


func _dump_layout() -> void:
	var left: Control = game.get_node("HBoxContainer/LeftPanel")
	var keyboard = game.get_node_or_null("HBoxContainer/LeftPanel/VirtualKeyboard")
	var hint = game.get("hint_label")
	print("左栏 rect=", left.get_global_rect())
	if keyboard != null:
		print("键盘 rect=", keyboard.get_global_rect())
	if hint != null:
		print("左栏提示 rect=", hint.get_global_rect())


func _shot(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img:
		img.save_png(path)
		print("存图 ", path, " ", img.get_size())
