extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gf = root.get_node_or_null("/root/GameFeel")
	if gf == null:
		failures.append("GameFeel autoload 未启动")
	else:
		var expected := ["menu", "main", "boss", "sentence", "victory", "retry", "drums", "lead"]
		var players: Dictionary = gf.get("_bgm_players")
		for track in expected:
			if not players.has(track):
				failures.append("缺少音乐播放器：" + track)
				continue
			var player: AudioStreamPlayer = players[track]
			if not player.stream is AudioStreamWAV:
				failures.append("音乐流无效：" + track)
				continue
			var stream: AudioStreamWAV = player.stream
			var minimum_seconds := 60.0 if track in ["menu", "main", "boss", "sentence"] else 10.0
			if stream.get_length() < minimum_seconds:
				failures.append("音乐过短：%s %.1fs" % [track, stream.get_length()])
			if stream.loop_mode != AudioStreamWAV.LOOP_FORWARD:
				failures.append("音乐没有循环：" + track)
			var frames := int(stream.data.size() / (4 if stream.stereo else 2))
			if stream.loop_end != frames - 1:
				failures.append("循环帧数不匹配：%s %d/%d" % [track, stream.loop_end, frames])
		gf.play_bgm("menu", 0.01)
		if not gf.is_bgm_playing("menu"):
			failures.append("菜单音乐没有播放")
		gf.play_bgm("main", 0.01)
		gf.set_combo_intensity(5)
		var drums: AudioStreamPlayer = players.get("drums")
		var lead: AudioStreamPlayer = players.get("lead")
		if drums == null or not drums.playing:
			failures.append("x5 连击没有加入打击乐分轨")
		if lead != null and lead.playing:
			failures.append("x5 连击提前加入了主旋律分轨")
		gf.set_combo_intensity(10)
		if lead == null or not lead.playing:
			failures.append("x10 连击没有加入主旋律分轨")
		gf.set_combo_intensity(0)
		if gf.get("_combo_tier") != 0:
			failures.append("连击中断后音乐层级没有复位")
		gf.play_bgm("sentence", 0.01)
		if not gf.is_bgm_playing("sentence"):
			failures.append("句子模式音乐没有播放")
		gf.play_bgm("boss", 0.01)
		if not gf.is_bgm_playing("boss"):
			failures.append("Boss 音乐没有播放")
		gf.play_bgm("victory", 0.01)
		if not gf.is_bgm_playing("victory"):
			failures.append("胜利音乐没有播放")
		gf.play_bgm("retry", 0.01)
		if not gf.is_bgm_playing("retry"):
			failures.append("结算音乐没有播放")
		gf.reset()
	if failures.is_empty():
		print("BGM TEST: PASS")
	else:
		for failure in failures:
			print("BGM TEST: FAIL - " + failure)
	quit(1 if not failures.is_empty() else 0)
