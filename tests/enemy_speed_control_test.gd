extends SceneTree

# 暂停菜单里的怪物速度调节：实时生效、不影响计时 / 血量 / 存档，重开复位。
var failures := PackedStringArray()

func _initialize():
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _run():
	for i in 4: await process_frame
	root.size = Vector2i(1152, 648)
	var G = root.get_node("Global")
	var game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	for i in 4: await process_frame
	game._on_start_pressed()
	for i in 4: await process_frame
	check(is_equal_approx(G.enemy_speed_scale, 1.0), "开局默认应为 100%")

	var panel = game.get_node("HBoxContainer/MiddlePanel")
	var normal = load("res://scenes/Enemy.tscn").instantiate()
	panel.add_child(normal)
	normal.setup("SCOUT")
	normal.set_word_data({"w": "CAT", "cn": "猫"})
	normal.process_mode = Node.PROCESS_MODE_DISABLED
	var boss = load("res://scenes/Enemy.tscn").instantiate()
	panel.add_child(boss)
	boss.setup("BOSS")
	boss.set_word_data({"w": "DRAGON", "cn": "龙"})
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	var normal_base: float = normal.fall_step()
	var boss_base: float = boss.fall_step()

	G.set_paused(true)
	await process_frame
	var elapsed_before: float = G.elapsed_time
	var hp_before: int = G.current_hp
	var down: Button = game.find_child("SpeedDownButton", true, false)
	var up: Button = game.find_child("SpeedUpButton", true, false)
	var label: Label = game.find_child("SpeedValueLabel", true, false)
	check(down != null and up != null and label != null, "暂停菜单缺少速度控件")
	if down == null or up == null or label == null:
		_finish(game)
		return
	check(game.pause_overlay.visible, "暂停菜单应可见")
	down.pressed.emit()
	await process_frame
	check(is_equal_approx(G.enemy_speed_scale, 0.75), "点“慢”应到 75%")
	check(absf(normal.fall_step() - normal_base * 0.75) < 0.01, "场上已有普通怪没有实时变速")
	check(absf(boss.fall_step() - boss_base * 0.75) < 0.01, "场上已有 Boss 没有实时变速")
	check(label.text.contains("75%"), "数值显示未更新: " + label.text)
	for i in 4: up.pressed.emit()
	await process_frame
	check(is_equal_approx(G.enemy_speed_scale, 1.75), "向上调 4 步应到 175%")
	check(absf(normal.fall_step() - normal_base * 1.75) < 0.01, "加速未作用到已有怪物")
	up.pressed.emit()
	await process_frame
	check(is_equal_approx(G.enemy_speed_scale, 2.0) and up.disabled, "200% 上限未生效")
	up.pressed.emit()
	check(is_equal_approx(G.enemy_speed_scale, 2.0), "超过上限不应继续加")
	for i in 10: down.pressed.emit()
	await process_frame
	check(is_equal_approx(G.enemy_speed_scale, 0.25) and down.disabled, "25% 下限未生效")
	down.pressed.emit()
	check(is_equal_approx(G.enemy_speed_scale, 0.25), "低于下限不应继续减")
	check(is_equal_approx(G.elapsed_time, elapsed_before), "暂停调节时计时不应前进")
	check(G.current_hp == hp_before, "调节速度不应改变基地血量")
	check(not G.boss_battle_active, "调节速度不应启动 Boss 战")
	for i in 4: up.pressed.emit()
	await process_frame
	check(is_equal_approx(G.enemy_speed_scale, 1.25), "调回应为 125%")
	G.start_game()
	await process_frame
	check(is_equal_approx(G.enemy_speed_scale, 1.0), "重新开始应复位到 100%")
	check(label.text.contains("100%"), "重开后显示应复位为 100%")
	G.set_enemy_speed_scale(9.0)
	check(is_equal_approx(G.enemy_speed_scale, 2.0), "直接设置应限幅到 200%")
	G.set_enemy_speed_scale(1.0)
	_finish(game)

func _finish(game):
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures: print("TEST: FAIL - ", f)
	game.queue_free()
	quit(0 if failures.is_empty() else 1)
