extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1152, 648)
	var game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var port: Node2D = game.get("battlefield_port")
	if port == null or not port.has_method("set_combat_state"):
		failures.append("战场未创建动态星港背景")
	else:
		port.set_combat_state(10, 0.35, 7)
		if not is_equal_approx(float(port.get("combo_level")), 0.5):
			failures.append("连击没有传入星港环境")
		if not is_equal_approx(float(port.get("danger_level")), 0.65):
			failures.append("基地血量没有传入危险照明")
		if int(port.get("wave_level")) != 7:
			failures.append("波次没有传入星港色调")
		port.queue_redraw()
	game.queue_free()
	if failures.is_empty():
		print("STARPORT_DYNAMICS: PASS")
	else:
		for failure in failures:
			print("STARPORT_DYNAMICS: FAIL - " + failure)
	quit(1 if not failures.is_empty() else 0)
