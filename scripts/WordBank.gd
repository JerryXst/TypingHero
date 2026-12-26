extends Node

## Vocabulary brain for TypingHero.
##
## 支持两种教学组织模式：
##   1) curriculum（教材同步，默认）：按「学段 → 教材分册 → Unit → 小关（可配 4~12 词）」顺序推进，
##      覆盖小学 PEP（3-6 年级）、初中人教版（7-9 年级）、高中人教版 2019（必修+选修）。
##   2) length_tier（词长阶梯，经典）：按单词长度（≤3 / 4 / 5 / 6+）分层切片。
##
## 支持游戏内实时配置（每关词数、掌握连对次数、复习词权重、复现词开关）、
## 手动定位到任意分册/Unit、单 Unit 自由挑战，以及导入外部 JSON / CSV 自定义词库。

const BANK_PATH := "res://data/wordbank.json"
const SAVE_PATH := "user://typing_progress.json"
const TEST_SAVE_PATH := "/tmp/typinghero_test/typing_progress_test.json"
const CUSTOM_DIR := "user://custom_wordbanks"
const TEST_CUSTOM_DIR := "/tmp/typinghero_test/custom_wordbanks_test"

const MIN_WORD_LEN := 2
const MAX_WORD_LEN := 16

## 默认规则值（未修改配置时兜底）
const LESSON_SIZE := 6
const MASTERY_STREAK := 3
## 词长阶梯模式：每个字母层先在主线里放几小关（6 词/关），让孩子尽快见到下一层
const LADDER_LESSONS_PER_TIER := 1
const REVIEW_WEIGHT := 0.45

const DEFAULT_CONFIG := {
	"mode": "curriculum",
	"source": "builtin",
	"edition": "pep",
	"stage_filter": "all",
	"lesson_size": LESSON_SIZE,
	"mastery_streak": MASTERY_STREAK,
	"review_weight": REVIEW_WEIGHT,
	"skip_mastered_repeats": true,
}

const STAGE_LABELS := {
	"all": "全部学段",
	"primary": "小学",
	"junior": "初中",
	"senior": "高中",
}

## 主题：图鉴墙按主题分节；主题挑战局也只出这个主题的词。
const THEMES := [
	{"key": "animal", "cn": "动物", "icon": "🐾"},
	{"key": "food", "cn": "食物", "icon": "🍎"},
	{"key": "nature", "cn": "自然与时间", "icon": "🌳"},
	{"key": "home", "cn": "家居与交通", "icon": "🏠"},
	{"key": "people", "cn": "人物与身体", "icon": "🧍"},
	{"key": "life", "cn": "动作与常用词", "icon": "⚡"},
]
const DEFAULT_THEME := "life"

## 掌握进度、配置或关卡变了，HUD 据此刷新
signal progress_changed
## 通关一关：cleared_index 是刚打完的，next_index 是接下来要打的
signal lesson_cleared(cleared_index: int, next_index: int)
## 词库源或规则配置变更
signal bank_reloaded

## 词条主表：[{ "w", "cn", "s", "e", "t", "tier", "stage", "book", "unit" }]
var words: Array[Dictionary] = []
var editions: Array[Dictionary] = []
var books: Array[Dictionary] = []
var source_title: String = "人教版 (小学/初中/高中)"

## word -> { "ok": int, "miss": int, "seen": int, "streak": int }
var mastery: Dictionary = {}
## skip_mastered_repeats=false 时，按单元/课程追踪连击："book::unit::word" -> int
var unit_streaks: Dictionary = {}
## 本局练习过的词：word -> { "ok": int, "miss": int }
var run_mastery: Dictionary = {}
## 关卡表：[{ "index", "tier", "book_id", "book_name", "book_short", "stage", "stage_cn", "unit_id", "unit_name", "part", "parts_total", "words" }]
var lessons: Array[Dictionary] = []
## 当前在第几关（1 起）
var current_lesson_index: int = 1
## 记住不同词库/模式下的主线进度："source::mode::stage" -> index
var lesson_cursors: Dictionary = {}
## 当前用户规则配置
var config: Dictionary = DEFAULT_CONFIG.duplicate(true)

## 主题挑战局正在用的主题（空 = 非主题挑战）
var run_theme: String = ""
var theme_best: Dictionary = {}

## 单单元自由挑战（格式 "book_id::unit_id"，空 = 非单单元挑战）
var run_unit_key: String = ""
var unit_best: Dictionary = {}

var _word_map: Dictionary = {}   # word(String) -> item(Dictionary)
var _book_map: Dictionary = {}   # book_id(String) -> book(Dictionary)
var _by_tier: Dictionary = {}    # tier(int) -> Array[Dictionary]
var _by_theme: Dictionary = {}   # theme(String) -> Array[Dictionary]
var _loaded: bool = false
var _save_dirty: bool = false


func _ready() -> void:
	if is_test_mode():
		DirAccess.make_dir_recursive_absolute("/tmp/typinghero_test")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
		_clear_dir(TEST_CUSTOM_DIR)
	load_progress()
	load_bank()
	# 若存档记录了具体关卡，加载完词库后重新夹紧一次
	_restore_cursor_after_bank_load()
	Global.game_started.connect(start_run)


## 无头 / --script 跑测试时不碰玩家的真实存档
func is_test_mode() -> bool:
	return DisplayServer.get_name() == "headless" or OS.get_cmdline_args().has("--script")


func custom_banks_dir() -> String:
	return TEST_CUSTOM_DIR if is_test_mode() else CUSTOM_DIR


