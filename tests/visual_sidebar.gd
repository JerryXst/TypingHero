extends SceneTree

# Run with a window: verify actual pixels, not just the active word list.
func _initialize():
	_run.call_deferred()

func _run():
	for i in 5: await process_frame
	root.size = Vector2i(1152, 648)
	var game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	game._on_start_pressed()
	for i in 5: await process_frame
	var manager = game.get_node("WordManager")
	manager._on_spawn_left()
	manager._on_spawn_right()
	var original := root.canvas_transform
	var failures := 0
	for dx in [0, -4, 4, 0]:
		root.canvas_transform = original.translated(Vector2(dx, 0))
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		for side in ["LeftPanel", "RightPanel"]:
			var panel = game.get_node("HBoxContainer/" + side)
			var local := Vector2(35, 200 if side == "LeftPanel" else 130)
			var point: Vector2 = panel.get_global_transform_with_canvas() * local
			var pixel := Vector2i(point * Vector2(image.get_size()) / root.get_visible_rect().size)
			var c := image.get_pixelv(pixel)
			if c.g < 0.55:
				print("Missing card: ", side, " offset=", dx, " pixel=", pixel, " color=", c)
				failures += 1
	print("SIDEBAR: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
