extends SceneTree

func _initialize():
	call_deferred("_run")

func _run() -> void:
	var errors := PackedStringArray()
	for kind in ["STANDARD","SCOUT","TANK","FROST","HEAL","BOMB","PISTOL","RIFLE","SMG","SHOTGUN","SNIPER","LASER","ROCKET","GRENADE","FLAME","POWER","ICE","SHIELD","SPEED","hero"]:
		var path := "res://assets/dock/%s.svg" % kind
		if not ResourceLoader.exists(path):
			errors.append("missing sprite: "+path)
		else:
			var text := FileAccess.get_file_as_string(path)
			if not text.contains("<svg") or not text.contains("stroke=") or text.length() < 400:
				errors.append("invalid / empty layered SVG: "+path)
	var scene: Node = load("res://scenes/Enemy.tscn").instantiate()
	scene.setup("BOSS")
	scene.set_boss_words([{"w":"STAR"},{"w":"WING"},{"w":"CORE"},{"w":"DRAGON"},{"w":"FLARE"}])
	root.add_child(scene)
	await process_frame
	if scene.get_node_or_null("StarDragon") == null:
		errors.append("boss dragon rig missing")
	else:
		scene.boss_word_index = 2
		scene.get_node("StarDragon").sync(scene)
		if scene.get_node("StarDragon").stage != 2:
			errors.append("armor stage not driven by boss_word_index")
	if errors.is_empty():
		print("TEST: PASS - 20 original sprite assets load; boss word-index armor sync verified")
	else:
		for e in errors: push_error(e)
	scene.queue_free()
	quit(0 if errors.is_empty() else 1)
