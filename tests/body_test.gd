extends SceneTree

# 回归测试：敌人本体 = 单词 emoji（图词关联的主要手段）
#  1) 带图单词：EmojiBody 显示同一个 emoji，且居中对齐在敌人中心
#  2) 不带图单词：EmojiBody 为空，不留一个空白方块挡住身体
#  3) emoji 本身不被类型染色（染色只给身体图形，否则 🐺 会被染成绿色）
#  4) 身体贴图换成了无表情的 enemy_body_*.svg，emoji 不会被画上去的笑脸干扰
var game = null
var ticks := 0
var phase := "setup"
var failures: Array[String] = []
var G = null
var WB = null


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		var us = root.get_node_or_null("/root/UpgradeSystem")
		if us != null:
			us.enabled = false
		return false

	match phase:
		"setup":
			if ticks > 5:
				G.is_game_active = true
				phase = "check"
				ticks = 0
		"check":
			if ticks < 3:
				return false
			# 不等刷怪计时器（无头帧率很高，等不到），直接催几下刷怪
			var spawner = game.get_node_or_null("EnemySpawner")
			if spawner != null:
				for i in 5:
					spawner.call("_on_spawn_timer_timeout")
			G.is_game_active = true
			_check_all()
			_check_no_emoji_case()
			phase = "report"
		"report":
			if failures.is_empty():
				print("TEST: PASS")
			else:
				for f in failures:
					print("TEST: FAIL - ", f)
			quit(0 if failures.is_empty() else 1)
			return true
	return false


func _check_all() -> void:
	var checked := 0
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var word: String = String(e.get("word"))
		if word == "":
			continue
		var emoji: String = String(e.get("word_emoji"))
		var body = e.get_node_or_null("EmojiBody")
		if body == null:
			failures.append("%s 没有 EmojiBody 节点" % word)
			continue
		if emoji == "":
			if String(body.text) != "":
				failures.append("%s 没有图却显示了 emoji「%s」" % [word, body.text])
		else:
			if String(body.text) != emoji:
				failures.append("%s 身体 emoji 是「%s」，应为「%s」" % [word, body.text, emoji])
			# 居中：label 的中心应当落在敌人原点（容差 8px）
			var cx: float = (float(body.offset_left) + float(body.offset_right)) * 0.5
			var cy: float = (float(body.offset_top) + float(body.offset_bottom)) * 0.5
			if absf(cx) > 8.0 or absf(cy) > 8.0:
				failures.append("%s 的 emoji 没居中（%.1f, %.1f）" % [word, cx, cy])
			var fsize: int = int(body.get_theme_font_size("font_size"))
			if fsize < 24:
				failures.append("%s 的 emoji 字号只有 %d，看不清" % [word, fsize])
		# 染色只加在身体图形上，敌人本身必须是白色（不然 emoji 会被染色）
		if Color(e.get("modulate")) != Color.WHITE:
			failures.append("%s 的敌人节点被染色了（%s），会把 emoji 一起染色" % [word, str(e.get("modulate"))])
		var spr = e.get_node_or_null("Sprite2D")
		if spr == null:
			failures.append("%s 没有 Sprite2D" % word)
		else:
			var path: String = String(spr.texture.resource_path)
			if not path.contains("enemy_body_"):
				failures.append("%s 的身体贴图还是 %s（应当是无表情的 enemy_body_*.svg）" % [word, path])
		checked += 1
		if checked >= 6:
			break
	print("CHECK 检查了 ", checked, " 只敌人")
	if checked == 0:
		failures.append("没抓到任何带词的敌人，测试没生效")


## 人工造一只「没有 emoji」的敌人，确认不会留空白方块
func _check_no_emoji_case() -> void:
	var plain: Array = []
	for it in WB.words:
		if String(it.get("e", "")) == "":
			plain.append(it)
	if plain.is_empty():
		print("CHECK 词库里没有无图单词，跳过")
		return
	var scene = load("res://scenes/Enemy.tscn")
	var e = scene.instantiate()
	game.get_node("HBoxContainer/MiddlePanel").add_child(e)
	e.setup("STANDARD")
	e.set_word_data(plain[0])
	var body = e.get_node_or_null("EmojiBody")
	if body == null:
		failures.append("无图单词的敌人没有 EmojiBody")
	elif String(body.text) != "":
		failures.append("无图单词 %s 显示了 emoji「%s」" % [String(plain[0].get("w")), body.text])
	print("CHECK 无图单词 ", String(plain[0].get("w")), " -> emoji「", "" if body == null else String(body.text), "」")
