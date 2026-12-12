extends Node

## Vocabulary brain for TypingHero.
## Loads data/wordbank.json, hands out words by difficulty tier, and remembers
## which words the player has already mastered so weak words come back sooner.

const BANK_PATH := "res://data/wordbank.json"
const SAVE_PATH := "user://typing_progress.json"

## 掌握进度变了（打对/打错一个词之后），HUD 据此刷新层级进度
signal progress_changed

## Full word list: [{ "w": "APPLE", "cn": "苹果", "s": "...", "tier": 1 }]
var words: Array[Dictionary] = []
## word -> { "ok": int, "miss": int, "seen": int }
var mastery: Dictionary = {}
## 本局练习过的词：word -> { "ok": int, "miss": int }，每局重新开始算
var run_mastery: Dictionary = {}

var _by_tier: Dictionary = {}   # tier(int) -> Array[Dictionary]
var _loaded: bool = false
var _save_dirty: bool = false


func _ready() -> void:
	load_bank()
	load_progress()
	Global.game_started.connect(start_run)


# ---------------------------------------------------------------- loading

func load_bank() -> void:
	words.clear()
	_by_tier = {1: [], 2: [], 3: [], 4: []}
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
		var item := {
			"w": w,
			"cn": String(entry.get("cn", "")),
			"s": String(entry.get("s", "")),
			"e": String(entry.get("e", "")),
			"tier": tier,
		}
		words.append(item)
		_by_tier[tier].append(item)

	_loaded = true
	print_verbose("WordBank: loaded %d words (%s)" % [words.size(), tier_histogram_text()])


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


func tier_histogram_text() -> String:
	var parts := PackedStringArray()
	for tier in [1, 2, 3, 4]:
		parts.append("T%d=%d" % [tier, _by_tier.get(tier, []).size()])
	return ", ".join(parts)


func is_loaded() -> bool:
	return _loaded and not words.is_empty()


# ---------------------------------------------------------------- selection

## 掌握一个词的门槛：打对这么多次且没再错
const MASTERY_OK := 3
## 一层里掌握这么多个词就开下一层（越往上要求越少，因为词更长）
const TIER_UNLOCK_REQUIRED := {1: 8, 2: 10, 3: 8}
## 开局热身：前这么多秒退一层，避免一上来就被长词打懵
const WARMUP_SECONDS := 20.0


## 这个词算不算已经掌握
func is_mastered(word: String) -> bool:
	var record: Dictionary = mastery.get(String(word).to_upper(), {})
	if record.is_empty():
		return false
	return int(record.get("ok", 0)) >= MASTERY_OK and int(record.get("miss", 0)) == 0


## 这一层里已掌握的词数
func mastered_in_tier(tier: int) -> int:
	var count := 0
	for item in _by_tier.get(tier, []):
		if is_mastered(item.w):
			count += 1
	return count


func tier_size(tier: int) -> int:
	return _by_tier.get(tier, []).size()


## 靠「掌握数」推出的最高层级（跨局有效，存在进度文件里）
func unlocked_tier() -> int:
	var tier := 1
	while tier < 4:
		var need := int(TIER_UNLOCK_REQUIRED.get(tier, 999))
		if mastered_in_tier(tier) < need:
			break
		tier += 1
	return tier


## 当前该考哪一层：掌握决定，开局前几秒退一层热身。
## 孩子学得快就升得快，没掌握就一直停在低层，不靠熬时间。
func current_tier(elapsed: float) -> int:
	var unlocked := unlocked_tier()
	if elapsed < WARMUP_SECONDS and unlocked > 1:
		return unlocked - 1
	return unlocked


## HUD 用：当前层级与升级进度 { tier, mastered, need, next_tier }。
## 已经封顶时 next_tier = 0。
func tier_progress() -> Dictionary:
	var tier := unlocked_tier()
	if tier >= 4:
		return {"tier": 4, "mastered": mastered_in_tier(4), "need": 0, "next_tier": 0}
	return {
		"tier": tier,
		"mastered": mastered_in_tier(tier),
		"need": int(TIER_UNLOCK_REQUIRED.get(tier, 8)),
		"next_tier": tier + 1,
	}


