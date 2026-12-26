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
	for kind in ["STANDARD", "SCOUT", "TANK", "FROST", "HEAL", "BOMB"]:
		var mob: Node = load("res://scenes/Enemy.tscn").instantiate()
		mob.setup(kind)
		root.add_child(mob)
		await process_frame
		var old_body: Sprite2D = mob.get_node("Sprite2D")
		var rig: Sprite2D = mob.get_node_or_null("DockyardChassis")
		var visible_count := 0
		for sprite in mob.find_children("*", "Sprite2D", true, false):
			if sprite.is_visible_in_tree(): visible_count += 1
		if old_body.visible or rig == null or not rig.is_visible_in_tree() or visible_count != 1:
			errors.append("%s should show only the new chassis (old=%s rig=%s visible=%d)" % [kind, str(old_body.visible), str(rig != null), visible_count])
		mob.queue_free()
	if errors.is_empty():
		print("TEST: PASS - 20 sprite assets, boss armor sync, 6 mobs show a single new chassis")
	else:
		for e in errors: push_error(e)
	scene.queue_free()
	quit(0 if errors.is_empty() else 1)
