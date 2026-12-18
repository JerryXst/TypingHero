extends SceneTree

# 视觉自检（真渲染）：全屏 BOSS 战
#   vis_boss_start.png  BOSS 出场：顶部倒计时条 + 大 BOSS（体型/配色）
#   vis_boss_break.png  破掉一个词：冲击波 + 「还剩 N 个」
#   vis_boss_win.png    击破：全屏冲击波
# 图是给人工看的，这里顺手把关键数据打印出来核对。

var game = null
var G = null
var boss = null
var step := 0
var ticks := 0
var phase_start := 0


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		root.size = Vector2i(1704, 960)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		G.is_game_active = true
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		return false

	ticks += 1
	match step:
		0:
			if ticks >= 4:
				_force_boss_battle()
				phase_start = Time.get_ticks_msec()
				step = 1
				ticks = 0
		1:
			# 让 BOSS 现身、横幅和倒计时都画出来
			if Time.get_ticks_msec() - phase_start > 900:
				print("BOSS 出现：type=", boss.get("type"), " mega=", boss.get("mega_boss"), " words=", (boss.boss_words as Array).size(), " speed=", boss.speed, " time_left=", G.boss_time_left)
				_shot("res://tests/vis_boss_start.png")
				boss.typed_kill()
				step = 2
				ticks = 0
		2:
			# 破词后的冲击波 + 「还剩 N 个」
			if ticks >= 6:
				print("破一个词后：index=", boss.get("boss_word_index"), " 顶部文字=", _words_text())
				_shot("res://tests/vis_boss_break.png")
				boss.typed_kill()
				boss.typed_kill()
				boss.typed_kill()
				boss.typed_kill()
				step = 3
				ticks = 0
		3:
			if ticks >= 5:
				print("击破后：boss_battle_active=", G.boss_battle_active, " wave=", G.current_wave, " shockwaves=", get_nodes_in_group("shockwave").size())
				_shot("res://tests/vis_boss_win.png")
				quit()
	return false


func _force_boss_battle() -> void:
	var sp = game.get_node_or_null("EnemySpawner")
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.remove_from_group("enemies")
			e.queue_free()
	G.current_wave = G.BOSS_BATTLE_EVERY
	G.wave_kills = G.wave_target
	G.wave_boss_active = false
	G.wave_changed.emit(G.current_wave, G.wave_kills, G.wave_target)
	sp._on_spawn_timer_timeout()
	for e in get_nodes_in_group("enemies"):
		if String(e.get("type")) == "BOSS":
			boss = e
	print("中局面板 size=", (game.get_node("HBoxContainer/MiddlePanel") as Control).size)


func _words_text() -> String:
	var panel = game.get_node_or_null("HBoxContainer/MiddlePanel/BossBattlePanel")
	if panel == null:
		return "<无面板>"
	var lbl = panel.get_node_or_null("BossWordsLabel")
	var t = panel.get_node_or_null("BossTimeLabel")
	return "%s / %s" % [lbl.text if lbl != null else "?", t.text if t != null else "?"]


func _shot(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img:
		img.save_png(path)
		print("存图 ", path, " ", img.get_size())
