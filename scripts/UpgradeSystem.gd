extends Node

## 方案 B：局内「波间敲词三选一」肉鸽强化。
##
## 每清空一波，暂停并弹出 3 张卡；卡上是**一个短英文词**。
## 玩家不用鼠标：直接把那个词敲出来就选中它（和打敌人单词是同一个动作）。
##
##   ZAP    连锁电弧：打掉一只怪时，最近的另一只被电掉 1/4 血
##   FAST   连击斩杀：连击 5 以上时，长单词少敲最后一个字母也算打对
##   ICE    寒冰力场：新刷出的敌人前 2.5 秒只走一半速度
##   POWER  双倍点射：每敲一个字母的炮击伤害翻倍
##   SHIELD 护盾回复：每清空一波，基地回 8 点血
##   TIME   缓速力场：所有敌人移动速度 -15%

const OFFER_COUNT := 3

const DEFS := {
	"ZAP": {"cn": "连锁电弧", "desc": "打掉一只怪时，最近的另一只也被电掉 1/4 血", "color": "#ffd95c"},
	"FAST": {"cn": "连击斩杀", "desc": "连击 5 以上时，长单词少敲最后一个字母也算打对", "color": "#5cff9d"},
	"ICE": {"cn": "寒冰力场", "desc": "新刷出的敌人前 2.5 秒只走一半速度", "color": "#7fd8ff"},
	"POWER": {"cn": "双倍点射", "desc": "每敲一个字母的炮击伤害翻倍", "color": "#ff9d5c"},
	"SHIELD": {"cn": "护盾回复", "desc": "每清空一波，基地回 8 点血", "color": "#b48cff"},
	"TIME": {"cn": "缓速力场", "desc": "所有敌人移动速度 -15%", "color": "#94e6c0"},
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
	# 护盾回复：每清一波回血（先结算，再弹卡）
	if Global.has_upgrade("SHIELD"):
		Global.heal_base(8)
	start_offer()


## 抽 3 张「还没拿过」的强化，并保证三张卡的**首字母不同**：
## 否则敲第一个字母就分不清选的是哪张。
func start_offer() -> void:
	if offering:
		return
	var candidates: Array = []
	for id in DEFS.keys():
		if int(Global.upgrades.get(id, 0)) > 0:
			continue
		candidates.append(String(id))
	if candidates.is_empty():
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


func label_for(id: String) -> String:
	var def: Dictionary = DEFS.get(id, {})
	return String(def.get("cn", id))


func desc_for(id: String) -> String:
	var def: Dictionary = DEFS.get(id, {})
	return String(def.get("desc", ""))


func color_for(id: String) -> String:
	var def: Dictionary = DEFS.get(id, {})
	return String(def.get("color", "#ffffff"))


## 身上已有的强化，HUD 一行显示
func owned_summary() -> String:
	var parts := PackedStringArray()
	for id in DEFS.keys():
		var n := int(Global.upgrades.get(id, 0))
		if n > 0:
			parts.append(label_for(String(id)))
	return "无" if parts.is_empty() else "、".join(parts)
