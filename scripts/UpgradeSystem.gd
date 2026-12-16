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
##   FAST   连击斩杀：连击 5 → 4 → 3 以上，5 个字母以上的单词少敲最后一个字母也算打对
##   ICE    寒冰力场：新刷出的敌人 2.5 → 3.5 → 5 秒内只走一半速度
##   POWER  双倍点射：每个字母的炮击伤害 1→2 → 1→3 → 1→4
##   SHIELD 护盾回复：每清空一波，基地回 8 → 12 → 18 点血
##   TIME   缓速力场：所有敌人移动速度 -15% → -22% → -30%
##   GOLD   金库：所有得分 +30% → +50% → +80%
##   WALL   铁壁：基地受到的伤害 -15% → -30% → -45%

const OFFER_COUNT := 3
const MAX_LEVEL := 3

const DEFS := {
	"ZAP": {
		"cn": "连锁电弧", "short": "电弧", "color": "#ffd95c",
		"levels": [
			"打掉一只怪时，最近的另一只被电弧削掉 25% 血",
			"打掉一只怪时，最近的两只各被削掉 35% 血",
			"打掉一只怪时，最近的三只各被削掉 45% 血",
		],
	},
	"FAST": {
		"cn": "连击斩杀", "short": "斩杀", "color": "#5cff9d",
		"levels": [
			"连击 5 以上时，5 个字母以上的单词少敲最后一个字母也算打对",
			"连击 4 以上就生效（5 个字母以上）",
			"连击 3 以上就生效（5 个字母以上）",
		],
	},
	"ICE": {
		"cn": "寒冰力场", "short": "寒冰", "color": "#7fd8ff",
		"levels": [
			"新刷出的敌人前 2.5 秒只走一半速度",
			"新刷出的敌人前 3.5 秒只走一半速度",
			"新刷出的敌人前 5 秒只走一半速度",
		],
	},
	"POWER": {
		"cn": "点射击退", "short": "点射", "color": "#ff9d5c",
		"levels": [
			"每敲一个字母，把目标往上顶一小段（敲长词更从容）",
			"每敲一个字母，把目标顶得远一点",
			"每敲一个字母，把目标顶得更远（有上限，不会飞出画面）",
		],
	},
	"SHIELD": {
		"cn": "护盾回复", "short": "护盾", "color": "#b48cff",
		"levels": [
			"每清空一波，基地回 8 点血",
			"每清空一波，基地回 12 点血",
			"每清空一波，基地回 18 点血",
		],
	},
	"TIME": {
		"cn": "缓速力场", "short": "缓速", "color": "#94e6c0",
		"levels": [
			"所有敌人移动速度 -15%",
			"所有敌人移动速度 -22%",
			"所有敌人移动速度 -30%",
		],
	},
	"GOLD": {
		"cn": "金库", "short": "金库", "color": "#ffe066",
		"levels": [
			"所有得分 +30%",
			"所有得分 +50%",
			"所有得分 +80%",
		],
	},
	"WALL": {
		"cn": "铁壁", "short": "铁壁", "color": "#8fd3ff",
		"levels": [
			"基地受到的伤害 -15%",
			"基地受到的伤害 -30%",
			"基地受到的伤害 -45%",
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
	if not Global.wave_cleared.is_connected(_on_wave_cleared):
		Global.wave_cleared.connect(_on_wave_cleared)


func _on_wave_cleared(_wave: int) -> void:
	if not enabled or not Global.is_game_active:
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
	if candidates.is_empty():
		# 全部满级：这局再没有能拿的东西，直接放行，别把游戏停住
		return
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
	if picked.is_empty():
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
	Global.add_upgrade(picked)
	upgrade_picked.emit(picked)
	offer_ended.emit()
	return true


## 没得选 / 想直接继续：恢复游戏
func cancel() -> void:
	if not offering:
		return
	offering = false
	offers = []
	Global.upgrade_pending = false
	get_tree().paused = false
	offer_ended.emit()


# ---------------------------------------------------------------- 文案

func label_for(id: String) -> String:
	var def: Dictionary = DEFS.get(id, {})
	return String(def.get("cn", id))


## 卡面标题：名称 + 「拿了会变成第几层」
func title_for(id: String) -> String:
	return "%s  Lv%d" % [label_for(id), next_level_of(id)]


## 卡面说明：写的是「选了之后会变成什么样」，而不是当前值
func desc_for(id: String) -> String:
	var def: Dictionary = DEFS.get(id, {})
	var levels: Array = def.get("levels", [])
	if levels.is_empty():
		return ""
	return String(levels[clampi(next_level_of(id), 1, levels.size()) - 1])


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
