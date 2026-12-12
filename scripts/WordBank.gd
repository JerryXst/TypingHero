extends Node

## Vocabulary brain for TypingHero.
##
## 词库按「单词长度」分成 4 层：3 / 4 / 5 / 6+ 个字母；每层再切成 6 个词一关的小课。
## 孩子每关只需要面对 6 个词：
##   * 反复见到同样几个词，记得住（打字教学的标准做法：少量词 + 高频重复）
##   * 一个词连续打对 3 次算掌握；漏了一次只清连击，不清历史，还能救回来
##   * 6 个词全掌握 = 通关，立刻进下一关；跨层时单词自然变长（3 → 4 → 5 → 6+）
## 关卡进度存在本地，下次打开从上一关继续，不用从头熬。

const BANK_PATH := "res://data/wordbank.json"
const SAVE_PATH := "user://typing_progress.json"
## 无头（跑测试）时用另一个存档，别把小朋友的真实进度冲掉
const TEST_SAVE_PATH := "user://typing_progress_test.json"

## 一关多少个词：少一点、多重复，才记得住
const LESSON_SIZE := 6
## 掌握一个词：连续打对这么多次
const MASTERY_STREAK := 3
## 上一关的词做复习时占的权重（远低于当前关）
const REVIEW_WEIGHT := 0.45

## 主题：图鉴墙按主题分节；主题挑战局也只出这个主题的词。
## key 与 data/wordbank.json 里每个词的 "t" 字段对应（tools/tag_themes.py 生成）。
const THEMES := [
	{"key": "animal", "cn": "动物", "icon": "🐾"},
	{"key": "food", "cn": "食物", "icon": "🍎"},
	{"key": "nature", "cn": "自然与时间", "icon": "🌳"},
	{"key": "home", "cn": "家居与交通", "icon": "🏠"},
	{"key": "people", "cn": "人物与身体", "icon": "🧍"},
	{"key": "life", "cn": "动作与常用词", "icon": "⚡"},
]
const DEFAULT_THEME := "life"

## 掌握进度或关卡变了，HUD 据此刷新
signal progress_changed
## 通关一关：cleared_index 是刚打完的，next_index 是接下来要打的
signal lesson_cleared(cleared_index: int, next_index: int)

## Full word list: [{ "w": "APPLE", "cn": "苹果", "s": "...", "e": "🍎", "tier": 1 }]
var words: Array[Dictionary] = []
## word -> { "ok": int, "miss": int, "seen": int, "streak": int }
var mastery: Dictionary = {}
## 本局练习过的词：word -> { "ok": int, "miss": int }，每局重新开始算
var run_mastery: Dictionary = {}
## 关卡表：[{ "index": 1, "tier": 1, "words": [item, ...] }, ...]，按长度从短到长排
var lessons: Array[Dictionary] = []
## 当前在第几关（1 起）
var current_lesson_index: int = 1
## 主题挑战局正在用的主题（空 = 主线关卡）
var run_theme: String = ""
## 每个主题挑战的最高分：theme -> score
var theme_best: Dictionary = {}

var _by_tier: Dictionary = {}   # tier(int) -> Array[Dictionary]
var _by_theme: Dictionary = {}  # theme(String) -> Array[Dictionary]
var _loaded: bool = false
var _save_dirty: bool = false


func _ready() -> void:
	load_bank()
	if is_test_mode():
		# 无头测试共用一份存档会互相污染（上一轮留下的 miss 会让下一轮断言失败），
		# 每次跑测试都从干净存档开始。
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
	load_progress()
	Global.game_started.connect(start_run)


## 无头 / --script 跑测试时不碰玩家的真实存档
func is_test_mode() -> bool:
	return DisplayServer.get_name() == "headless" or OS.get_cmdline_args().has("--script")


# ---------------------------------------------------------------- loading

