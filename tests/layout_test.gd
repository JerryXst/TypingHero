extends SceneTree

# 战场整洁度回归测试：
#  - 单词标签只有两行（emoji+单词 / 中文），例句不许再贴在敌人头上
#  - 敌人永远待在战场内，不会压到左右侧栏
#  - 同一高度上的敌人横向拉开，标签不会叠在一起
#  - 场上敌人数有上限（窗口越窄上限越小）
#  - 窗口尺寸变化后已有敌人会被拉回战场内

var game = null
var G = null
var WB = null
var step := 0
var ticks := 0
var failures: Array = []


func _process(_delta: float) -> bool:
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		# 这个测试不测强化卡：关掉，免得清空波次时把整个测试暂停住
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
				_check_panels()
				_spawn(14)
				step = 1
				ticks = 0
		1:
			if ticks >= 30:
				_check_field("1152x648")
				root.size = Vector2i(1704, 960)
				step = 2
				ticks = 0
		2:
			if ticks >= 120:
				_check_field("1704x960")
				_spawn(14)
				step = 3
				ticks = 0
		3:
			if ticks >= 30:
				_check_field("1704x960 补刷")
				root.size = Vector2i(900, 600)
				step = 4
				ticks = 0
		4:
			if ticks >= 30:
				_check_field("900x600 缩窗后")
				root.size = Vector2i(1920, 1080)
				step = 5
				ticks = 0
		5:
			if ticks >= 30:
				_check_field("1920x1080")
				root.size = Vector2i(2304, 1296)
				step = 6
				ticks = 0
		6:
			if ticks >= 30:
				_check_field("2304x1296 原生分辨率")
				_report()
				quit()
	return false


func _spawn(n: int) -> void:
	var sp = game.get_node_or_null("EnemySpawner")
	for i in range(n):
		sp._on_spawn_timer_timeout()


func _mid() -> Control:
	return game.get_node("HBoxContainer/MiddlePanel") as Control


func _check_panels() -> void:
	var left := game.get_node("HBoxContainer/LeftPanel") as Control
	var right := game.get_node("HBoxContainer/RightPanel") as Control
	var mid := _mid()
	print("CHECK 面板宽度 左=%d 中=%d 右=%d" % [left.size.x, mid.size.x, right.size.x])
	if mid.size.x <= left.size.x + right.size.x:
		failures.append("战场没有比两侧栏加起来更宽（%d vs %d）" % [mid.size.x, left.size.x + right.size.x])
	if not mid.clip_contents:
		failures.append("战场没有开 clip_contents，敌人会画到侧栏上")


func _check_field(tag: String) -> void:
	var mid := _mid()
	var width: float = mid.size.x
	var alive: Array = []
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or bool(e.get("is_dying")):
			continue
		alive.append(e)
	print("CHECK[%s] viewport=%s 战场宽=%d 敌人数=%d" % [tag, str(root.size), width, alive.size()])

	var seen_words := {}
	for e in alive:
		var word := String(e.get("word"))
		var pos: Vector2 = (e as Node2D).position
		var lbl := e.get_node("WordLabel") as RichTextLabel
		var raw := lbl.text
		var lines := raw.count("[center]")
		if lines > 2:
			failures.append("[%s] %s 的标签有 %d 行，战场会乱" % [tag, word, lines])
		if raw.contains(".") and String(e.get("word_example")) != "" and raw.contains(String(e.get("word_example")).left(12)):
			failures.append("[%s] %s 把例句贴在战场上了" % [tag, word])
		if pos.x < 40.0 or pos.x > width - 40.0:
			failures.append("[%s] %s 跑到战场外 x=%.0f（宽 %.0f）" % [tag, word, pos.x, width])
		seen_words[word] = true

	if alive.size() > 8:
		failures.append("[%s] 场上敌人 %d 只，超过上限" % [tag, alive.size()])

	# 同一高度带上的敌人不能重叠
	var overlap := 0
	for i in range(alive.size()):
		for j in range(i + 1, alive.size()):
			var a: Vector2 = (alive[i] as Node2D).position
			var b: Vector2 = (alive[j] as Node2D).position
			if absf(a.y - b.y) < 40.0 and absf(a.x - b.x) < 65.0:
				overlap += 1
				print("  重叠: %s(%d,%d) 与 %s(%d,%d)" % [
					String(alive[i].get("word")), a.x, a.y,
					String(alive[j].get("word")), b.x, b.y])
	if overlap > 0:
		failures.append("[%s] 有 %d 对敌人挤在一起" % [tag, overlap])


func _report() -> void:
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("FAIL: ", f)
		print("TEST: FAIL")
