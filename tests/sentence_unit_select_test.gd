extends SceneTree

# 句子关卡选关接线验收：
# 1) 教材页的“本单元句子关卡”按钮对 2024 新版单元可用、对无句库的旧版高中单元禁用/明确提示；
# 2) 点击后按所选单元（示例：八上 Unit 8）开局，句子确实来自该单元，不偷偷回退到第一单元；
# 3) 句库缺失的单元调用入口不会偷偷开始别的单元。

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
	root.get_node("UpgradeSystem").enabled = false
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sentence_dragons.json")).get("units", {})
	var target_key := "pep-junior-g8-s1::u8"
	if not units.has(target_key):
		failures.append("缺少目标单元句库：" + target_key)
		_finish()
		return
	var target_items: Array = units[target_key].get("items", [])
	var overlay = game.vocab_overlay
	game._on_vocab_pressed()
	await _wait(2)
	if overlay == null or not overlay.visible:
		failures.append("词库/教材选择页没有打开")
		_finish()
		return
	# 旧版高中单元没有新版句库：按钮应禁用并给出明确提示，不能开错关卡
	overlay._on_book_selected("pep2019-compulsory-1")
	overlay._on_unit_selected("u1")
	if not overlay._btn_unit_sentence.disabled:
		failures.append("没有句库的旧版单元按钮未禁用")
	game._on_unit_sentence_requested("pep2019-compulsory-1", "u1")
	await _wait(2)
	if G.is_game_active or G.sentence_mode:
		failures.append("缺失句库的单元仍然偷偷开始了句子关卡")
	if overlay._sentence_status == null or not overlay._sentence_status.visible:
		failures.append("缺失句库时没有明确提示")
	# 选择八上 Unit 8（非默认第一单元）
	overlay._on_book_selected("pep-junior-g8-s1")
	overlay._on_unit_selected("u8")
	if overlay._btn_unit_sentence.disabled:
		failures.append("八上 Unit 8 句子关卡按钮被禁用")
	if not String(overlay._btn_unit_sentence.text).contains("5"):
		failures.append("句子关卡按钮没有标出 5 句：" + overlay._btn_unit_sentence.text)
	overlay._btn_unit_sentence.pressed.emit()
	await _wait(6)
	if not G.sentence_mode or not G.is_game_active:
		failures.append("点击句子关卡按钮后没有进入句子模式")
		_finish()
		return
	if String(G.sentence_unit_key) != target_key:
		failures.append("句子关卡没有使用所选单元：%s" % G.sentence_unit_key)
	if overlay.visible:
		failures.append("进入句子关卡后选关页没有关闭")
	var dragons = get_nodes_in_group("sentence_dragons")
	var expected := String((target_items[0] as Dictionary).get("en", ""))
	if dragons.size() != 1:
		failures.append("开局后场上机甲数量不是 1：%d" % dragons.size())
	else:
		var got := String(dragons[0].sentence)
		if got != expected:
			failures.append("首句不是八上 Unit 8 的第一句：%s ≠ %s" % [got, expected])
		if String(dragons[0].sentence_cn) != String((target_items[0] as Dictionary).get("cn", "")):
			failures.append("机甲中文提示不是所选单元句子")
	var tier := String(game.tier_label.text)
	if not tier.contains(String(units[target_key].get("title", ""))):
		failures.append("HUD 没有显示所选教材单元：" + tier)
	print("CHECK 句子选关：%s 首句=%s" % [target_key, expected if dragons.size() > 0 else "无"])
	_finish()

func _finish():
	if failures.is_empty():
		print("SENTENCE_UNIT_SELECT: PASS")
	else:
		for f in failures:
			print("SENTENCE_UNIT_SELECT: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