func load_bank() -> void:
	words.clear()
	_by_tier = {1: [], 2: [], 3: [], 4: []}
	_by_theme = {}
	if not FileAccess.file_exists(BANK_PATH):
		push_warning("WordBank: missing %s" % BANK_PATH)
		_loaded = true
		return
	var file := FileAccess.open(BANK_PATH, FileAccess.READ)
	if file == null:
		push_warning("WordBank: cannot open %s" % BANK_PATH)
		_loaded = true
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("WordBank: wordbank.json is not valid JSON")
		_loaded = true
		return

	for entry in parsed.get("words", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var w := String(entry.get("w", "")).strip_edges().to_upper()
		if w.length() < 3 or w.length() > 12:
			continue
		if not w.is_valid_identifier():   # A-Z only, no digits or symbols
			continue
		var tier := tier_for_length(w.length())
		var theme := String(entry.get("t", DEFAULT_THEME))
		if not has_theme(theme):
			theme = DEFAULT_THEME
		var item := {
			"w": w,
			"cn": String(entry.get("cn", "")),
			"s": String(entry.get("s", "")),
			"e": String(entry.get("e", "")),
			"t": theme,
			"tier": tier,
		}
		words.append(item)
		_by_tier[tier].append(item)
		if not _by_theme.has(theme):
			_by_theme[theme] = []
		_by_theme[theme].append(item)

	rebuild_lessons()
	_loaded = true
	print_verbose("WordBank: loaded %d words, %d lessons" % [words.size(), lessons.size()])


## 按长度分层。切点按词库实际长度分布定，让每层都有足够的词：
## 3 个字母 36 个、4 个字母 84 个、5 个字母 45 个、6+ 字母 41 个
func tier_for_length(length: int) -> int:
	if length <= 3:
		return 1
	if length == 4:
		return 2
	if length == 5:
		return 3
	return 4


## 每层切成 6 个词一关，关号跨层连续递增（第 1 关 3 个字母，往上关关变长）
func rebuild_lessons() -> void:
	lessons.clear()
	var index := 1
	for tier in [1, 2, 3, 4]:
		var pool: Array = _by_tier.get(tier, [])
		var i := 0
		while i < pool.size():
			var chunk: Array[Dictionary] = []
			for j in range(i, mini(i + LESSON_SIZE, pool.size())):
				chunk.append(pool[j])
			lessons.append({"index": index, "tier": tier, "words": chunk})
			index += 1
			i += LESSON_SIZE


func tier_histogram_text() -> String:
	var parts := PackedStringArray()
	for tier in [1, 2, 3, 4]:
		parts.append("T%d=%d" % [tier, _by_tier.get(tier, []).size()])
	return ", ".join(parts)


func is_loaded() -> bool:
	return _loaded and not words.is_empty()


## 这一层对应几个字母（HUD / 通关提示用）
func tier_letters(tier: int) -> String:
	if tier <= 1:
		return "3"
	if tier == 2:
		return "4"
	if tier == 3:
		return "5"
	return "6+"


# ---------------------------------------------------------------- lessons

func lesson_count() -> int:
	return lessons.size()


func get_lesson(index: int) -> Dictionary:
	if index < 1 or index > lessons.size():
		return {}
	return lessons[index - 1]


func current_lesson() -> Dictionary:
	return get_lesson(current_lesson_index)


func lesson_total(index: int) -> int:
	return (get_lesson(index).get("words", []) as Array).size()


func lesson_mastered(index: int) -> int:
	var count := 0
	for item in get_lesson(index).get("words", []):
		if is_mastered(String(item.w)):
			count += 1
	return count


## HUD / 结算用：{ index, tier, letters, total, mastered, last }
func lesson_progress() -> Dictionary:
	var lesson := current_lesson()
	if lesson.is_empty():
		return {"index": 1, "tier": 1, "letters": "3", "total": 0, "mastered": 0, "last": true}
	var index := int(lesson.index)
	var total := lesson_total(index)
	return {
		"index": index,
		"tier": int(lesson.tier),
		"letters": tier_letters(int(lesson.tier)),
		"total": total,
		"mastered": lesson_mastered(index),
		"last": index >= lessons.size(),
	}


## HUD 一行：「第 5 关 · 4 字母 · 2/6」
func lesson_summary() -> String:
	var p := lesson_progress()
	var tail := "已通关" if int(p.total) > 0 and int(p.mastered) >= int(p.total) else "%d/%d" % [int(p.mastered), int(p.total)]
	return "第%d关·%s字母·%s" % [int(p.index), String(p.letters), tail]


## 下一关是什么：给通关横幅用
func next_lesson_hint() -> String:
	var lesson := current_lesson()
	if lesson.is_empty():
		return ""
	return "第 %d 关 · %s 个字母的单词" % [int(lesson.index), tier_letters(int(lesson.tier))]


## 当前该考哪一层（长度）。刷怪上限等按这个算
func current_tier(_elapsed: float = 0.0) -> int:
	var lesson := current_lesson()
	if lesson.is_empty():
		return 1
	return int(lesson.tier)


## 兼容旧接口
func max_tier_for_time(elapsed: float) -> int:
	return current_tier(elapsed)


func tier_summary() -> String:
	return lesson_summary()


func tier_progress() -> Dictionary:
	var p := lesson_progress()
	return {
		"tier": int(p.tier),
		"mastered": int(p.mastered),
		"need": int(p.total),
		"next_tier": 0 if bool(p.last) else int(p.index) + 1,
	}


# ---------------------------------------------------------------- selection

## 这个词算不算已经掌握：连续打对够次数（漏过一次就要重新连）
func is_mastered(word: String) -> bool:
	var record: Dictionary = mastery.get(String(word).to_upper(), {})
	if record.is_empty():
		return false
	return int(record.get("streak", 0)) >= MASTERY_STREAK


func mastered_in_tier(tier: int) -> int:
	var count := 0
	for item in _by_tier.get(tier, []):
		if is_mastered(item.w):
			count += 1
	return count


func tier_size(tier: int) -> int:
	return _by_tier.get(tier, []).size()


## 抽下一个词：只从「当前关 + 上一关（复习）」里出。
## 这样一局里反复见到同样 6 个词，才记得住；难度靠换关推进，不是靠词池变大。
func pick_word(_max_tier: int = 4, exclude: Array = []) -> Dictionary:
	if not is_loaded():
		return {}
	var skip := {}
	for w in exclude:
		skip[String(w).to_upper()] = true

	if run_theme != "":
		return _pick_theme_word(skip)

	var pool: Array[Dictionary] = []
	var weights := PackedFloat32Array()

	var lesson := current_lesson()
	for item in lesson.get("words", []):
		if skip.has(item.w) or is_mastered(item.w):
			continue
		pool.append(item)
		weights.append(_weight_for(item.w) * 3.0)

	var prev := get_lesson(current_lesson_index - 1)
	for item in prev.get("words", []):
		if skip.has(item.w):
			continue
		pool.append(item)
		weights.append(_weight_for(item.w) * REVIEW_WEIGHT)

	if pool.is_empty():
		# 这一关的词都在屏上了（或刚好都掌握了）：允许重复，别把战场空着
		for item in lesson.get("words", []):
			pool.append(item)
			weights.append(1.0)
	if pool.is_empty():
		for item in words:
			if skip.has(item.w):
				continue
			pool.append(item)
			weights.append(1.0)
	if pool.is_empty():
		return {}
	return pool[_weighted_index(weights)]


func _weight_for(word: String) -> float:
	var record: Dictionary = mastery.get(word, {})
	if record.is_empty():
		return 2.0                      # brand new words are attractive
	var miss := int(record.get("miss", 0))
	var streak := int(record.get("streak", 0))
	var weight := 1.0 + float(miss) * 1.2 - float(streak) * 0.4
	return clampf(weight, 0.25, 4.0)


func _weighted_index(weights: PackedFloat32Array) -> int:
	var total := 0.0
	for w in weights:
		total += w
	if total <= 0.0:
		return 0
	var roll := randf() * total
	for i in range(weights.size()):
		roll -= weights[i]
		if roll <= 0.0:
			return i
	return weights.size() - 1


func lookup(word: String) -> Dictionary:
	var key := word.to_upper()
	for item in words:
		if item.w == key:
			return item
	return {}


# ---------------------------------------------------------------- mastery

func record_result(word: String, correct: bool) -> void:
	var key := String(word).to_upper()
	var record: Dictionary = (mastery.get(key, {}) as Dictionary).duplicate()
	record["seen"] = int(record.get("seen", 0)) + 1
	if correct:
		record["ok"] = int(record.get("ok", 0)) + 1
		record["streak"] = int(record.get("streak", 0)) + 1
	else:
		record["miss"] = int(record.get("miss", 0)) + 1
		record["streak"] = 0
	record["ok"] = int(record.get("ok", 0))
	record["miss"] = int(record.get("miss", 0))
	mastery[key] = record
	var run: Dictionary = run_mastery.get(key, {"ok": 0, "miss": 0})
	if correct:
		run["ok"] = int(run.get("ok", 0)) + 1
	else:
		run["miss"] = int(run.get("miss", 0)) + 1
	run_mastery[key] = run
	_save_dirty = true
	progress_changed.emit()
	_advance_if_cleared()


## 一关里 6 个词全掌握了就通关，自动进下一关（可能连跳几关）
func _advance_if_cleared() -> void:
	if run_theme != "":
		return   # 主题挑战只是练手，不推进主线关卡
	var guard := 0
	while guard <= lessons.size():
		guard += 1
		var lesson := current_lesson()
		if lesson.is_empty():
			return
		var index := int(lesson.index)
		var total := lesson_total(index)
		if total <= 0 or lesson_mastered(index) < total:
			return
		if index >= lessons.size():
			return
		current_lesson_index = index + 1
		_save_dirty = true
		lesson_cleared.emit(index, current_lesson_index)


## 新一局开始：本局练习记录清零（累计掌握与关卡不清）
func start_run() -> void:
	run_mastery.clear()


## 本局单词本：这一局碰到过的词，打对的在前、还要练的在后
func run_word_book(limit: int = 10) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key in run_mastery.keys():
		var item := lookup(key)
		if item.is_empty():
			continue
		var run: Dictionary = run_mastery[key]
		out.append({
			"w": item.w,
			"cn": item.cn,
			"e": String(item.get("e", "")),
			"ok": int(run.get("ok", 0)),
			"miss": int(run.get("miss", 0)),
			"mastered": is_mastered(key),
		})
	out.sort_custom(func(a, b):
		if int(a.miss) != int(b.miss):
			return int(a.miss) > int(b.miss)
		return int(a.ok) > int(b.ok))
	if out.size() > limit:
		out.resize(limit)
	return out


## 结算页单词本：漏掉的排前面
func word_book(limit: int = 12) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key in mastery.keys():
		var record: Dictionary = mastery[key]
		var item := lookup(key)
		if item.is_empty():
			continue
		out.append({
			"w": item.w,
			"cn": item.cn,
			"s": item.s,
			"e": String(item.get("e", "")),
			"ok": int(record.get("ok", 0)),
			"miss": int(record.get("miss", 0)),
			"mastered": is_mastered(key),
		})
	out.sort_custom(func(a, b):
		if a.mastered != b.mastered:
			return b.mastered
		return a.ok > b.ok)
	if out.size() > limit:
		out.resize(limit)
	return out


func mastered_count() -> int:
	var count := 0
	for key in mastery.keys():
		if is_mastered(key):
			count += 1
	return count


# ---------------------------------------------------------------- themes

func has_theme(key: String) -> bool:
	for t in THEMES:
		if String(t.key) == key:
			return true
	return false


func theme_info(key: String) -> Dictionary:
	for t in THEMES:
		if String(t.key) == key:
			return t
	return {"key": DEFAULT_THEME, "cn": "常用词", "icon": "⚡"}


func theme_label(key: String) -> String:
	var info := theme_info(key)
	return "%s %s" % [String(info.icon), String(info.cn)]


func words_in_theme(key: String) -> Array:
	return _by_theme.get(key, [])


## 图鉴 / 主题卡片用：{ total, seen, mastered, best }
func theme_progress(key: String) -> Dictionary:
	var pool: Array = words_in_theme(key)
	var seen := 0
	var mastered := 0
	for item in pool:
		var word := String(item.w)
		var record: Dictionary = mastery.get(word, {})
		if not record.is_empty() and int(record.get("seen", 0)) > 0:
			seen += 1
		if is_mastered(word):
			mastered += 1
	return {"total": pool.size(), "seen": seen, "mastered": mastered, "best": theme_best_score(key)}


## 图鉴墙内容：[{ key, cn, icon, total, seen, mastered, best, words: [{w, cn, e, state}] }]
## state：locked 没见过 / learning 练过但还没掌握 / mastered 已掌握
func album_sections() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in THEMES:
		var key := String(t.key)
		var tiles: Array[Dictionary] = []
		for item in words_in_theme(key):
			var word := String(item.w)
			var record: Dictionary = mastery.get(word, {})
			var state := "locked"
			if is_mastered(word):
				state = "mastered"
			elif not record.is_empty() and int(record.get("seen", 0)) > 0:
				state = "learning"
			tiles.append({
				"w": word,
				"cn": String(item.cn),
				"e": String(item.get("e", "")),
				"state": state,
			})
		var progress := theme_progress(key)
		out.append({
			"key": key,
			"cn": String(t.cn),
			"icon": String(t.icon),
			"total": int(progress.total),
			"seen": int(progress.seen),
			"mastered": int(progress.mastered),
			"best": int(progress.best),
			"words": tiles,
		})
	return out


## 主题挑战局：只出这个主题的词。传空 = 回主线。
func set_run_theme(key: String) -> void:
	var cleaned := String(key).strip_edges()
	if cleaned != "" and not has_theme(cleaned):
		cleaned = ""
	var was_theme_run := run_theme != ""
	run_theme = cleaned
	if was_theme_run and run_theme == "":
		# 回主线：复习局里可能已经把某一关的词都打满了，补推进一下，别卡在满关不往前走
		_advance_if_cleared()


func is_theme_run() -> bool:
	return run_theme != ""


func _pick_theme_word(skip: Dictionary) -> Dictionary:
	var pool: Array = []
	var weights := PackedFloat32Array()
	var limit_tier := maxi(current_tier(), 2)   # 主题里 3 字母的词可能太少，至少放到 4 字母
	for item in words_in_theme(run_theme):
		if skip.has(String(item.w)) or int(item.get("tier", 1)) > limit_tier:
			continue
		pool.append(item)
		weights.append(_weight_for(String(item.w)))
	if pool.is_empty():
		for item in words_in_theme(run_theme):
			if skip.has(String(item.w)):
				continue
			pool.append(item)
			weights.append(1.0)
	if pool.is_empty():
		return {}
	return pool[_weighted_index(weights)]


func theme_best_score(key: String) -> int:
	return int(theme_best.get(key, 0))


## 主题挑战局结束：只记录更高的分
func record_theme_score(key: String, score: int) -> void:
	if key == "" or score <= theme_best_score(key):
		return
	theme_best[key] = score
	_save_dirty = true
	progress_changed.emit()


# ---------------------------------------------------------------- persistence

## 无头运行（自动化测试）用独立存档：测试怎么折腾都碰不到真实进度
func progress_path() -> String:
	if is_test_mode():
		return TEST_SAVE_PATH
	return SAVE_PATH


func save_progress() -> void:
	if not _save_dirty:
		return
	var file := FileAccess.open(progress_path(), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"version": 3,
		"lesson_index": current_lesson_index,
		"mastery": mastery,
		"theme_best": theme_best,
	}, "\t"))
	file.close()
	_save_dirty = false


