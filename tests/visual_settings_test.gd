extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1152, 648)
	var gf = root.get_node("/root/GameFeel")
	var global_state = root.get_node("/root/Global")
	var game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var picker: OptionButton = game.find_child("EffectQualityPicker", true, false)
	var motion: CheckButton = game.find_child("ReducedMotionToggle", true, false)
	if picker == null or motion == null:
		failures.append("主菜单缺少特效档位或减少动态效果设置")
	else:
		if picker.item_count != 3:
			failures.append("特效档位数量异常：%d" % picker.item_count)
		picker.select(0)
		picker.item_selected.emit(0)
		if gf.effect_quality != 0:
			failures.append("低特效设置没有应用")
		motion.button_pressed = true
		motion.toggled.emit(true)
		if not gf.reduced_motion:
			failures.append("减少动态效果设置没有应用")
		gf.do_shake(9.0)
		if gf._shake_strength > 0.0:
			failures.append("减少动态效果开启时仍然触发屏幕震动")
		var was_active: bool = global_state.is_game_active
		global_state.is_game_active = true
		gf.do_hitstop(0.1)
		if not is_equal_approx(Engine.time_scale, 1.0):
			failures.append("减少动态效果开启时仍然触发顿帧")
		global_state.is_game_active = was_active
		var config := ConfigFile.new()
		if config.load("user://audio_settings.cfg") != OK:
			failures.append("视听设置没有保存到用户配置")
		elif int(config.get_value("visual", "quality", -1)) != 0 or not bool(config.get_value("visual", "reduced_motion", false)):
			failures.append("保存的画质或减少动态效果设置不匹配")
		gf.set_effect_quality(2)
		gf.set_reduced_motion(false)
	if failures.is_empty():
		print("VISUAL_SETTINGS: PASS")
	else:
		for failure in failures:
			print("VISUAL_SETTINGS: FAIL - " + failure)
	quit(1 if not failures.is_empty() else 0)
