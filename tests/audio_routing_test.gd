extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game_feel = root.get_node_or_null("GameFeel")
	if game_feel == null or not game_feel._streams.has("backspace"):
		failures.append("退格机械音效未加载")
	elif game_feel._mixer._bus_for("backspace") != "Typing":
		failures.append("退格音效没有路由到 Typing 总线")
	elif not game_feel._stream_variants.has("backspace") or game_feel._stream_variants.backspace.size() < 5:
		failures.append("退格音效变体不足")
	var master := AudioServer.get_bus_index("Master")
	var ui := AudioServer.get_bus_index("UI")
	if master < 0 or ui < 0:
		failures.append("音频总线未创建")
	else:
		var has_limiter := false
		for i in range(AudioServer.get_bus_effect_count(master)):
			if AudioServer.get_bus_effect(master, i) is AudioEffectLimiter:
				has_limiter = true
		if not has_limiter:
			failures.append("Master 总线缺少峰值限制器")
	var game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.call("_play_tone", 660.0, 0.08, 0.12)
	var routed := false
	for child in game.get_children():
		if child is AudioStreamPlayer and child.bus == "UI":
			routed = true
	if not routed:
		failures.append("界面提示音没有经过 UI 总线")
	game.queue_free()
	if failures.is_empty():
		print("AUDIO_ROUTING: PASS")
	else:
		for failure in failures:
			print("AUDIO_ROUTING: FAIL - " + failure)
	quit(1 if not failures.is_empty() else 0)
