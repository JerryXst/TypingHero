extends SceneTree

var turret
var enemy
var failures := 0

func _initialize():
	_run.call_deferred()

func check_axis(origin: Vector2, direction: Vector2, kind: String):
	var frame: Sprite2D = turret.get_node("HeroFrame")
	var lip := frame.to_global(frame.offset + Vector2(0, -110))
	var core := frame.to_global(frame.offset + Vector2(0, 24))
	if origin.distance_to(lip) > 0.1 or direction.normalized().dot(core.direction_to(lip)) < 0.99999:
		push_error(kind + " off axis at " + str(origin))
		failures += 1

func _run():
	for i in 4: await process_frame
	var game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	game._on_start_pressed()
	var panel = game.get_node("HBoxContainer/MiddlePanel")
	turret = panel.get_node("Turret")
	turret.can_fire = false
	game.get_node("EnemySpawner").process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	enemy = load("res://scenes/Enemy.tscn").instantiate()
	enemy.setup("TANK")
	panel.add_child(enemy)
	enemy.set_word_data({"w":"STAR"})
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	var stats = root.get_node("Global").weapon_stats
	for dx in [-380, 0, 380]:
		enemy.position = Vector2(panel.size.x/2 + dx, 650)
		for key in stats:
			var data: Dictionary = stats[key].duplicate()
			data.weapon = key
			if data.type == "INSTANT": continue
			turret.fire_projectile(enemy, data)
			var bullet = root.get_child(-1)
			check_axis(bullet.global_position, bullet.global_transform.x, key)
			bullet.queue_free()
		for mode in ["laser", "typing"]:
			if mode == "laser":
				turret._recoil()
				turret.fire_instant(enemy, stats.LASER)
			else:
				turret._on_typing_target_hit(enemy)
			for frame in 4:
				await process_frame
				var line: Line2D = turret._live_line
				check_axis(line.points[0], line.points[1]-line.points[0], mode)
				if frame == 1 and dx == -380 and mode == "laser" and DisplayServer.get_name() != "headless":
					await RenderingServer.frame_post_draw
					var img := root.get_texture().get_image()
					var crop := img.get_region(Rect2i(img.get_width()/2-310,img.get_height()-340,620,340))
					print("Muzzle crop: ", crop.save_png("res://../renders/muzzle.png"))
	print("MUZZLE: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