func _clear_dir(dir_path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(dir_path)
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	var da := DirAccess.open(abs_path)
	if da == null:
		return
	da.list_dir_begin()
	var fname := da.get_next()
	while fname != "":
		if not da.current_is_dir():
			da.remove(fname)
		fname = da.get_next()
	da.list_dir_end()


# ---------------------------------------------------------------- loading

func _active_bank_path() -> String:
	var src := String(config.get("source", "builtin"))
	if src.begins_with("custom:"):
		var cid := src.substr("custom:".length())
		var p := "%s/%s.json" % [custom_banks_dir(), cid]
		if FileAccess.file_exists(p):
			return p
		config["source"] = "builtin"
		_save_dirty = true
	return BANK_PATH


func load_bank() -> void:
	words.clear()
	editions.clear()
	books.clear()
	_word_map.clear()
	_book_map.clear()
	_by_tier = {1: [], 2: [], 3: [], 4: []}
	_by_theme = {}

	var path := _active_bank_path()
	if not FileAccess.file_exists(path) and path != BANK_PATH:
		config["source"] = "builtin"
		path = BANK_PATH

	if not FileAccess.file_exists(path):
		push_warning("WordBank: missing %s" % path)
		_loaded = true
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("WordBank: cannot open %s" % path)
		_loaded = true
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("WordBank: %s is not valid JSON" % path)
		_loaded = true
		return

	source_title = String(parsed.get("name", ""))
	for ed in parsed.get("editions", []):
		if typeof(ed) == TYPE_DICTIONARY:
			editions.append(ed)
	if source_title == "" and not editions.is_empty():
		source_title = String(editions[0].get("name", "人教版全套"))
	if source_title == "":
		source_title = "内置词库"

	for entry in parsed.get("words", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var w := _normalize_word_token(String(entry.get("w", "")))
		if w == "" or _word_map.has(w):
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
			"stage": String(entry.get("stage", "")),
			"book": String(entry.get("book", "")),
			"unit": String(entry.get("unit", "")),
		}
		words.append(item)
		_word_map[w] = item
		_by_tier[tier].append(item)
		if not _by_theme.has(theme):
			_by_theme[theme] = []
		_by_theme[theme].append(item)

	for raw_book in parsed.get("books", []):
		if typeof(raw_book) != TYPE_DICTIONARY:
			continue
		var bid := String(raw_book.get("id", "")).strip_edges()
		if bid == "":
			continue
		var clean_units: Array[Dictionary] = []
		for raw_unit in raw_book.get("units", []):
			if typeof(raw_unit) != TYPE_DICTIONARY:
				continue
			var uid := String(raw_unit.get("id", "")).strip_edges()
			if uid == "":
				continue
			var uwords: Array[String] = []
			var seen_u := {}
			for uw in raw_unit.get("words", []):
				var token := _normalize_word_token(String(uw))
				if token != "" and _word_map.has(token) and not seen_u.has(token):
					seen_u[token] = true
					uwords.append(token)
			if uwords.is_empty():
				continue
			clean_units.append({
				"id": uid,
				"name": String(raw_unit.get("name", uid)),
				"words": uwords,
			})
		if clean_units.is_empty():
			continue
		var bname := String(raw_book.get("name", bid))
		var book_entry := {
			"id": bid,
			"edition": String(raw_book.get("edition", "pep")),
			"stage": String(raw_book.get("stage", "primary")),
			"stage_cn": String(raw_book.get("stage_cn", "教材")),
			"grade": int(raw_book.get("grade", 0)),
			"term": int(raw_book.get("term", 0)),
			"name": bname,
			"short": String(raw_book.get("short", bname.left(3))),
			"units": clean_units,
		}
		books.append(book_entry)
		_book_map[bid] = book_entry

	rebuild_lessons()
	_loaded = true
	bank_reloaded.emit()
	print_verbose("WordBank: loaded %d words, %d books, %d lessons" % [words.size(), books.size(), lessons.size()])


func _normalize_word_token(raw: String) -> String:
	var s := raw.strip_edges().to_upper()
	if s.length() < MIN_WORD_LEN or s.length() > MAX_WORD_LEN:
		return ""
	if not s.is_valid_identifier():
		return ""
	# is_valid_identifier 允许下划线 '_'，但输入法只支持 A-Z
	if s.contains("_"):
		return ""
	return s


## 按长度分层（用于爆炸特效色阶、刷怪上限及词长阶梯模式）
func tier_for_length(length: int) -> int:
	if length <= 3:
		return 1
	if length == 4:
		return 2
	if length == 5:
		return 3
	return 4


func lesson_size_value() -> int:
	return clampi(int(config.get("lesson_size", LESSON_SIZE)), 4, 12)


func mastery_streak_value() -> int:
	return clampi(int(config.get("mastery_streak", MASTERY_STREAK)), 1, 5)


func review_weight_value() -> float:
	return clampf(float(config.get("review_weight", REVIEW_WEIGHT)), 0.0, 1.0)


func skip_mastered_repeats_enabled() -> bool:
	return bool(config.get("skip_mastered_repeats", true))


func curriculum_mode_enabled() -> bool:
	return String(config.get("mode", "curriculum")) == "curriculum" and not books.is_empty()


## 根据当前配置重建关卡列表
func rebuild_lessons() -> void:
	lessons.clear()
	var chunk_size := lesson_size_value()
	var index := 1

	if curriculum_mode_enabled():
		var stage_filter := String(config.get("stage_filter", "all"))
		var selected_books: Array[Dictionary] = []
		for b in books:
			if stage_filter == "all" or String(b.get("stage", "")) == stage_filter:
				selected_books.append(b)
		if selected_books.is_empty():
			selected_books = books.duplicate()

		for b in selected_books:
			var bid := String(b.get("id", ""))
			var bname := String(b.get("name", bid))
			var bshort := String(b.get("short", bname.left(3)))
			var stage := String(b.get("stage", ""))
			var stage_cn := String(b.get("stage_cn", ""))
			for u in b.get("units", []):
				var uwords: Array = u.get("words", [])
				if uwords.is_empty():
					continue
				var uid := String(u.get("id", ""))
				var uname := String(u.get("name", uid))
				var parts_total := maxi(1, int(ceil(float(uwords.size()) / float(chunk_size))))
				var part := 1
				var i := 0
				while i < uwords.size():
					var chunk: Array[Dictionary] = []
					var max_tier := 1
					for j in range(i, mini(i + chunk_size, uwords.size())):
						var token := String(uwords[j])
						var item: Dictionary = _word_map.get(token, {})
						if item.is_empty():
							continue
						chunk.append(item)
						max_tier = maxi(max_tier, int(item.get("tier", 1)))
					if not chunk.is_empty():
						lessons.append({
							"index": index,
							"tier": max_tier,
							"mode": "curriculum",
							"book_id": bid,
							"book_name": bname,
							"book_short": bshort,
							"stage": stage,
							"stage_cn": stage_cn,
							"unit_id": uid,
							"unit_name": uname,
							"part": part,
							"parts_total": parts_total,
							"words": chunk,
						})
						index += 1
					part += 1
					i += chunk_size
	else:
		# 每个字母层先切成 6 词一小关；再排成「阶梯」：每层先出 LADDER_LESSONS_PER_TIER 小关，
		# 走完 2-3 → 4 → 5 → 6+ 字母，之后回头补各层剩下的词（复习区）。
		# 不这么做的话，PEP 大词库里第 1 层就有 282 个词（47 关），孩子要打 47 关 2-3 字母
		# 才第一次见到 4 字母，根本走不到 5 字母——就是用户报的「4 字母打完没有 5 字母」。
		var per_tier_chunks: Dictionary = {}
		for tier in [1, 2, 3, 4]:
			var pool: Array = _by_tier.get(tier, [])
			var chunks: Array = []
			var i := 0
			while i < pool.size():
				var chunk: Array[Dictionary] = []
				for j in range(i, mini(i + chunk_size, pool.size())):
					chunk.append(pool[j])
				chunks.append(chunk)
				i += chunk_size
			per_tier_chunks[tier] = chunks

		var ladder: Array = []
		for tier in [1, 2, 3, 4]:
			var chunks: Array = per_tier_chunks.get(tier, [])
			for k in range(mini(chunks.size(), LADDER_LESSONS_PER_TIER)):
				ladder.append({"tier": tier, "chunk": chunks[k]})
		for tier in [1, 2, 3, 4]:
			var chunks: Array = per_tier_chunks.get(tier, [])
			for k in range(mini(chunks.size(), LADDER_LESSONS_PER_TIER), chunks.size()):
				ladder.append({"tier": tier, "chunk": chunks[k]})

		for entry in ladder:
			var tier := int(entry.tier)
			lessons.append({
				"index": index,
				"tier": tier,
				"mode": "length_tier",
				"book_id": "",
				"book_name": "",
				"book_short": "",
				"stage": "",
				"stage_cn": "",
				"unit_id": "",
				"unit_name": "",
				"part": 1,
				"parts_total": 1,
				"words": entry.chunk,
			})
			index += 1

	if lessons.is_empty():
		current_lesson_index = 1
	else:
		current_lesson_index = clampi(current_lesson_index, 1, lessons.size())


func tier_histogram_text() -> String:
	var parts := PackedStringArray()
	for tier in [1, 2, 3, 4]:
		parts.append("T%d=%d" % [tier, _by_tier.get(tier, []).size()])
	return ", ".join(parts)


func is_loaded() -> bool:
	return _loaded and not words.is_empty()


func tier_letters(tier: int) -> String:
	if tier <= 1:
		return "2-3"
	if tier == 2:
		return "4"
	if tier == 3:
		return "5"
	return "6+"


# ---------------------------------------------------------------- configuration & curriculum selection

func _cursor_key() -> String:
	# 旧阶梯的数字游标指向不同词组，按已有掌握记录定位首个未完成关。
	var mode := String(config.get("mode", "curriculum"))
	return "%s::%s::%s" % [
		String(config.get("source", "builtin")),
		"length_tier_v2" if mode == "length_tier" else "curriculum_pep2024",
		String(config.get("stage_filter", "all")),
	]


func _save_current_cursor() -> void:
	lesson_cursors[_cursor_key()] = current_lesson_index


func _restore_cursor_after_bank_load() -> void:
	var key := _cursor_key()
	if lesson_cursors.has(key):
		current_lesson_index = clampi(int(lesson_cursors[key]), 1, maxi(lessons.size(), 1))
	else:
		current_lesson_index = clampi(_guess_lesson_from_mastery(), 1, maxi(lessons.size(), 1))


func get_config() -> Dictionary:
	return config.duplicate(true)


func apply_config(patch: Dictionary, rebuild: bool = true) -> void:
	_save_current_cursor()
	var need_reload := false

	if patch.has("source"):
		var new_src := String(patch["source"]).strip_edges()
		if new_src == "":
			new_src = "builtin"
		if new_src != String(config.get("source", "builtin")):
			config["source"] = new_src
			need_reload = true

	if patch.has("mode"):
		var m := String(patch["mode"])
		if m in ["curriculum", "length_tier"]:
			config["mode"] = m

	if patch.has("stage_filter"):
		var sf := String(patch["stage_filter"])
		if sf in ["all", "primary", "junior", "senior"]:
			config["stage_filter"] = sf

	if patch.has("lesson_size"):
		config["lesson_size"] = clampi(int(patch["lesson_size"]), 4, 12)

	if patch.has("mastery_streak"):
		config["mastery_streak"] = clampi(int(patch["mastery_streak"]), 1, 5)

	if patch.has("review_weight"):
		config["review_weight"] = clampf(float(patch["review_weight"]), 0.0, 1.0)

	if patch.has("skip_mastered_repeats"):
		config["skip_mastered_repeats"] = bool(patch["skip_mastered_repeats"])

	_save_dirty = true
	if need_reload:
		load_bank()
		_restore_cursor_after_bank_load()
	elif rebuild:
		rebuild_lessons()
		_restore_cursor_after_bank_load()
	save_progress()
	progress_changed.emit()


## 手动选择教材分册 / Unit 作为主线起始关卡
func select_curriculum_target(book_id: String, unit_id: String = "") -> int:
	if String(config.get("mode", "curriculum")) != "curriculum":
		config["mode"] = "curriculum"
	var book: Dictionary = _book_map.get(book_id, {})
	if not book.is_empty():
		var bstage := String(book.get("stage", ""))
		var sf := String(config.get("stage_filter", "all"))
		if sf != "all" and sf != bstage:
			config["stage_filter"] = "all"
	rebuild_lessons()

	var target_index := 1
	for lesson in lessons:
		if String(lesson.get("book_id", "")) != book_id:
			continue
		if unit_id == "" or String(lesson.get("unit_id", "")) == unit_id:
			target_index = int(lesson.index)
			break

	current_lesson_index = clampi(target_index, 1, maxi(lessons.size(), 1))
	_save_current_cursor()
	_save_dirty = true
	save_progress()
	progress_changed.emit()
	return current_lesson_index


func books_for_stage(stage: String = "all") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in books:
		if stage == "all" or String(b.get("stage", "")) == stage:
			out.append(b)
	return out


func get_book(book_id: String) -> Dictionary:
	return _book_map.get(book_id, {})


func get_unit(book_id: String, unit_id: String) -> Dictionary:
	var book := get_book(book_id)
	for u in book.get("units", []):
		if String(u.get("id", "")) == unit_id:
			return u
	return {}


func book_progress(book_id: String) -> Dictionary:
	var book := get_book(book_id)
	if book.is_empty():
		return {"total": 0, "mastered": 0, "seen": 0}
	var seen_words := {}
	var mastered := 0
	var seen := 0
	for u in book.get("units", []):
		for token in u.get("words", []):
			var w := String(token)
			if seen_words.has(w):
				continue
			seen_words[w] = true
			if is_mastered(w):
				mastered += 1
			var rec: Dictionary = mastery.get(w, {})
			if not rec.is_empty() and int(rec.get("seen", 0)) > 0:
				seen += 1
	return {"total": seen_words.size(), "mastered": mastered, "seen": seen}


func unit_progress(book_id: String, unit_id: String) -> Dictionary:
	var u := get_unit(book_id, unit_id)
	var uwords: Array = u.get("words", [])
	var mastered := 0
	var seen := 0
	for token in uwords:
		var w := String(token)
		if is_mastered(w):
			mastered += 1
		var rec: Dictionary = mastery.get(w, {})
		if not rec.is_empty() and int(rec.get("seen", 0)) > 0:
			seen += 1
	var key := "%s::%s" % [book_id, unit_id]
	return {
		"total": uwords.size(),
		"mastered": mastered,
		"seen": seen,
		"best": unit_best_score(key),
	}


func unit_word_items(book_id: String, unit_id: String) -> Array[Dictionary]:
	var u := get_unit(book_id, unit_id)
	var out: Array[Dictionary] = []
	for token in u.get("words", []):
		var item := lookup(String(token))
		if not item.is_empty():
			out.append(item)
	return out


func config_summary() -> String:
	var mode_str := "教材同步" if curriculum_mode_enabled() else "词长阶梯"
	var p := lesson_progress()
	if curriculum_mode_enabled() and String(p.get("book_name", "")) != "":
		return "%s · %s %s (%d/%d) · 每关%d词" % [
			source_title,
			String(p.book_name),
			_short_unit_name(String(p.unit_name)),
			int(p.part),
			int(p.parts_total),
			lesson_size_value(),
		]
	return "%s · %s · 第%d/%d关 · 每关%d词" % [
		source_title,
		mode_str,
		int(p.index),
		maxi(lesson_count(), 1),
		lesson_size_value(),
	]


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


func _lesson_streak_key(lesson: Dictionary, word: String) -> String:
	return "%s::%s::%s" % [
		String(lesson.get("book_id", "tier")),
		String(lesson.get("unit_id", str(lesson.get("index", 1)))),
		word.to_upper(),
	]


func is_lesson_word_mastered(lesson: Dictionary, word: String) -> bool:
	if skip_mastered_repeats_enabled() or String(lesson.get("mode", "length_tier")) != "curriculum":
		return is_mastered(word)
	var key := _lesson_streak_key(lesson, word)
	return int(unit_streaks.get(key, 0)) >= mastery_streak_value()


func lesson_mastered(index: int) -> int:
	var lesson := get_lesson(index)
	var count := 0
	for item in lesson.get("words", []):
		if is_lesson_word_mastered(lesson, String(item.w)):
			count += 1
	return count


## HUD / 结算用
func lesson_progress() -> Dictionary:
	var lesson := current_lesson()
	if lesson.is_empty():
		return {
			"index": 1, "tier": 1, "letters": "2-3", "total": 0, "mastered": 0, "last": true,
			"mode": "length_tier", "book_id": "", "book_name": "", "book_short": "",
			"unit_id": "", "unit_name": "", "part": 1, "parts_total": 1,
		}
	var index := int(lesson.index)
	var total := lesson_total(index)
	return {
		"index": index,
		"tier": int(lesson.tier),
		"letters": tier_letters(int(lesson.tier)),
		"total": total,
		"mastered": lesson_mastered(index),
		"last": index >= lessons.size(),
		"mode": String(lesson.get("mode", "length_tier")),
		"book_id": String(lesson.get("book_id", "")),
		"book_name": String(lesson.get("book_name", "")),
		"book_short": String(lesson.get("book_short", "")),
		"unit_id": String(lesson.get("unit_id", "")),
		"unit_name": String(lesson.get("unit_name", "")),
		"part": int(lesson.get("part", 1)),
		"parts_total": int(lesson.get("parts_total", 1)),
	}


func _short_unit_name(unit_name: String) -> String:
	if unit_name.begins_with("Welcome"):
		return "预备"
	if unit_name.begins_with("Unit "):
		var rest := unit_name.substr(5).strip_edges()
		var sp := rest.find(" ")
		var num := rest if sp < 0 else rest.substr(0, sp)
		return "U%s" % num
	return unit_name.left(6)


## HUD 一行
func lesson_summary() -> String:
	var p := lesson_progress()
	var tail := "已通关" if int(p.total) > 0 and int(p.mastered) >= int(p.total) else "%d/%d" % [int(p.mastered), int(p.total)]
	if String(p.mode) == "curriculum" and String(p.book_short) != "":
		var ulabel := _short_unit_name(String(p.unit_name))
		if int(p.parts_total) > 1:
			return "%s %s(%d/%d)·%s" % [String(p.book_short), ulabel, int(p.part), int(p.parts_total), tail]
		return "%s %s·%s" % [String(p.book_short), ulabel, tail]
	return "第%d关·%s字母·%s" % [int(p.index), String(p.letters), tail]


## 下一关提示：给通关横幅用
func next_lesson_hint() -> String:
	var lesson := current_lesson()
	if lesson.is_empty():
		return ""
	if String(lesson.get("mode", "")) == "curriculum" and String(lesson.get("book_name", "")) != "":
		var part_str := ""
		if int(lesson.get("parts_total", 1)) > 1:
			part_str = " (%d/%d)" % [int(lesson.part), int(lesson.parts_total)]
		return "%s · %s%s" % [String(lesson.book_name), String(lesson.unit_name), part_str]
	return "第 %d 关 · %s 个字母的单词" % [int(lesson.index), tier_letters(int(lesson.tier))]


## 当前该考哪一层（长度）。刷怪上限等按这个算
func current_tier(_elapsed: float = 0.0) -> int:
	if is_unit_run():
		var parts := run_unit_key.split("::")
		if parts.size() == 2:
			var max_t := 1
			for item in unit_word_items(parts[0], parts[1]):
				max_t = maxi(max_t, int(item.get("tier", 1)))
			return max_t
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

func is_mastered(word: String) -> bool:
	var record: Dictionary = mastery.get(String(word).to_upper(), {})
	if record.is_empty():
		return false
	return int(record.get("streak", 0)) >= mastery_streak_value()


func mastered_in_tier(tier: int) -> int:
	var count := 0
	for item in _by_tier.get(tier, []):
		if is_mastered(item.w):
			count += 1
	return count


func tier_size(tier: int) -> int:
	return _by_tier.get(tier, []).size()


## 抽下一个词：主线只从「当前关 + 上一关（复习）」里出；主题/单单元挑战则从指定集合出。
func pick_word(_max_tier: int = 4, exclude: Array = []) -> Dictionary:
	if not is_loaded():
		return {}
	var skip := {}
	for w in exclude:
		skip[String(w).to_upper()] = true

	if run_theme != "":
		return _pick_theme_word(skip)
	if run_unit_key != "":
		return _pick_unit_word(skip)

	var pool: Array[Dictionary] = []
	var weights := PackedFloat32Array()

	var lesson := current_lesson()
	for item in lesson.get("words", []):
		if skip.has(item.w) or is_lesson_word_mastered(lesson, item.w):
			continue
		pool.append(item)
		weights.append(_weight_for(item.w) * 3.0)

	var rev_w := review_weight_value()
	# 换档后第一批新怪优先展示当前词长，之后恢复配置的复习权重。
	if rev_w > 0.0 and (config.mode != "length_tier" or lesson_mastered(current_lesson_index) > 0):
		var prev := get_lesson(current_lesson_index - 1)
		for item in prev.get("words", []):
			if skip.has(item.w):
				continue
			pool.append(item)
			weights.append(_weight_for(item.w) * rev_w)

	if pool.is_empty():
		for item in lesson.get("words", []):
			if skip.has(item.w):
				continue
			pool.append(item)
			weights.append(1.0)
	if pool.is_empty():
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
		return 2.0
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
	return _word_map.get(String(word).to_upper(), {})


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

	if not skip_mastered_repeats_enabled():
		var lesson := current_lesson()
		if not lesson.is_empty() and String(lesson.get("mode", "")) == "curriculum":
			var lkey := _lesson_streak_key(lesson, key)
			if correct:
				unit_streaks[lkey] = int(unit_streaks.get(lkey, 0)) + 1
			else:
				unit_streaks[lkey] = 0

	var run: Dictionary = run_mastery.get(key, {"ok": 0, "miss": 0})
	if correct:
		run["ok"] = int(run.get("ok", 0)) + 1
	else:
		run["miss"] = int(run.get("miss", 0)) + 1
	run_mastery[key] = run
	_save_dirty = true
	progress_changed.emit()
	_advance_if_cleared()
	# 掌握一个词就落盘：以前只在关窗口时才存，家长用编辑器/终端把游戏停掉（不给
	# WM_CLOSE 通知）就整局进度白打，孩子会以为「打完第二关再进来又回到第一关」。
	if is_mastered(key):
		save_progress()


func _advance_if_cleared() -> void:
	if run_theme != "" or run_unit_key != "":
		return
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
		_save_current_cursor()
		_save_dirty = true
		lesson_cleared.emit(index, current_lesson_index)
		save_progress()


func start_run() -> void:
	run_mastery.clear()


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


# ---------------------------------------------------------------- unit free-practice run

func set_run_unit(book_id: String, unit_id: String) -> void:
	var cleaned_b := String(book_id).strip_edges()
	var cleaned_u := String(unit_id).strip_edges()
	var was_unit_run := run_unit_key != ""
	if cleaned_b == "" or cleaned_u == "" or get_unit(cleaned_b, cleaned_u).is_empty():
		run_unit_key = ""
		if was_unit_run and run_theme == "":
			_advance_if_cleared()
		return
	run_theme = ""
	run_unit_key = "%s::%s" % [cleaned_b, cleaned_u]


func is_unit_run() -> bool:
	return run_unit_key != ""


func run_unit_label() -> String:
	if run_unit_key == "":
		return ""
	var parts := run_unit_key.split("::")
	if parts.size() != 2:
		return ""
	var b := get_book(parts[0])
	var u := get_unit(parts[0], parts[1])
	if b.is_empty() or u.is_empty():
		return ""
	return "%s · %s" % [String(b.get("short", b.get("name", ""))), String(u.get("name", ""))]


func _pick_unit_word(skip: Dictionary) -> Dictionary:
	var parts := run_unit_key.split("::")
	if parts.size() != 2:
		return {}
	var items := unit_word_items(parts[0], parts[1])
	var pool: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for item in items:
		if skip.has(String(item.w)):
			continue
		pool.append(item)
		var base_w := _weight_for(String(item.w))
		if not is_mastered(String(item.w)):
			base_w *= 2.2
		weights.append(base_w)
	if pool.is_empty():
		for item in items:
			pool.append(item)
			weights.append(1.0)
	if pool.is_empty():
		return {}
	return pool[_weighted_index(weights)]


func unit_best_score(key: String = "") -> int:
	var k := run_unit_key if key == "" else key
	return int(unit_best.get(k, 0))


func record_unit_score(key: String, score: int) -> void:
	if key == "" or score <= unit_best_score(key):
		return
	unit_best[key] = score
	_save_dirty = true
	progress_changed.emit()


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


func album_sections(filter_stage: String = "all") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in THEMES:
		var key := String(t.key)
		var tiles: Array[Dictionary] = []
		var seen := 0
		var mastered := 0
		for item in words_in_theme(key):
			if filter_stage != "all" and String(item.get("stage", "")) != filter_stage:
				continue
			var word := String(item.w)
			var record: Dictionary = mastery.get(word, {})
			var state := "locked"
			if is_mastered(word):
				state = "mastered"
				mastered += 1
				seen += 1
			elif not record.is_empty() and int(record.get("seen", 0)) > 0:
				state = "learning"
				seen += 1
			tiles.append({
				"w": word,
				"cn": String(item.cn),
				"e": String(item.get("e", "")),
				"state": state,
			})
		out.append({
			"key": key,
			"cn": String(t.cn),
			"icon": String(t.icon),
			"total": tiles.size(),
			"seen": seen,
			"mastered": mastered,
			"best": theme_best_score(key),
			"words": tiles,
		})
	return out


func set_run_theme(key: String) -> void:
	var cleaned := String(key).strip_edges()
	if cleaned != "" and not has_theme(cleaned):
		cleaned = ""
	var was_theme_run := run_theme != ""
	run_theme = cleaned
	if run_theme != "":
		run_unit_key = ""
	if was_theme_run and run_theme == "" and run_unit_key == "":
		_advance_if_cleared()


func is_theme_run() -> bool:
	return run_theme != ""


func _pick_theme_word(skip: Dictionary) -> Dictionary:
	var pool: Array = []
	var weights := PackedFloat32Array()
	var limit_tier := maxi(current_tier(), 2)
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


func record_theme_score(key: String, score: int) -> void:
	if key == "" or score <= theme_best_score(key):
		return
	theme_best[key] = score
	_save_dirty = true
	progress_changed.emit()


# ---------------------------------------------------------------- custom wordbank import

func list_custom_banks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dir_path := custom_banks_dir()
	var abs_dir := ProjectSettings.globalize_path(dir_path)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return out
	var da := DirAccess.open(abs_dir)
	if da == null:
		return out
	da.list_dir_begin()
	var fname := da.get_next()
	while fname != "":
		if not da.current_is_dir() and fname.ends_with(".json"):
			var f := FileAccess.open("%s/%s" % [dir_path, fname], FileAccess.READ)
			if f != null:
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if typeof(parsed) == TYPE_DICTIONARY:
					var cid := fname.trim_suffix(".json")
					out.append({
						"id": cid,
						"source": "custom:%s" % cid,
						"name": String(parsed.get("name", cid)),
						"word_count": (parsed.get("words", []) as Array).size(),
						"book_count": (parsed.get("books", []) as Array).size(),
					})
		fname = da.get_next()
	da.list_dir_end()
	out.sort_custom(func(a, b): return String(a.name) < String(b.name))
	return out


func import_custom_bank_from_file(file_path: String, bank_name: String = "") -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {"ok": false, "error": "文件不存在: %s" % file_path}
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "无法读取文件: %s" % file_path}
	var content := f.get_as_text()
	f.close()
	var ext := file_path.get_extension().to_lower()
	var derived_name := bank_name.strip_edges()
	if derived_name == "":
		derived_name = file_path.get_file().get_basename()
	return import_custom_bank_from_text(content, ext, derived_name)


