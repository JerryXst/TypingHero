extends SceneTree

# 火箭/范围炮火平衡：哪怕升到 Lv3 三发，也不能替代打字消灭怪物。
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
	for i in 2: await process_frame
	if float(G.weapon_stats["ROCKET"]["damage"]) > 20.0:
		failures.append("ROCKET 基础伤害仍过高：" + str(G.weapon_stats["ROCKET"]["damage"]))
	var panel = game.get_node("HBoxContainer/MiddlePanel")
	var turret = panel.get_node("Turret")
	# 1) 任意高额炮火都只能把普通怪打到 1 血
	var cap = load("res://scenes/Enemy.tscn").instantiate()
	cap.setup("STANDARD")
	panel.add_child(cap)
	cap.position = Vector2(300, 180)
	cap.process_mode = Node.PROCESS_MODE_DISABLED
	cap._last_artillery_ms = -999999
	cap.take_damage(999999)
	if not _alive(cap) or cap.hp != 1:
		failures.append("普通怪仍会被过量炮火击杀（hp=%d alive=%s）" % [cap.hp, str(_alive(cap))])
	cap._last_artillery_ms = -999999
	cap.take_damage(999)
	if not _alive(cap) or cap.hp != 1:
		failures.append("1 血普通怪仍会被炮火补刀")
	cap.typed_kill()
	if _alive(cap):
		failures.append("打对整词没有击杀 1 血怪")
	cap.queue_free()
	await process_frame
	# 2) 真实火箭 Lv1/Lv2/Lv3 命中后怪物必须存活且被削血
	for level in [1, 2, 3]:
		var target = load("res://scenes/Enemy.tscn").instantiate()
		target.setup("STANDARD")
		target.set_word_data({"w": "PLANET", "cn": "行星", "s": "A blue planet.", "tier": 2, "e": ""})
		panel.add_child(target)
		target.position = Vector2(panel.size.x * 0.5, 260)
		target.speed = 0.0
		target._last_artillery_ms = -999999
		var hp0: int = target.hp
		G.current_weapon = "ROCKET"
		G.weapon_levels["ROCKET"] = level
		turret.can_fire = true
		turret.fire(target)
		turret.fire_timer.stop()
		for i in 120:
			await process_frame
			if target.hp < hp0 or not _alive(target): break
		await process_frame
		if not _alive(target):
			failures.append("ROCKET Lv%d 一发击杀了 %s（应只能打残）" % [level, target.word])
		elif target.hp <= 0:
			failures.append("ROCKET Lv%d 把怪物打到 0 血" % level)
		elif target.hp >= hp0:
			failures.append("ROCKET Lv%d 命中后没有造成削血（hp=%d）" % [level, target.hp])
		var lost: int = hp0 - int(target.hp)
		if lost > 25:
			failures.append("ROCKET Lv%d 单轮削血过多：%d / %d" % [level, lost, hp0])
		print("CHECK ROCKET Lv%d：初始 hp=%d -> 命中后 hp=%d（存活=%s）" % [level, hp0, target.hp, str(_alive(target))])
		target.queue_free()
		for i in 3: await process_frame
	# 3) 右下角边缘目标中途被击退/移动：火箭与手雷也必须能追踪命中
	for weapon in ["ROCKET", "GRENADE"]:
		var edge_target = load("res://scenes/Enemy.tscn").instantiate()
		edge_target.setup("STANDARD")
		edge_target.set_word_data({"w": "BROTHER", "cn": "兄弟；同事", "s": "My brother runs.", "tier": 2, "e": ""})
		panel.add_child(edge_target)
		edge_target.position = Vector2(panel.size.x - 210.0, panel.size.y - 420.0)
		edge_target.speed = 0.0
		edge_target._last_artillery_ms = -999999
		var edge_hp0: int = edge_target.hp
		G.current_weapon = weapon
		G.weapon_levels[weapon] = 2
		turret.can_fire = true
		turret.fire(edge_target)
		turret.fire_timer.stop()
		for i in 8: await process_frame
		# 模拟打字击退把右下角目标向上推了一段，旧版不追踪的 AOE 会从旁边飞过
		edge_target.position.y -= 160.0
		for i in 150:
			await process_frame
			if edge_target.hp < edge_hp0 or not _alive(edge_target): break
		if not _alive(edge_target) or edge_target.hp >= edge_hp0:
			failures.append("%s 没打中右下角移动目标（hp %d -> %d）" % [weapon, edge_hp0, edge_target.hp])
		else:
			print("CHECK %s 右下角移动目标命中：hp %d -> %d" % [weapon, edge_hp0, edge_target.hp])
		edge_target.queue_free()
		for i in 3: await process_frame
	if failures.is_empty():
		print("ROCKET_BALANCE: PASS")
	else:
		for f in failures: print("ROCKET_BALANCE: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)

func _alive(e) -> bool:
	return is_instance_valid(e) and not bool(e.get("is_dying")) and not e.is_queued_for_deletion()
