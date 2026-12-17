extends SceneTree

# 悬浮键盘拖拽回归测试：
#  - 键盘挂在铺满全屏的悬浮层 KeyboardLayer 里，压在战场之上、弹窗之下
#  - 默认落在左下角（不再钉死在左栏里）
#  - 鼠标按住键盘中间往右上拖：键盘跟着走同样的位移，松手就存盘
#  - 拖到屏幕外面：被夹回可视区（整块键盘始终看得见）
#  - 只点一下不拖：位置不许乱跑
#  - 右键：回到默认位置（并且存盘）
#
# 用 push_input 真的走了一遍「点中 → 拖动 → 松手」的命中测试，
# 而不是直接调 _gui_input（那样测不出 mouse_filter 有没有配对）。

const TEST_LAYOUT := "/tmp/typinghero_test/ui_layout_test.cfg"
const WATCHDOG_FRAMES := 900

var game = null
var G = null
var keyboard = null
var layer = null
var failures: Array[String] = []
var frames := 0
var finished := false


func _process(_delta: float) -> bool:
	frames += 1
	if not finished and frames > WATCHDOG_FRAMES:
		failures.append("看门狗超时：%d 帧内没跑完" % WATCHDOG_FRAMES)
		_report()
		finished = true
		quit()
		return false
	if frames == 1:
		_run()
	return false


func _run() -> void:
	G = root.get_node_or_null("/root/Global")
	var wb = root.get_node_or_null("/root/WordBank")
	if G == null or wb == null:
		failures.append("自动加载单例没就绪")
		_report()
		finished = true
		quit()
		return

	# 先删掉上一轮测试留下的位置记录，保证默认落点是干净的
	if FileAccess.file_exists(TEST_LAYOUT):
		DirAccess.remove_absolute(TEST_LAYOUT)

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
	for i in 8:
		await process_frame

	if keyboard == null or layer == null:
		failures.append("没有悬浮层 KeyboardLayer 或键盘节点 VirtualKeyboard")
		_report()
		finished = true
		quit()
		return

	_check_setup()
	if failures.is_empty():
		await _check_drag()
	if failures.is_empty():
		await _check_clamp()
	await _check_click_without_move()
	if failures.is_empty():
		await _check_right_click_reset()

	_report()
	finished = true
	quit()


# ---------------------------------------------------------------- 检查项

func _check_setup() -> void:
	var bounds: Rect2 = layer.get_global_rect()
	print("CHECK 布局: 悬浮层 rect=%s 键盘 rect=%s" % [str(bounds), str(keyboard.get_global_rect())])

	if not keyboard.visible:
		failures.append("开局后虚拟键盘应该可见")
	if keyboard.mouse_filter != Control.MOUSE_FILTER_STOP:
		failures.append("键盘根节点必须 STOP 鼠标才拖得动，实际 %d" % keyboard.mouse_filter)
	if keyboard.size.x < 400.0 or keyboard.size.y < 150.0:
		failures.append("键盘尺寸不对：%s" % str(keyboard.size))
	if bounds.size.x < 100.0 or bounds.size.y < 100.0:
		failures.append("悬浮层没有铺满画面：%s" % str(bounds.size))

	# 悬浮层要在战场之内、弹窗之下：压在战场中间才不会被 MiddlePanel 的 clip_contents 裁掉
	var hbox = game.get_node_or_null("HBoxContainer")
	if hbox == null or layer.get_index() <= hbox.get_index():
		failures.append("悬浮层应该压在战场 HBoxContainer 之上")
	var menu = game.get_node_or_null("MenuOverlay")
	if menu != null and layer.get_index() >= menu.get_index():
		failures.append("悬浮层不能盖住菜单 / 弹窗")

	# 默认落点：左下角、整块在画面里
	_expect_inside("默认落点", keyboard.global_position, bounds)
	if absf(keyboard.global_position.x - 16.0) > 1.0:
		failures.append("默认应该贴左边（x≈16），实际 x=%.1f" % keyboard.global_position.x)
	if keyboard.global_position.y < bounds.size.y * 0.5:
		failures.append("默认应该落在下半屏，实际 y=%.1f" % keyboard.global_position.y)
	if keyboard.home_position().x < 0.0:
		failures.append("没有设默认落点（右键复位没法用）")


