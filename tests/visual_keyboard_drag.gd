extends SceneTree

# 视觉自检（真渲染，非 headless）：悬浮键盘拖到战场中间
#  1) 默认：键盘在左下角
#  2) 拖到战场上方正中：键盘应该完整显示在敌人之上（不被 MiddlePanel 的 clip 裁掉、不被盖住）
#  3) 右键复位：回到左下角
# 图存到 tests/vis_kb_default.png / vis_kb_dragged.png / vis_kb_reset.png
#
# 跑法：/Applications/Godot.app/Contents/MacOS/Godot --path . --fixed-fps 60 --script res://tests/visual_keyboard_drag.gd

var game = null
var G = null
var keyboard = null
var layer = null
var failures: Array[String] = []
var started := false


func _process(_delta: float) -> bool:
	if started:
		return false
	started = true
	_run()
	return false


func _run() -> void:
	G = root.get_node_or_null("/root/Global")
	var wb = root.get_node_or_null("/root/WordBank")
	if G == null or wb == null:
		print("VISUAL: 自动加载单例没就绪")
		quit()
		return
	var test_layout := "/tmp/typinghero_test/ui_layout_test.cfg"
	if FileAccess.file_exists(test_layout):
		DirAccess.remove_absolute(test_layout)

	root.size = Vector2i(1152, 648)
	game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	G.start_game()
	var us = root.get_node_or_null("/root/UpgradeSystem")
	if us != null:
		us.enabled = false
	var overlay = game.get_node_or_null("MenuOverlay")
	if overlay != null:
		overlay.hide()
	game._set_battlefield_chrome_visible(true)
	keyboard = game.find_child("VirtualKeyboard", true, false)
	layer = game.get_node_or_null("KeyboardLayer")
	for i in 90:
		await process_frame

	if keyboard == null or layer == null:
		print("VISUAL: 没找到键盘")
		quit()
		return

	var bounds: Rect2 = layer.get_global_rect()
	print("VISUAL 默认位置=", keyboard.global_position, " 悬浮层=", bounds)
	_shot("res://tests/vis_kb_default.png")

	# 真拖一次：按住键盘中间，拖到战场正中
	var grab: Vector2 = keyboard.global_position + keyboard.size * 0.5
	var want_pos: Vector2 = Vector2(
		bounds.size.x * 0.5 - keyboard.size.x * 0.5,
		bounds.size.y * 0.5 - keyboard.size.y * 0.5
	)
	var delta: Vector2 = want_pos - keyboard.global_position
	_press(grab, MOUSE_BUTTON_LEFT)
	await process_frame
	_move(grab, grab + delta)
	await process_frame
	_release(grab + delta, MOUSE_BUTTON_LEFT)
	await process_frame
	for i in 4:
		await process_frame
	print("VISUAL 拖到战场中间: ", keyboard.global_position, " 目标=", want_pos)
	if keyboard.global_position.distance_to(want_pos) > 1.5:
		failures.append("没拖到位：%s vs %s" % [str(keyboard.global_position), str(want_pos)])
	_shot("res://tests/vis_kb_dragged.png")

	# 右键复位
	var center: Vector2 = keyboard.global_position + keyboard.size * 0.5
	_press(center, MOUSE_BUTTON_RIGHT)
	await process_frame
	_release(center, MOUSE_BUTTON_RIGHT)
	await process_frame
	for i in 3:
		await process_frame
	print("VISUAL 右键复位: ", keyboard.global_position)
	_shot("res://tests/vis_kb_reset.png")

	if failures.is_empty():
		print("VISUAL_KEYBOARD_DRAG: PASS")
	else:
		print("VISUAL_KEYBOARD_DRAG: FAIL")
		for f in failures:
			print("  FAIL: ", f)
	quit()


func _shot(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("VISUAL: 抓不到画面")
		return
	img.save_png(ProjectSettings.globalize_path(path))
	print("VISUAL 存图 ", path, " ", img.get_size())


func _press(pos: Vector2, button: int) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev, true)


func _release(pos: Vector2, button: int) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = false
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev, true)


func _move(from_pos: Vector2, to_pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = to_pos
	ev.global_position = to_pos
	ev.relative = to_pos - from_pos
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(ev, true)