func import_custom_bank_from_text(raw_text: String, ext: String = "", bank_name: String = "") -> Dictionary:
	var text := raw_text.strip_edges()
	if text == "":
		return {"ok": false, "error": "词库内容为空"}
	var chosen_name := bank_name.strip_edges()
	if chosen_name == "":
		chosen_name = "自定义词库"

	var fmt := ext.to_lower().strip_edges()
	if fmt == "":
		fmt = "json" if (text.begins_with("{") or text.begins_with("[")) else "csv"

	var parsed_payload := {}
	if fmt == "json":
		parsed_payload = _parse_custom_json(text, chosen_name)
	else:
		parsed_payload = _parse_custom_csv(text, chosen_name)

	if not bool(parsed_payload.get("ok", false)):
		return parsed_payload

	var abs_dir := ProjectSettings.globalize_path(custom_banks_dir())
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var cid := _make_custom_id(chosen_name)
	var out_path := "%s/%s.json" % [custom_banks_dir(), cid]
	var out_file := FileAccess.open(out_path, FileAccess.WRITE)
	if out_file == null:
		return {"ok": false, "error": "无法保存自定义词库到 %s" % out_path}
	var bank_json: Dictionary = parsed_payload["data"]
	out_file.store_string(JSON.stringify(bank_json, "\t"))
	out_file.close()

	return {
		"ok": true,
		"bank_id": cid,
		"source": "custom:%s" % cid,
		"name": String(bank_json.get("name", chosen_name)),
		"word_count": (bank_json.get("words", []) as Array).size(),
		"skipped": int(parsed_payload.get("skipped", 0)),
	}


