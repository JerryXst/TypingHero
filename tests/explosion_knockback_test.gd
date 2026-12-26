extends SceneTree

# 爆炸击退回归：火箭/手雷反复爆炸不能把怪物甩到左右上角堆起来。
var failures := PackedStringArray()
var game
var G

func _initialize():
	_run.call_deferred()

func _run():
	for i in 4: await process_frame
	root.size = Vector2i(1152, 648)
	game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	await process_frame
	G = root.get_node("Global")
	G.start_game()
	root.get_node("UpgradeSystem").enabled = false
	game.get_node("EnemySpawner").process_mode = Node.PROCESS_MODE_DISABLED
	game.get_node("WordManager").process_mode = Node.PROCESS_MODE_DISABLED
	game.menu_overlay.hide()
	for e in get_nodes_in_group("enemies"): e.queue_free()
	for i in 4: await process_frame
	var panel = game.get_node("HBoxContainer/MiddlePanel")
	var cx: float = panel.size.x * 0.5
	var mobs: Array = []
	var starts: Array = []
	for offset in [-384.0, -192.0, 0.0, 192.0, 384.0]:
		var e = load("res://scenes/Enemy.tscn").instantiate()
		e.setup("STANDARD")
		e.set_word_data({"w": "PLANET", "cn": "行星", "s": "A blue planet.", "tier": 2, "e": ""})
		panel.add_child(e)
		e.position = Vector2(cx + offset, 520.0)
		e.speed = 0.0
		e._last_artillery_ms = -999999
		mobs.append(e)
		starts.append(e.position)
	await process_frame
	var center: Vector2 = (mobs[2] as Node2D).global_position
	# 一次爆炸：只允许垂直小弹起，不允许横向推力
	var p = load("res://scenes/Projectile.tscn").instantiate()
	root.add_child(p)
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.type = "AOE"
	p.damage = 18.0
	p.splash_radius = 100.0 * G.CANVAS_SCALE
	p.current_knockback_force = 50000.0
	p.target = null
	p.explode_splash(center)
	for i in mobs.size():
		var e = mobs[i]
		if absf((e as Node2D).get("knockback_velocity").x) > 0.01:
			failures.append("爆炸仍施加了横向击退：" + str(e.knockback_velocity))
	# 只有爆炸范围内的怪物会被向上弹起；中心怪必须被弹起且速度有上限
	var center_vel: Vector2 = (mobs[2] as Node2D).knockback_velocity
	if center_vel.y >= 0.0 or absf(center_vel.y) > 380.0:
		failures.append("爆炸纵向击退过大或方向异常：" + str(center_vel))
	p.queue_free()
	for i in 22: await process_frame
	for idx in mobs.size():
		var e = mobs[idx]
		var moved_x: float = absf(e.position.x - starts[idx].x)
		if moved_x > 12.0:
			failures.append("单次爆炸后怪物横向位移过大：%.1f" % moved_x)
	if (mobs[2] as Node2D).position.y < 400.0:
		failures.append("单次爆炸把中心怪顶得太高：y=%.1f" % (mobs[2] as Node2D).position.y)
	# 连续 12 轮爆炸：不能堆到顶部或左右角，必须留在中部区域
	for round in range(12):
		var blast = load("res://scenes/Projectile.tscn").instantiate()
		root.add_child(blast)
		blast.process_mode = Node.PROCESS_MODE_DISABLED
		blast.type = "AOE"
		blast.damage = 18.0
		blast.splash_radius = 100.0 * G.CANVAS_SCALE
		blast.current_knockback_force = 50000.0
		blast.explode_splash(center)
		blast.queue_free()
		for i in 10: await process_frame
	var margin: float = clampf(panel.size.x * 0.14, 60.0 * G.CANVAS_SCALE, 100.0 * G.CANVAS_SCALE)
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	for idx in mobs.size():
		var e = mobs[idx]
		if not is_instance_valid(e) or bool(e.get("is_dying")):
			failures.append("反复爆炸把怪物打死了（应保底 1 血）")
			continue
		min_x = minf(min_x, e.position.x)
		max_x = maxf(max_x, e.position.x)
		min_y = minf(min_y, e.position.y)
		if absf(e.position.x - starts[idx].x) > 60.0:
			failures.append("反复爆炸后怪物被甩向侧边：x %.1f -> %.1f" % [starts[idx].x, e.position.x])
		if e.position.y < 225.0:
			failures.append("反复爆炸后怪物被顶到顶部：y=%.1f" % e.position.y)
	if min_x <= margin + 60.0 or max_x >= panel.size.x - margin - 60.0:
		failures.append("怪物堆到了左右边界：x范围 %.1f..%.1f，边界 %.1f" % [min_x, max_x, margin])
	print("CHECK 爆炸击退：12 轮后 x=%.1f..%.1f（边界 %.1f..%.1f），最低 y=%.1f，顶部线=118" % [
		min_x, max_x, margin, panel.size.x - margin, min_y])
	if failures.is_empty():
		print("EXPLOSION_KNOCKBACK: PASS")
	else:
		for f in failures: print("EXPLOSION_KNOCKBACK: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
