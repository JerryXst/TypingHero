extends Node

## 方案 B：局内「波间敲词三选一」肉鸽强化。
##
## 每清空一波，暂停并弹出 3 张卡；卡上是**一个短英文词**。
## 玩家不用鼠标：直接把那个词敲出来就选中它（和打敌人单词是同一个动作）。
##
## 每张卡可以叠到 MAX_LEVEL 层，一层比一层强。卡面直接写「拿了会变成多少」，
## 所以打到十几波也一直有东西可拿，不会像之前那样第 6 波之后就再无成长。
##
##   ZAP    连锁电弧：打掉一只怪时，最近的 1 → 2 → 3 只各被电弧扣掉 25% / 35% / 45% 最大血量（不秒杀）
##   FAST   连击斩杀：完整拼出长词且连击达标，额外消灭一只半血以下小怪
##   ICE    寒冰力场：新刷出的敌人 2.5 → 3.5 → 5 秒内只走一半速度
##   POWER  双倍点射：每个字母的炮击伤害 1→2 → 1→3 → 1→4
##   RUSH   弹幕狂热：射速提高 15% / 25% / 35%
##   SHIELD 护盾回复：每次打败首领基地回 8 → 12 → 18 点血
##   TIME   缓速力场：怪兽走慢 15% → -22% → -30%
##   GOLD   金库：每次多得分 30% → +50% → +80%
##   WALL   铁壁：基地少受伤 15% → -30% → -45%

const OFFER_COUNT := 3
const MAX_LEVEL := 3

const DEFS := {
	"ZAP": {
		"cn": "连锁电弧", "short": "电弧", "color": "#ffd95c",
		"levels": [
			"打倒怪兽，电到旁边\n1 只怪，扣 25% 血\n至少留 1 点血",
			"打倒怪兽，电到旁边\n2 只怪，各扣 35% 血\n至少留 1 点血",
			"打倒怪兽，电到旁边\n3 只怪，各扣 45% 血\n至少留 1 点血",
		],
	},
	"RUSH": {
		"cn": "弹幕狂热", "short": "弹幕", "color": "#ff99c8",
		"levels": ["炮台开火快 15%", "炮台开火快 25%", "炮台开火快 35%"],
	},
	"FAST": {
		"cn": "连击斩杀", "short": "斩杀", "color": "#5cff9d",
		"levels": [
			"连击达到 5，拼完长词\n再打掉一只半血小怪\n长词至少 5 个字母",
			"连击达到 4，拼完长词\n再打掉一只半血小怪\n长词至少 5 个字母",
			"连击达到 3，拼完长词\n再打掉一只半血小怪\n长词至少 5 个字母",
		],
	},
	"ICE": {
		"cn": "寒冰力场", "short": "寒冰", "color": "#7fd8ff",
		"levels": [
			"新来的怪兽走慢一半\n持续 2.5 秒",
			"新来的怪兽走慢一半\n持续 3.5 秒",
			"新来的怪兽走慢一半\n持续 5 秒",
		],
	},
	"POWER": {
		"cn": "点射击退", "short": "点射", "color": "#ff9d5c",
		"levels": [
			"敲对字母，轻轻推远\n点射伤害变成 2",
			"敲对字母，推得更远\n点射伤害变成 3",
			"敲对字母，推得最远\n点射伤害变成 4",
		],
	},
	"SHIELD": {
		"cn": "护盾回复", "short": "护盾", "color": "#b48cff",
		"levels": [
			"每次打败首领\n基地回 8 点血",
			"每次打败首领\n基地回 12 点血",
			"每次打败首领\n基地回 18 点血",
		],
	},
	"TIME": {
		"cn": "缓速力场", "short": "缓速", "color": "#94e6c0",
		"levels": [
			"怪兽走慢 15%",
			"怪兽走慢 22%",
			"怪兽走慢 30%",
		],
	},
	"GOLD": {
		"cn": "金库", "short": "金库", "color": "#ffe066",
		"levels": [
			"每次多得分 30%",
			"每次多得分 50%",
			"每次多得分 80%",
		],
	},
	"WALL": {
		"cn": "铁壁", "short": "铁壁", "color": "#8fd3ff",
		"levels": [
			"基地少受伤 15%",
			"基地少受伤 30%",
			"基地少受伤 45%",
		],
	},
}

## 测试里关掉，避免「波次清空」把整个测试暂停住
var enabled := true
var offering := false
var offers: Array = []

signal offer_started(offers: Array)
signal offer_ended
signal upgrade_picked(id: String)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not Global.wave_cleared.is_connected(_on_wave_event):
		Global.wave_cleared.connect(_on_wave_event)


func _on_wave_event(wave: int) -> void:
	if Global.wave_reward_due:
		_on_wave_cleared(wave)


func _on_wave_cleared(_wave: int) -> void:
	if not enabled or not Global.is_game_active or Global.sentence_mode:
		return
	# 护盾回复：每清一波回血（先结算，再弹卡），层数越高回得越多
	if Global.has_upgrade("SHIELD"):
		Global.heal_base(int(Global.upgrade_value("SHIELD", [8, 12, 18])))
	start_offer()