func delete_custom_bank(bank_id: String) -> bool:
	var cid := bank_id.strip_edges().trim_prefix("custom:")
	if cid == "":
		return false
	var path := "%s/%s.json" % [custom_banks_dir(), cid]
	if not FileAccess.file_exists(path):
		return false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if String(config.get("source", "")) == "custom:%s" % cid:
		apply_config({"source": "builtin"})
	else:
		progress_changed.emit()
	return true


func _make_custom_id(label: String) -> String:
	var slug := ""
	for i in range(label.length()):
		var ch := label[i].to_lower()
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			slug += ch
		elif ch == "-" or ch == " ":
			slug += "_"
	if slug == "":
		slug = "bank"
	return "%s_%d" % [slug.left(20), Time.get_unix_time_from_system()]


func _clean_custom_token(raw_en: String) -> String:
	var s := raw_en.strip_edges()
	if s == "" or s.contains(" "):
		return ""
	var out := ""
	for i in range(s.length()):
		var ch := s[i].to_upper()
		if ch >= "A" and ch <= "Z":
			out += ch
	return _normalize_word_token(out)


func _parse_custom_json(text: String, bank_name: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("words") and parsed.has("books"):
		var raw_words: Array = parsed.get("words", [])
		var words_out: Array[Dictionary] = []
		var seen := {}
		var skipped := 0
		for entry in raw_words:
			if typeof(entry) != TYPE_DICTIONARY:
				skipped += 1
				continue
			var tok := _clean_custom_token(String(entry.get("w", entry.get("en", entry.get("word", "")))))
			var cn := String(entry.get("cn", entry.get("zh", entry.get("translation", "")))).strip_edges()
			if tok == "" or cn == "" or seen.has(tok):
				skipped += 1
				continue
			seen[tok] = true
			words_out.append({
				"w": tok,
				"cn": cn,
				"s": String(entry.get("s", entry.get("example", ""))).strip_edges(),
				"e": String(entry.get("e", "")).strip_edges(),
				"t": String(entry.get("t", DEFAULT_THEME)),
				"stage": String(entry.get("stage", "primary")),
			})
		if words_out.is_empty():
			return {"ok": false, "error": "JSON 中没有合法词条（需包含 2-16 字母纯英文单词及中文释义）"}
		var books_out: Array = parsed.get("books", [])
		if books_out.is_empty():
			books_out = _build_books_from_flat_words(words_out, bank_name)
		return {
			"ok": true,
			"skipped": skipped,
			"data": {
				"version": 5,
				"name": String(parsed.get("name", bank_name)),
				"books": books_out,
				"words": words_out,
			},
		}

	var rows: Array = []
	if typeof(parsed) == TYPE_ARRAY:
		rows = parsed
	elif typeof(parsed) == TYPE_DICTIONARY and parsed.has("words"):
		rows = parsed.get("words", [])
	else:
		return {"ok": false, "error": "无法识别的 JSON 结构，需为词条数组或包含 words 的对象"}
	return _rows_to_custom_bank(rows, bank_name)


func _parse_custom_csv(text: String, bank_name: String) -> Dictionary:
	var lines := text.replace("\r\n", "\n").replace("\r", "\n").split("\n", false)
	if lines.is_empty():
		return {"ok": false, "error": "CSV 为空"}
	var rows: Array = []
	var cols_first := _split_csv_line(lines[0])
	var has_header := false
	var idx_en := 0
	var idx_cn := 1
	var idx_unit := -1
	var idx_book := -1
	var idx_ex := -1

	for i in range(cols_first.size()):
		var h := cols_first[i].strip_edges().to_lower()
		if h in ["en", "word", "w", "english", "单词", "英文"]:
			idx_en = i
			has_header = true
		elif h in ["zh", "cn", "translation", "meaning", "中文", "释义"]:
			idx_cn = i
			has_header = true
		elif h in ["unit", "lesson", "单元"]:
			idx_unit = i
			has_header = true
		elif h in ["book", "grade", "册", "教材"]:
			idx_book = i
			has_header = true
		elif h in ["s", "example", "sentence", "例句"]:
			idx_ex = i
			has_header = true

	var start_row := 1 if has_header else 0
	if not has_header and cols_first.size() >= 3:
		# 兼容无表头的 unit,en,zh 格式
		var c0 := cols_first[0].strip_edges().to_lower()
		if c0.begins_with("unit") or c0.begins_with("lesson") or c0.begins_with("u"):
			idx_unit = 0
			idx_en = 1
			idx_cn = 2

	for r in range(start_row, lines.size()):
		var cols := _split_csv_line(lines[r])
		if cols.size() <= maxi(idx_en, idx_cn):
			continue
		var row := {
			"en": cols[idx_en],
			"cn": cols[idx_cn],
		}
		if idx_unit >= 0 and idx_unit < cols.size():
			row["unit"] = cols[idx_unit]
		if idx_book >= 0 and idx_book < cols.size():
			row["book"] = cols[idx_book]
		if idx_ex >= 0 and idx_ex < cols.size():
			row["s"] = cols[idx_ex]
		rows.append(row)

	return _rows_to_custom_bank(rows, bank_name)


func _split_csv_line(line: String) -> PackedStringArray:
	var fields := PackedStringArray()
	var cur := ""
	var in_quotes := false
	for i in range(line.length()):
		var ch := line[i]
		if ch == "\"":
			in_quotes = not in_quotes
		elif ch == "," and not in_quotes:
			fields.append(cur.strip_edges())
			cur = ""
		else:
			cur += ch
	fields.append(cur.strip_edges())
	return fields


func _rows_to_custom_bank(rows: Array, bank_name: String) -> Dictionary:
	var words_out: Array[Dictionary] = []
	var seen := {}
	var skipped := 0
	var unit_buckets: Dictionary = {}   # book_name -> { unit_name -> Array[String] }
	var book_order: Array[String] = []
	var unit_orders: Dictionary = {}    # book_name -> Array[String]

	for row in rows:
		if typeof(row) != TYPE_DICTIONARY:
			skipped += 1
			continue
		var tok := _clean_custom_token(String(row.get("w", row.get("en", row.get("word", "")))))
		var cn := String(row.get("cn", row.get("zh", row.get("translation", "")))).strip_edges()
		if tok == "" or cn == "":
			skipped += 1
			continue
		var bname := String(row.get("book", bank_name)).strip_edges()
		if bname == "":
			bname = bank_name
		var uname := String(row.get("unit", "Unit 1")).strip_edges()
		if uname == "":
			uname = "Unit 1"

		if not seen.has(tok):
			seen[tok] = true
			words_out.append({
				"w": tok,
				"cn": cn,
				"s": String(row.get("s", row.get("example", ""))).strip_edges(),
				"e": String(row.get("e", "")).strip_edges(),
				"t": String(row.get("t", DEFAULT_THEME)),
				"stage": String(row.get("stage", "primary")),
				"book": bname,
				"unit": uname,
			})

		if not unit_buckets.has(bname):
			unit_buckets[bname] = {}
			book_order.append(bname)
			unit_orders[bname] = []
		var ub: Dictionary = unit_buckets[bname]
		if not ub.has(uname):
			ub[uname] = []
			(unit_orders[bname] as Array).append(uname)
		if not (ub[uname] as Array).has(tok):
			(ub[uname] as Array).append(tok)

	if words_out.is_empty():
		return {"ok": false, "error": "没有解析到任何合法词条（需含 2-16 字母纯英文单词和中文释义）"}

	var books_out: Array[Dictionary] = []
	for bi in range(book_order.size()):
		var bname := book_order[bi]
		var units_arr: Array[Dictionary] = []
		var uo: Array = unit_orders[bname]
		for ui in range(uo.size()):
			var uname := String(uo[ui])
			units_arr.append({
				"id": "u%d" % (ui + 1),
				"name": uname,
				"words": unit_buckets[bname][uname],
			})
		books_out.append({
			"id": "custom_b%d" % (bi + 1),
			"edition": "custom",
			"stage": "primary",
			"stage_cn": "自定义",
			"name": bname,
			"short": bname.left(4),
			"units": units_arr,
		})

	return {
		"ok": true,
		"skipped": skipped,
		"data": {
			"version": 5,
			"name": bank_name,
			"books": books_out,
			"words": words_out,
		},
	}


func _build_books_from_flat_words(words_out: Array[Dictionary], bank_name: String) -> Array[Dictionary]:
	var tokens: Array[String] = []
	for it in words_out:
		tokens.append(String(it.w))
	return [{
		"id": "custom_b1",
		"edition": "custom",
		"stage": "primary",
		"stage_cn": "自定义",
		"name": bank_name,
		"short": bank_name.left(4),
		"units": [{"id": "u1", "name": "Unit 1", "words": tokens}],
	}]


# ---------------------------------------------------------------- persistence

func progress_path() -> String:
	if is_test_mode():
		return TEST_SAVE_PATH
	return SAVE_PATH


func save_progress() -> void:
	if not _save_dirty:
		return
	var p := progress_path()
	if is_test_mode():
		DirAccess.make_dir_recursive_absolute("/tmp/typinghero_test")
	var file := FileAccess.open(p, FileAccess.WRITE)
	if file == null:
		return
	_save_current_cursor()
	file.store_string(JSON.stringify({
		"version": 4,
		"lesson_index": current_lesson_index,
		"lesson_cursors": lesson_cursors,
		"config": config,
		"mastery": mastery,
		"unit_streaks": unit_streaks,
		"theme_best": theme_best,
		"unit_best": unit_best,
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

	var raw_cfg: Variant = parsed.get("config")
	if typeof(raw_cfg) == TYPE_DICTIONARY:
		var merged := DEFAULT_CONFIG.duplicate(true)
		for k in raw_cfg.keys():
			if merged.has(k):
				merged[k] = raw_cfg[k]
		config = merged

	var raw_cursors: Variant = parsed.get("lesson_cursors")
	if typeof(raw_cursors) == TYPE_DICTIONARY:
		lesson_cursors = raw_cursors.duplicate(true)

	var raw: Variant = parsed.get("mastery")
	if typeof(raw) == TYPE_DICTIONARY:
		var cleaned := {}
		for key in raw.keys():
			if typeof(raw[key]) != TYPE_DICTIONARY:
				continue
			cleaned[String(key).to_upper()] = _normalize_record(raw[key])
		mastery = cleaned

	var raw_streaks: Variant = parsed.get("unit_streaks")
	if typeof(raw_streaks) == TYPE_DICTIONARY:
		unit_streaks = raw_streaks.duplicate(true)

	var best: Variant = parsed.get("theme_best")
	if typeof(best) == TYPE_DICTIONARY:
		var best_clean := {}
		for key in best.keys():
			var theme_key := String(key)
			if has_theme(theme_key):
				best_clean[theme_key] = int(best[key])
		theme_best = best_clean

	var ubest: Variant = parsed.get("unit_best")
	if typeof(ubest) == TYPE_DICTIONARY:
		unit_best = ubest.duplicate(true)

	var index := int(parsed.get("lesson_index", 0))
	if index > 0:
		current_lesson_index = index
		if config.mode != "length_tier" or lesson_cursors.has(_cursor_key()):
			lesson_cursors[_cursor_key()] = index
	elif not lessons.is_empty():
		current_lesson_index = _guess_lesson_from_mastery()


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


func _guess_lesson_from_mastery() -> int:
	var index := 1
	while index <= lessons.size():
		if lesson_mastered(index) < lesson_total(index):
			return index
		index += 1
	return maxi(lessons.size(), 1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		save_progress()


func reset_progress(keep_config: bool = true) -> void:
	mastery.clear()
	unit_streaks.clear()
	run_mastery.clear()
	theme_best.clear()
	unit_best.clear()
	lesson_cursors.clear()
	run_theme = ""
	run_unit_key = ""
	if not keep_config:
		config = DEFAULT_CONFIG.duplicate(true)
	current_lesson_index = 1
	_save_dirty = true
	save_progress()
	progress_changed.emit()