func _check_drag() -> void:
	var bounds: Rect2 = layer.get_global_rect()
	var start: Vector2 = keyboard.global_position
	var grab: Vector2 = start + keyboard.size * 0.5
	# 往右上挪一段，保证还在画面内
	var want := Vector2(
		minf(bounds.end.x - keyboard.size.x - 8.0, start.x + 240.0),
		maxf(bounds.position.y + 8.0, start.y - 200.0)
	)
	var delta := want - start

	_press(grab, MOUSE_BUTTON_LEFT)
	await process_frame
	if not keyboard.is_dragging():
		failures.append("按下鼠标后键盘没进入拖动状态（鼠标没点到键盘上？）")
		_release(grab, MOUSE_BUTTON_LEFT)
		await process_frame
		return
	_move(grab, grab + delta)
	await process_frame
	var moved_to: Vector2 = keyboard.global_position
	print("CHECK 拖动: 起点=%s 拖动后=%s 期望≈%s" % [str(start), str(moved_to), str(want)])
	if moved_to.distance_to(want) > 1.5:
		failures.append("拖完的位置不对：期望 %s，实际 %s" % [str(want), str(moved_to)])
	if absf((moved_to - start).x - delta.x) > 1.5 or absf((moved_to - start).y - delta.y) > 1.5:
		failures.append("位移和鼠标位移不一致：鼠标走了 %s，键盘走了 %s" % [str(delta), str(moved_to - start)])

	# 松手：结束拖动 + 位置存盘
	_release(grab + delta, MOUSE_BUTTON_LEFT)
	await process_frame
	if keyboard.is_dragging():
		failures.append("松手后还停在拖动状态")
	if keyboard.global_position.distance_to(moved_to) > 0.5:
		failures.append("松手瞬间键盘又跳了：%s -> %s" % [str(moved_to), str(keyboard.global_position)])
	_expect_inside("拖完的位置", keyboard.global_position, bounds)

	var cfg := ConfigFile.new()
	if cfg.load(TEST_LAYOUT) != OK:
		failures.append("松手后没把位置存盘（读不到 %s）" % TEST_LAYOUT)
		return
	var saved = cfg.get_value("keyboard", "pos", Vector2(-1, -1))
	if typeof(saved) != TYPE_VECTOR2:
		failures.append("存盘的位置类型不对：%s" % typeof(saved))
	elif (saved as Vector2).distance_to(keyboard.global_position) > 1.0:
		failures.append("存盘位置和实际不一致：存档 %s，实际 %s" % [str(saved), str(keyboard.global_position)])
	print("CHECK 存盘: %s -> %s" % [TEST_LAYOUT, str(saved)])


func _check_clamp() -> void:
	var bounds: Rect2 = layer.get_global_rect()
	# 往屏幕外猛拖：键盘必须被夹回可视区，不能被拖丢
	var grab: Vector2 = keyboard.global_position + keyboard.size * 0.5
	_press(grab, MOUSE_BUTTON_LEFT)
	await process_frame
	_move(grab, Vector2(-9000.0, -9000.0))
	await process_frame
	_expect_inside("拖到左上角外面", keyboard.global_position, bounds)
	var far := Vector2(9000.0, 9000.0)
	_move(Vector2(-9000.0, -9000.0), far)
	await process_frame
	_expect_inside("拖到右下角外面", keyboard.global_position, bounds)
	var corner: Vector2 = keyboard.global_position
	if corner.distance_to(bounds.end - keyboard.size) > 1.5:
		failures.append("往右下角拖应该贴到右下角 %s，实际 %s" % [str(bounds.end - keyboard.size), str(corner)])
	_release(far, MOUSE_BUTTON_LEFT)
	await process_frame
	_expect_inside("松手后的位置", keyboard.global_position, bounds)


func _check_click_without_move() -> void:
	# 只点一下不拖（比如误触）：位置不许动
	var before: Vector2 = keyboard.global_position
	var point: Vector2 = before + Vector2(keyboard.size.x * 0.25, keyboard.size.y * 0.75)
	_press(point, MOUSE_BUTTON_LEFT)
	await process_frame
	_release(point, MOUSE_BUTTON_LEFT)
	await process_frame
	if keyboard.global_position.distance_to(before) > 0.5:
		failures.append("只点了一下没拖，键盘却动了：%s -> %s" % [str(before), str(keyboard.global_position)])


func _check_right_click_reset() -> void:
	var home: Vector2 = keyboard.home_position()
	var point: Vector2 = keyboard.global_position + keyboard.size * 0.5
	_press(point, MOUSE_BUTTON_RIGHT)
	await process_frame
	_release(point, MOUSE_BUTTON_RIGHT)
	await process_frame
	print("CHECK 右键复位: 现在=%s 默认=%s" % [str(keyboard.global_position), str(home)])
	if keyboard.global_position.distance_to(home) > 1.5:
		failures.append("右键应该回到默认位置 %s，实际在 %s" % [str(home), str(keyboard.global_position)])
	var cfg := ConfigFile.new()
	if cfg.load(TEST_LAYOUT) == OK:
		var saved = cfg.get_value("keyboard", "pos", Vector2(-1, -1))
		if typeof(saved) == TYPE_VECTOR2 and (saved as Vector2).distance_to(home) > 1.5:
			failures.append("右键复位后没存盘：存档还是 %s" % str(saved))


func _expect_inside(where: String, pos: Vector2, bounds: Rect2) -> void:
	if pos.x < bounds.position.x - 0.5 or pos.y < bounds.position.y - 0.5:
		failures.append("%s 跑出左上角了：%s（可视区 %s）" % [where, str(pos), str(bounds)])
		return
	if pos.x + keyboard.size.x > bounds.end.x + 0.5 or pos.y + keyboard.size.y > bounds.end.y + 0.5:
		failures.append("%s 跑出右下角了：%s（键盘 %s，可视区 %s）" % [where, str(pos), str(keyboard.size), str(bounds)])


# ---------------------------------------------------------------- 模拟鼠标

func _press(pos: Vector2, button: int) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	# in_local_coords = true：直接按画布坐标投递，不经过窗口缩放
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


func _report() -> void:
	if failures.is_empty():
		print("KEYBOARD_DRAG_TEST: PASS")
		return
	print("KEYBOARD_DRAG_TEST: FAIL")
	for f in failures:
		print("  FAIL: ", f)
