extends SceneTree

# 主菜单「句子机甲关卡」入口验收：
# 当前进度所在单元没有句库（例如旧版高中教材 / 词长阶梯）时，
# 点菜单按钮必须直接进入句子关卡，不能跳去词库/教材选择页。

var failures := PackedStringArray()


func _initialize():
	_run.call_deferred()


func _wait(n: int):
	for i in n: await process_frame


func _run():
	await _wait(5)
	root.size = Vector2i(1152, 648)
	var game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	await _wait(8)
	var G = root.get_node("Global")
	var WB = root.get_node("WordBank")
	root.get_node("UpgradeSystem").enabled = false
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sentence_dragons.json")).get("units", {})
	if units.is_empty():
		failures.append("缺少句库 sentence_dragons.json")
		_finish()
		return
	# 把当前进度定位到没有句库的旧版高中单元
	WB.select_curriculum_target("pep2019-compulsory-1", "u1")
	var prog: Dictionary = WB.lesson_progress()
	if String(prog.get("unit_id", "")) != "u1":
		failures.append("测试未能定位到旧版高中单元：" + str(prog))
		_finish()
		return
	var current_key := "%s::%s" % [String(prog.get("book_id", "")), String(prog.get("unit_id", ""))]
	if units.has(current_key):
		failures.append("测试前提错误：目标单元居然有句库：" + current_key)
		_finish()
		return
	var overlay = game.vocab_overlay
	if overlay != null and overlay.visible:
		overlay.close()
	var menu_btn: Button = game.find_child("SentenceDragonButton", true, false)
	if menu_btn == null:
		failures.append("主菜单缺少句子模式入口")
		_finish()
		return
	menu_btn.pressed.emit()
	await _wait(6)
	if not G.sentence_mode or not G.is_game_active:
		failures.append("点击句子模式没有直接开始句子关卡")
		_finish()
		return
	if overlay != null and overlay.visible:
		failures.append("点击句子模式却打开了词库/教材选择页")
	if not units.has(String(G.sentence_unit_key)):
		failures.append("回退后的句子单元不在句库中：" + String(G.sentence_unit_key))
	if game.menu_overlay.visible:
		failures.append("进入句子关卡后主菜单没有隐藏")
	var dragons = get_nodes_in_group("sentence_dragons")
	if dragons.size() != 1:
		failures.append("句子关卡开局应有 1 台机甲，实际 %d" % dragons.size())
	print("CHECK 句子菜单入口：非句库单元=%s -> 直接进入 %s" % [current_key, String(G.sentence_unit_key)])
	_finish()


func _finish():
	if failures.is_empty():
		print("SENTENCE_MENU_ENTRY: PASS")
	else:
		for f in failures:
			print("SENTENCE_MENU_ENTRY: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