## Difficulty ramp: which tiers are unlocked at a given run time.
func max_tier_for_time(elapsed: float) -> int:
	return current_tier(elapsed)


## Pick the next word to show. Prefers unseen words and words the player has
## missed before, so the vocabulary actually sticks.
func pick_word(max_tier: int, exclude: Array = []) -> Dictionary:
	if not is_loaded():
		return {}
	var skip := {}
	for w in exclude:
		skip[String(w).to_upper()] = true

	var candidates: Array[Dictionary] = []
	var weights: PackedFloat32Array = PackedFloat32Array()
	for tier in range(1, clampi(max_tier, 1, 4) + 1):
		for item in _by_tier.get(tier, []):
			if skip.has(item.w):
				continue
			# 已掌握的词少出（只留少量复习），让孩子一直见到新词
			if is_mastered(item.w):
				continue
			candidates.append(item)
			weights.append(_weight_for(item.w) * _tier_bias(int(item.tier), max_tier))
	if candidates.is_empty():
		# 这一层已经全算掌握了（或全在屏上）：退回全部可用词，允许复习
		for tier in range(1, clampi(max_tier, 1, 4) + 1):
			for item in _by_tier.get(tier, []):
				if skip.has(item.w):
					continue
				candidates.append(item)
				weights.append(_weight_for(item.w))
	if candidates.is_empty():
		# 屏上词太多了，允许重复
		for tier in range(1, clampi(max_tier, 1, 4) + 1):
			for item in _by_tier.get(tier, []):
				candidates.append(item)
				weights.append(1.0)
	if candidates.is_empty():
		return {}
	return candidates[_weighted_index(weights)]


## 当前层占主导，往下一层只做复习，避免「升了级但依旧混着出」
func _tier_bias(tier: int, current: int) -> float:
	var gap := current - tier
	if gap <= 0:
		return 3.0
	if gap == 1:
		return 1.1
	return 0.45


func _weight_for(word: String) -> float:
	var record: Dictionary = mastery.get(word, {})
	if record.is_empty():
		return 2.0                      # brand new words are attractive
	var ok := int(record.get("ok", 0))
	var miss := int(record.get("miss", 0))
	var weight := 1.0 + float(miss) * 1.5 - float(ok) * 0.35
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
	var key := word.to_upper()
	var record: Dictionary = mastery.get(key, {"ok": 0, "miss": 0})
	record["seen"] = int(record.get("seen", 0)) + 1
	if correct:
		record["ok"] = int(record.get("ok", 0)) + 1
	else:
		record["miss"] = int(record.get("miss", 0)) + 1
	mastery[key] = record
	var run: Dictionary = run_mastery.get(key, {"ok": 0, "miss": 0})
	if correct:
		run["ok"] = int(run.get("ok", 0)) + 1
	else:
		run["miss"] = int(run.get("miss", 0)) + 1
	run_mastery[key] = run
	_save_dirty = true
	progress_changed.emit()


## 新一局开始：本局练习记录清零（累计掌握不清）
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


## Words worth showing in the end-of-run "word book": missed ones first.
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


## HUD 一行摘要：「词汇 Lv2 · 已掌握 5/8 → Lv3」
func tier_summary() -> String:
	var p := tier_progress()
	if int(p.next_tier) == 0:
		return "词汇 Lv4（封顶）· 已掌握 %d" % int(p.mastered)
	return "词汇 Lv%d · 已掌握 %d/%d → Lv%d" % [p.tier, p.mastered, p.need, p.next_tier]


func save_progress() -> void:
	if not _save_dirty:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"version": 1, "mastery": mastery}, "\t"))
	file.close()
	_save_dirty = false


func load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) == TYPE_DICTIONARY and typeof(parsed.get("mastery")) == TYPE_DICTIONARY:
		mastery = parsed["mastery"]


func _notification(what: int) -> void:
	# 直接关窗口退出时也把进度写盘
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		save_progress()


func reset_progress() -> void:
	mastery.clear()
	_save_dirty = true
	save_progress()