func load_progress() -> void:
	var path := progress_path()
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var raw: Variant = parsed.get("mastery")
	if typeof(raw) == TYPE_DICTIONARY:
		var cleaned := {}
		for key in raw.keys():
			if typeof(raw[key]) != TYPE_DICTIONARY:
				continue
			cleaned[String(key).to_upper()] = _normalize_record(raw[key])
		mastery = cleaned
	var index := int(parsed.get("lesson_index", 0))
	var best: Variant = parsed.get("theme_best")
	if typeof(best) == TYPE_DICTIONARY:
		var best_clean := {}
		for key in best.keys():
			var theme_key := String(key)
			if has_theme(theme_key):
				best_clean[theme_key] = int(best[key])
		theme_best = best_clean
	if index > 0:
		current_lesson_index = clampi(index, 1, maxi(lesson_count(), 1))
	else:
		# 旧存档没存关卡：按掌握情况推一下，别让孩子从第 1 关重头打
		current_lesson_index = _guess_lesson_from_mastery()


## 旧存档没有 streak 字段：没错过的词按打对次数折算连击（已掌握的不会退回没掌握）
func _normalize_record(record: Dictionary) -> Dictionary:
	var out := {
		"ok": int(record.get("ok", 0)),
		"miss": int(record.get("miss", 0)),
		"seen": int(record.get("seen", 0)),
	}
	if record.has("streak"):
		out["streak"] = int(record["streak"])
	else:
		out["streak"] = int(out["ok"]) if int(out["miss"]) == 0 else 0
	return out


## 从掌握记录推断「打到第几关」：第一个没被全掌握的关卡
func _guess_lesson_from_mastery() -> int:
	var index := 1
	while index <= lessons.size():
		if lesson_mastered(index) < lesson_total(index):
			return index
		index += 1
	return maxi(lessons.size(), 1)


func _notification(what: int) -> void:
	# 直接关窗口退出时也把进度写盘
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		save_progress()


func reset_progress() -> void:
	mastery.clear()
	run_mastery.clear()
	theme_best.clear()
	run_theme = ""
	current_lesson_index = 1
	_save_dirty = true
	save_progress()
