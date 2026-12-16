extends SceneTree

## 单词图鉴 + 主题挑战局回归测试（适配 4000+ 词分页与学段筛选）

var WB = null
var G = null
var failures: Array[String] = []
var done := false


func _process(_delta: float) -> bool:
	if done:
		return false
	done = true
	WB = root.get_node_or_null("/root/WordBank")
	G = root.get_node_or_null("/root/Global")
	if WB == null or G == null:
		failures.append("autoload 没加载")
		return _report()
	_check_themes()
	_check_album_states()
	_check_theme_run_words()
	_check_theme_score()
	_check_lesson_not_advanced()
	_check_album_ui()
	return _report()


func _report() -> bool:
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
	return true


func _check_themes() -> void:
	var total := 0
	for t in WB.THEMES:
		var key := String(t.key)
		var pool: Array = WB.words_in_theme(key)
		total += pool.size()
		if pool.size() < 8:
			failures.append("主题 %s 只有 %d 个词，图鉴里撑不满一屏" % [key, pool.size()])
		for item in pool:
			if String(item.get("t", "")) != key:
				failures.append("词 %s 的主题字段是 %s，与所在分节 %s 不一致" % [item.get("w"), item.get("t"), key])
			if String(item.get("cn", "")) == "":
				failures.append("词 %s 没有中文，图鉴卡片会空一行" % item.get("w"))
	if total != WB.words.size():
		failures.append("主题词数合计 %d != 词库总数 %d" % [total, WB.words.size()])
	print("TEST: themes total=", total, " sections=", WB.THEMES.size())


func _check_album_states() -> void:
	var sections: Array = WB.album_sections()
	if sections.size() != WB.THEMES.size():
		failures.append("图鉴分节数 %d != 主题数 %d" % [sections.size(), WB.THEMES.size()])
	var animal := {}
	for s in sections:
		if String(s.get("key", "")) == "animal":
			animal = s
	if animal.is_empty():
		failures.append("图鉴里找不到动物节")
		return
	var words: Array = animal.get("words", [])
	if words.is_empty():
		failures.append("动物节里没有卡片")
		return
	var first: Dictionary = words[0]
	if String(first.get("state", "")) != "locked":
		failures.append("干净存档下第一张卡应该是 locked，实际 %s" % first.get("state"))
	var mastered_before := int(animal.get("mastered", 0))
	var word := String(first.get("w", ""))
	WB.record_result(word, true)
	var mid := _section("animal")
	if String((mid.get("words", [])[0] as Dictionary).get("state", "")) != "learning":
		failures.append("打对一次后应该是 learning，实际 %s" % String((mid.get("words", [])[0] as Dictionary).get("state", "")))
	for i in 2:
		WB.record_result(word, true)
	if not WB.is_mastered(word):
		failures.append("同一个词连对 3 次没算掌握")
	var after := _section("animal")
	if int(after.get("mastered", 0)) != mastered_before + 1:
		failures.append("掌握后图鉴掌握数没涨：%d -> %d" % [mastered_before, int(after.get("mastered", 0))])
	if String((after.get("words", [])[0] as Dictionary).get("state", "")) != "mastered":
		failures.append("掌握后卡片状态还是 %s" % String((after.get("words", [])[0] as Dictionary).get("state", "")))
	print("TEST: album animal mastered=", int(after.get("mastered", 0)), " / ", int(after.get("total", 0)))


func _section(key: String) -> Dictionary:
	for s in WB.album_sections():
		if String(s.get("key", "")) == key:
			return s
	return {}


func _check_theme_run_words() -> void:
	WB.set_run_theme("animal")
	if not WB.is_theme_run():
		failures.append("set_run_theme 没生效")
	var longest := 0
	var picked := 0
	for i in 200:
		var word: Dictionary = WB.pick_word(4, [])
		if word.is_empty():
			failures.append("主题挑战抽不到词")
			break
		picked += 1
		if String(word.get("t", "")) != "animal":
			failures.append("主题挑战里抽到了非动物词 %s" % word.get("w"))
			break
		longest = maxi(longest, String(word.get("w", "")).length())
	if picked == 0:
		failures.append("主题挑战一个词都没抽到")
	print("TEST: theme run picked=", picked, " longest=", longest)
	WB.set_run_theme("")
	if WB.is_theme_run():
		failures.append("清空主题没生效")


func _check_theme_score() -> void:
	WB.record_theme_score("food", 120)
	WB.record_theme_score("food", 80)
	if WB.theme_best_score("food") != 120:
		failures.append("更低的分覆盖了主题最高分：%d" % WB.theme_best_score("food"))
	var shown := _section("food")
	if int(shown.get("best", 0)) != 120:
		failures.append("图鉴里没显示主题最高分")
	WB.save_progress()
	WB.theme_best.clear()
	WB.load_progress()
	if WB.theme_best_score("food") != 120:
		failures.append("主题最高分没存盘或没读回：%d" % WB.theme_best_score("food"))
	print("TEST: theme best persisted=", WB.theme_best_score("food"))


func _check_lesson_not_advanced() -> void:
	var before := int(WB.current_lesson_index)
	var lesson: Dictionary = WB.get_lesson(before)
	var words: Array = lesson.get("words", [])
	if words.is_empty():
		failures.append("拿不到当前关的词")
		return
	WB.set_run_theme("food")
	for item in words:
		for i in 3:
			WB.record_result(String(item.get("w", "")), true)
	if int(WB.current_lesson_index) != before:
		failures.append("主题挑战把主线关卡推进了：%d -> %d" % [before, int(WB.current_lesson_index)])
	WB.set_run_theme("")
	if int(WB.current_lesson_index) != before + 1:
		failures.append("回主线后没把攒满的关补推进：仍在第 %d 关" % int(WB.current_lesson_index))
	print("TEST: lesson index after theme run=", int(WB.current_lesson_index))


func _check_album_ui() -> void:
	var album = load("res://scripts/Album.gd").new()
	root.add_child(album)
	album.open()
	if not album.is_open():
		failures.append("图鉴打不开")
	if int(album.section_count()) != WB.THEMES.size():
		failures.append("图鉴 UI 分节数不对：%d" % int(album.section_count()))
	var tiles := 0
	for node in album.find_children("*", "PanelContainer", true, false):
		if node.get_parent() is GridContainer:
			tiles += 1
	if tiles == 0 or tiles > album.PAGE_SIZE:
		failures.append("图鉴单页卡片数异常：%d（分页上限 %d）" % [tiles, album.PAGE_SIZE])
	album.set_stage_filter("primary")
	var p_sections: Array = WB.album_sections("primary")
	var p_total := 0
	for s in p_sections:
		p_total += int(s.total)
	if p_total >= WB.words.size():
		failures.append("学段筛选 primary 没有过滤词数：%d" % p_total)
	album.close()
	if album.is_open():
		failures.append("图鉴关不掉")
	print("TEST: album ui sections=", int(album.section_count()), " paged_tiles=", tiles, " primary_total=", p_total)
	album.queue_free()