# ---------------------------------------------------------------- 层级

func level_of(id: String) -> int:
	return Global.upgrade_level(id)


func is_maxed(id: String) -> bool:
	return level_of(id) >= MAX_LEVEL


## 这张卡现在拿会变成第几层（满了就是 MAX_LEVEL）
func next_level_of(id: String) -> int:
	return mini(level_of(id) + 1, MAX_LEVEL)


# ---------------------------------------------------------------- 抽卡

## 抽 3 张「还没满级」的强化，并保证三张卡的**首字母不同**：
## 否则敲第一个字母就分不清选的是哪张。
func start_offer() -> void:
	if offering:
		return
	var candidates: Array = []
	for id in DEFS.keys():
		if is_maxed(String(id)):
			continue
		candidates.append(String(id))
	# 末局剩不到三张时，用不同首字母的一次性补给补足。
	if candidates.size() < OFFER_COUNT:
		var supplies := SUPPLIES.keys()
		supplies.shuffle()
		while candidates.size() < OFFER_COUNT:
			candidates.append(supplies.pop_back())
	candidates.shuffle()
	var picked: Array = []
	var initials := {}
	for id in candidates:
		var initial: String = String(id).substr(0, 1)
		if initials.has(initial):
			continue
		initials[initial] = true
		picked.append(id)
		if picked.size() >= OFFER_COUNT:
			break
	if picked.size() != OFFER_COUNT:
		return
	offers = picked
	offering = true
	# 弹卡把手里敲到一半的字清掉：不清的话「ZAP」接在一串旧字母后面永远对不上前缀，
	# 卡就选不了，游戏一直停在暂停状态。
	var typing_engine = get_node_or_null("/root/MainGame/TypingEngine")
	if typing_engine != null and typing_engine.has_method("reset_input"):
		typing_engine.reset_input()
	Global.upgrade_pending = true
	get_tree().paused = true
	offer_started.emit(offers)


func choose(id: String) -> bool:
	if not offering or not offers.has(id):
		return false
	var picked := id
	offering = false
	offers = []
	Global.upgrade_pending = false
	get_tree().paused = false
	var engine := get_node_or_null("/root/MainGame/TypingEngine")
	if engine != null and engine.current_input != "":
		engine.reset_input()
	match picked:
		"CURE": Global.heal_base(20)
		"BONUS": Global.add_score(150)
		"HEART":
			Global.heal_base(10)
			Global.add_score(75)
		_: Global.add_upgrade(picked)
	offer_ended.emit()
	Global.finish_wave_offer()
	upgrade_picked.emit(picked)
	return true


## 没得选 / 想直接继续：恢复游戏
func cancel() -> void:
	if not offering:
		return
	offering = false
	offers = []
	Global.upgrade_pending = false
	if is_inside_tree():
		get_tree().paused = false
		var engine := get_node_or_null("/root/MainGame/TypingEngine")
		if engine != null:
			engine.reset_input()
	offer_ended.emit()
	Global.finish_wave_offer()


# ---------------------------------------------------------------- 文案

const SUPPLIES := {
	"CURE": ["修理包", "马上给基地回 20 点血"],
	"BONUS": ["星星袋", "马上加 150 基础分"],
	"HEART": ["爱心包", "回 10 点血，得 75 基础分"],
}

func label_for(id: String) -> String:
	if SUPPLIES.has(id):
		return SUPPLIES[id][0]
	var def: Dictionary = DEFS.get(id, {})
	return String(def.get("cn", id))


## 卡面标题：名称 + 「拿了会变成第几层」
func title_for(id: String) -> String:
	if SUPPLIES.has(id):
		return label_for(id) + " · 一次"
	return "%s  Lv%d" % [label_for(id), next_level_of(id)]


## 卡面说明：写的是「选了之后会变成什么样」，而不是当前值
func desc_for(id: String, acquired := false) -> String:
	if SUPPLIES.has(id):
		return SUPPLIES[id][1]
	var def: Dictionary = DEFS.get(id, {})
	var levels: Array = def.get("levels", [])
	if levels.is_empty():
		return ""
	return String(levels[clampi(level_of(id) if acquired else next_level_of(id), 1, levels.size()) - 1])


## HUD 用的短名（全名太长，会把左侧栏撑到从词中间断行）
func short_for(id: String) -> String:
	var def: Dictionary = DEFS.get(id, {})
	return String(def.get("short", def.get("cn", id)))


func color_for(id: String) -> String:
	var def: Dictionary = DEFS.get(id, {})
	return String(def.get("color", "#ffffff"))


## 身上已有的强化，HUD 一行显示（带层数）
func owned_summary() -> String:
	var parts := PackedStringArray()
	for id in DEFS.keys():
		var n := level_of(String(id))
		if n > 0:
			parts.append("%sLv%d" % [short_for(String(id)), n])
	return "无" if parts.is_empty() else "、".join(parts)
