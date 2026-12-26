extends Node

# --- Domain Design: Game Configuration ---
class GameConfig:
	# 平衡核心：打对单词才是主要输出手段。
	# 炮火只能把敌人打残，打不死（除非你换上高伤害武器并长时间磨）。
	# ARTILLERY_DAMAGE_SCALE: 炮火伤害折扣
	# ARTILLERY_MIN_INTERVAL: 同一只敌人两次吃炮火的最小间隔（秒），
	#   不加这个的话 RIFLE / LASER 这类高射速武器照样能秒杀。
	const ARTILLERY_DAMAGE_SCALE := 0.2
	const ARTILLERY_MIN_INTERVAL := 0.35

	# --- 敌人推进速度（难度总闸） -------------------------------------------------
	# 目标用户是「键盘都还不熟」的小朋友：他读一个词、再低头找键，一个 4 字母的词
	# 至少要 4~6 秒。所以必须保证最快的那种敌人从出生到压到底线也有十几秒预算。
	#
	# ENEMY_SPEED_SCALE 是所有敌人共用的油门：调难度先改这一个数，不要挨个改类型。
	const ENEMY_SPEED_SCALE := 0.6
	# 开局新手专属减速：前 ROOKIE_TIME 秒再额外慢，之后线性回到正常。
	# 一上来就是全速，孩子第一个词还没敲完就漏怪了。
	const ROOKIE_TIME := 60.0
	const ROOKIE_SPEED_SCALE := 0.72
	# 长词给更多时间：字母越多走得越慢（3 字母原速，10+ 字母起最多慢 42%）。
	# 否则 CONGRATULATION 和 CAT 一样快，等于长词天生不公平。
	const LONG_WORD_SLOW_PER_LETTER := 0.06
	const LONG_WORD_SLOW_CAP := 0.42

	const ENEMY_TYPES = {
		"STANDARD": {
			"hp": 50, "speed": 52.5, "damage": 5, "dodge_chance": 0.0,
			"texture": "enemy_body_standard.svg", "scale": 1.0, "score": 10
		},
		"SCOUT": {
			"hp": 25, "speed": 72.0, "damage": 3, "dodge_chance": 0.2,
			"texture": "enemy_body_scout.svg", "scale": 0.8, "score": 15
		},
		"TANK": {
			"hp": 125, "speed": 30.0, "damage": 10, "dodge_chance": 0.0,
			"texture": "enemy_body_tank.svg", "scale": 1.2, "score": 25
		},
		"BOSS": {
			"hp": 300, "speed": 18.0, "damage": 15, "dodge_chance": 0.0,
			"texture": "enemy_body_tank.svg", "scale": 1.75, "score": 80
		},
		"BOMB": {
			"hp": 45, "speed": 50.0, "damage": 6, "dodge_chance": 0.0,
			"texture": "enemy_body_standard.svg", "scale": 1.05, "score": 20
		},
		"FROST": {
			"hp": 50, "speed": 48.0, "damage": 5, "dodge_chance": 0.0,
			"texture": "enemy_body_scout.svg", "scale": 1.0, "score": 20
		},
		"HEAL": {
			"hp": 45, "speed": 52.0, "damage": 4, "dodge_chance": 0.0,
			"texture": "enemy_body_standard.svg", "scale": 1.0, "score": 20
		}
	}

	const WEAPON_STATS = {
		"PISTOL": {
			"damage": 5, "fire_rate": 2.0, "speed": 600, "range": 400,
			"type": "PROJECTILE", "penetration": "NONE",
			"splash_radius": 0, "knockback": 2.0,
			"texture": "icon_bullet.svg", "scale": 0.5
		},
		"RIFLE": {
			"damage": 12, "fire_rate": 8.0, "speed": 900, "range": 600,
			"type": "PROJECTILE", "penetration": "NONE",
			"splash_radius": 0, "knockback": 5.0,
			"texture": "icon_bullet.svg", "scale": 0.6
		},
		"SMG": {
			"damage": 4, "fire_rate": 15.0, "speed": 800, "range": 350,
			"type": "PROJECTILE", "penetration": "NONE",
			"splash_radius": 0, "knockback": 1.5,
			"texture": "icon_bullet.svg", "scale": 0.5
		},
		"SHOTGUN": {
			"damage": 15, "fire_rate": 1.2, "speed": 700, "range": 300,
			"type": "PROJECTILE", "penetration": "NONE",
			"splash_radius": 0, "knockback": 20.0,
			"texture": "icon_bullet.svg", "scale": 0.7
		},
		"SNIPER": {
			"damage": 60, "fire_rate": 0.8, "speed": 1800, "range": 1000,
			"type": "PROJECTILE", "penetration": "DECAY", "decay_rate": 0.4,
			"splash_radius": 0, "knockback": 10.0,
			"texture": "icon_bullet.svg", "scale": 0.8
		},
		"LASER": {
			"damage": 4, "fire_rate": 12.0, "range": 800,
			"type": "INSTANT", "penetration": "ALL",
			"splash_radius": 0, "knockback": 0.0
		},
		"ROCKET": {
			"damage": 18, "fire_rate": 0.6, "speed": 450, "range": 800,
			"type": "AOE", "penetration": "NONE",
			"splash_radius": 100, "knockback": 500.0,
			"texture": "icon_rocket.svg", "scale": 0.9
		},
		"GRENADE": {
			"damage": 25, "fire_rate": 1.0, "speed": 350, "range": 500,
			"type": "AOE", "penetration": "NONE",
			"splash_radius": 150, "knockback": 500.0,
			"texture": "icon_grenade.svg", "scale": 1.0
		}
	}

const VERSION := "0.1.0-web-mvp"
const SKILL_DURATION := 10.0
const ICE_FREEZE_DURATION := 5.0
const HEAL_AMOUNT := 20

var score: int = 0
var current_hp: int = 100
var max_hp: int = 100
var current_weapon: String = "PISTOL"
## 武器在本局内永久拥有并升级：weapon -> Lv(1..3)；手枪默认拥有。
const WEAPON_MAX_LEVEL := 3
const WEAPON_MASTERY_LV1 := 6
const WEAPON_MASTERY_LV2 := 12
var weapon_levels: Dictionary = {"PISTOL": 1}
## 本局各武器的熟练度充能：必须用该武器击破敌人才会增长。
var weapon_mastery: Dictionary = {}
var weapon_stats = GameConfig.WEAPON_STATS
var active_skills: Dictionary = {}
var skill_timers: Dictionary = {}
var weapon_timer: Timer = null
var weapon_duration: float = 10.0
var elapsed_time: float = 0.0
var is_game_active: bool = false
## 玩家在暂停菜单里调节的怪物前进倍率（只影响下沉位移，不写存档）。
const ENEMY_SPEED_STEPS := [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
var enemy_speed_scale: float = 1.0
## 填空挑战开关：不写入存档，也不随重开一局复位（会话内保持）。
var fill_blank_mode: bool = false
## 句子机甲关卡：一次只出现一台机甲，肩甲承载一整句英语，整句打完才消除。
const SENTENCE_DRAGONS_PER_RUN := 5
var sentence_mode: bool = false
var sentence_victory: bool = false
var sentence_cleared_count: int = 0
## 句子关卡使用的教材单元键（book_id::unit_id），对应 data/sentence_dragons.json 的 units
var sentence_unit_key: String = ""

signal score_updated(new_score)
signal weapon_changed(new_weapon)
## 武器解锁或升级（level 为升级后的等级；满级切换不再触发）
signal weapon_upgraded(weapon_name, level)
## 武器熟练度变化（用于刷新 HUD 进度）
signal weapon_mastery_changed(weapon_name, charge, needed)
signal skill_activated(skill_name)
signal skill_deactivated(skill_name)
signal hp_changed(new_hp)
signal game_over
signal game_started
signal pause_changed(is_paused)
signal input_updated(input_text, is_error)
## 错键后的辅助提示：当前有效前缀后可继续输入的字母
signal typing_hint_updated(expected_letters)
## 虚拟键盘用：接下来该按哪些键（没输入时 = 场上候选词的首字母）
signal key_hints_changed(letters)
signal combo_changed(combo)
## 打对一个单词（学到手了）：用底部小提示把中文和例句再念一遍
signal word_learned(word, word_cn, word_example)
## 逐字母打中敌人时触发：让炮台立刻朝锁定目标点射一发
signal typing_target_hit(enemy)
signal wave_changed(wave, kills, target)
signal wave_cleared(wave)
signal boss_spawned(boss)
## 每 5 波一次的全屏 BOSS 战
signal boss_battle_started(boss, seconds)
signal boss_battle_timer_changed(time_left, time_limit)
signal boss_battle_word_broken(remaining, total)
signal boss_battle_ended(victory, bonus)
## 选了一个局内强化（方案 B：波间敲词三选一）
signal upgrade_chosen(id)
signal enemy_speed_changed(scale)
## 难度：填空挑战（敌人显示中文 + 部分挖空的提示字母，但仍须输入完整单词）
signal fill_blank_changed(enabled)

var locked_enemy: Node = null
## 输入的字母刚好敲完一个短词，但场上还有以它为前缀的长词（PEN / PENCIL 同一个单元里就有）。
## 这时先不击杀：继续敲就是长词，按空格/回车确认是短词。
var typing_pending_exact: bool = false
## 主题挑战局的主题（空 = 主线关卡）
var run_theme: String = ""
## 单单元自由练习（格式 "book_id::unit_id"，空 = 主线关卡）
var run_unit: String = ""
var current_wave: int = 1
var wave_kills: int = 0
var wave_target: int = 6
var wave_boss_active: bool = false

# ---------------------------------------------------------------- 波次节奏
## 一局 4~5 分钟才留得住人。一只怪大约 2~3 秒（读词 + 敲字），
## 所以每波目标击杀压在 6~11 只：单波 20~30 秒，一局 8~12 波，
## 强化每波拿一次，成长感也不会被 1 分钟的空等冲淡。
const WAVE_TARGET_BASE := 5
const WAVE_TARGET_STEP := 1
const WAVE_TARGET_CAP := 7

## 波次主题：每波换一个「性格」，20 秒一次的循环就不再是同一种刷怪。
## hp / speed / spawn 是倍率（spawn 越小刷得越快），extra_kills 加在当前波目标上。
const WAVE_MODIFIERS := {
	"NORMAL": {"cn": "常规波", "tip": "按平常的节奏来", "hp": 1.0, "speed": 1.0, "spawn": 1.0, "extra_kills": 0, "color": "#9fb3c8"},
	"RUSH": {"cn": "急速波", "tip": "敌人跑得快，但很脆", "hp": 0.7, "speed": 1.2, "spawn": 0.75, "extra_kills": 0, "color": "#ffb347"},
	"ARMOR": {"cn": "装甲波", "tip": "血厚，但走得慢", "hp": 1.7, "speed": 0.72, "spawn": 1.15, "extra_kills": 0, "color": "#7fb2ff"},
	"SWARM": {"cn": "蜂群波", "tip": "怪多，但词短、很脆", "hp": 0.65, "speed": 1.05, "spawn": 0.55, "extra_kills": 3, "color": "#b6ff7a"},
	"ELITE": {"cn": "精英波", "tip": "少而硬", "hp": 1.35, "speed": 0.9, "spawn": 1.35, "extra_kills": -2, "color": "#ff8ad8"},
}
var wave_modifier: String = "NORMAL"
## 波内统计：波清空时用来告诉孩子「这一波打了多久、拿了多少分、最高连了几击」
var wave_time_start: float = 0.0
var wave_score_start: int = 0
var wave_best_combo: int = 0
signal wave_modifier_changed(id, cn, tip)

# ---------------------------------------------------------------- BOSS 战（每 4 波）
## 每几波出一场全屏 BOSS 战：清完小怪的波末换成「打掉大 BOSS 身上的 N 个单词」
## 4 波 ≈ 两分钟一次高潮：太稀会被平淡的小怪波冲淡，太密孩子会累
const BOSS_BATTLE_EVERY := 4
## 限时：超时 BOSS 逃走，基地掉血、不给奖励（逼着孩子一口气读词，而不是拖着磨）
## 45s：足够抄完 3~4 个词，但不允许发呆——原来 60s 把一波拉得太长
const BOSS_BATTLE_TIME_BASE := 45.0
const BOSS_BATTLE_TIME_MIN := 30.0
const BOSS_TIMEOUT_DAMAGE := 25
const BOSS_DEFEAT_BONUS := 120
var boss_battle_active: bool = false
var boss_battle_boss: Node = null
var boss_time_left: float = 0.0
var boss_time_limit: float = 0.0

## 连击阈值：到这个连击数，「连击斩杀」强化才生效
const QUICK_KILL_COMBO := 5

## 局内强化（方案 B）：id -> 已选层数
var upgrades: Dictionary = {}
## 正在弹「敲词三选一」：游戏暂停，但键盘输入还要能用
var upgrade_pending: bool = false

## 连续打对单词的连击数（打错或漏怪归零）
var word_combo: int = 0
var best_combo: int = 0

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	_fit_window_to_screen()
	active_skills = _default_skill_state()
	weapon_timer = Timer.new()
	weapon_timer.one_shot = true
	weapon_timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	weapon_timer.timeout.connect(_on_weapon_timer_timeout)
	add_child(weapon_timer)

func _process(delta):
	if not is_game_active or get_tree().paused:
		return
	elapsed_time += delta
	if boss_battle_active:
		boss_time_left = maxf(boss_time_left - delta, 0.0)
		boss_battle_timer_changed.emit(boss_time_left, boss_time_limit)
		if boss_time_left <= 0.0:
			boss_battle_timeout()

func _default_skill_state() -> Dictionary:
	return {
		"FLAME": false,
		"ICE": false,
		"HEAL": false,
		"SHIELD": false,
		"SPEED": false,
		"POWER": false
	}

var wave_reward_due := false
var _waiting_for_pick := false

func reset_game_state(emit_updates: bool = true):
	_waiting_for_pick = false
	wave_reward_due = false
	if upgrade_pending:
		get_node("/root/UpgradeSystem").cancel()
	for timer in skill_timers.values():
		if is_instance_valid(timer):
			timer.queue_free()
	skill_timers.clear()
	active_skills = _default_skill_state()
	if weapon_timer:
		weapon_timer.stop()
	score = 0
	current_hp = max_hp
	current_weapon = "PISTOL"
	weapon_levels = {"PISTOL": 1}
	weapon_mastery.clear()
	elapsed_time = 0.0
	word_combo = 0
	best_combo = 0
	locked_enemy = null
	current_wave = 1
	wave_kills = 0
	wave_target = WAVE_TARGET_BASE
	wave_boss_active = false
	wave_modifier = "NORMAL"
	wave_time_start = 0.0
	wave_score_start = 0
	wave_best_combo = 0
	boss_battle_active = false
	boss_battle_boss = null
	boss_time_left = 0.0
	boss_time_limit = 0.0
	upgrades.clear()
	upgrade_pending = false
	set_enemy_speed_scale(1.0)
	run_theme = ""
	run_unit = ""
	sentence_mode = false
	sentence_victory = false
	sentence_cleared_count = 0
	sentence_unit_key = ""
	if is_instance_valid(WordBank):
		WordBank.set_run_theme("")
		WordBank.set_run_unit("", "")
	is_game_active = false
	if emit_updates:
		score_updated.emit(score)
		hp_changed.emit(current_hp)
		weapon_changed.emit(current_weapon)
		input_updated.emit("", false)
		typing_hint_updated.emit([])
		wave_changed.emit(current_wave, wave_kills, wave_target)

func start_game(theme: String = "", unit_key: String = "", sentence: bool = false, sentence_unit: String = ""):
	reset_game_state(false)
	sentence_mode = sentence
	sentence_unit_key = String(sentence_unit).strip_edges() if sentence else ""
	run_theme = "" if sentence else String(theme).strip_edges()
	run_unit = "" if sentence else (String(unit_key).strip_edges() if run_theme == "" else "")
	if is_instance_valid(WordBank):
		WordBank.set_run_theme(run_theme)
		if run_unit != "":
			var parts := run_unit.split("::")
			if parts.size() == 2:
				WordBank.set_run_unit(parts[0], parts[1])
			else:
				run_unit = ""
		if run_theme == "" and run_unit == "":
			WordBank.save_progress()
	is_game_active = true
	get_tree().paused = false
	typing_pending_exact = false
	score_updated.emit(score)
	hp_changed.emit(current_hp)
	weapon_changed.emit(current_weapon)
	input_updated.emit("", false)
	typing_hint_updated.emit([])
	wave_changed.emit(current_wave, wave_kills, wave_target)
	_emit_wave_modifier()
	game_started.emit()
	pause_changed.emit(false)

func start_sentence_run(unit_key: String = "") -> void:
	start_game("", "", true, unit_key)

func finish_sentence_run(victory: bool) -> void:
	if not sentence_mode or not is_game_active:
		return
	sentence_victory = victory
	is_game_active = false
	game_over.emit()

func set_paused(paused: bool):
	if upgrade_pending:
		return
	if not is_game_active and paused:
		return
	get_tree().paused = paused
	pause_changed.emit(paused)

func add_score(amount: int):
	if amount <= 0:
		return
	# 「金库」强化：所有得分按层数加成
	score += maxi(1, int(round(float(amount) * get_score_multiplier())))
	score_updated.emit(score)


## 打对一个单词：连击 +1，返回额外奖励分（连击越高给得越多，封顶）
func register_word_hit() -> int:
	word_combo += 1
	best_combo = max(best_combo, word_combo)
	wave_best_combo = max(wave_best_combo, word_combo)
	combo_changed.emit(word_combo)
	return mini(word_combo - 1, 9) * 2


## 打对一个单词：把「单词 = 中文 · 例句」交给 UI 在底部提示一下
func notify_word_learned(word: String, word_cn: String, word_example: String) -> void:
	word_learned.emit(word, word_cn, word_example)


## 漏怪：连击归零（打错字母不清连击，对小孩子不能太严）
func break_combo():
	if word_combo == 0:
		return
	word_combo = 0
	combo_changed.emit(0)

func take_base_damage(amount: int):
	if not is_game_active or amount <= 0:
		return
	if has_skill("SHIELD"):
		show_skill_feedback("SHIELD")
		return
	# 「铁壁」强化：基地受到的伤害按层数减免（最低也要掉 1 点，不然完全无感）
	var applied := maxi(1, int(round(float(amount) * get_base_damage_multiplier())))
	current_hp = max(current_hp - applied, 0)
	hp_changed.emit(current_hp)
	if current_hp == 0:
		is_game_active = false
		record_theme_best()
		game_over.emit()


## 主题 / 单单元挑战局结束时把最高分存下来
func record_theme_best() -> void:
	if not is_instance_valid(WordBank):
		return
	if run_theme != "":
		WordBank.record_theme_score(run_theme, score)
		WordBank.save_progress()
	elif run_unit != "":
		WordBank.record_unit_score(run_unit, score)
		WordBank.save_progress()

func weapon_level(weapon_name: String) -> int:
	if weapon_name == "PISTOL":
		return maxi(1, int(weapon_levels.get("PISTOL", 1)))
	return int(weapon_levels.get(weapon_name, 0))

func is_weapon_owned(weapon_name: String) -> bool:
	return weapon_level(weapon_name) > 0

func is_weapon_maxed(weapon_name: String) -> bool:
	return weapon_level(weapon_name) >= WEAPON_MAX_LEVEL

## 计算某把武器在当前等级下的实际属性（不同武器的升级方向在这里分别定义）。
func weapon_effective_stats(weapon_name: String) -> Dictionary:
	var out: Dictionary = weapon_stats.get(weapon_name, {}).duplicate(true)
	if out.is_empty():
		return out
	var lv: int = clampi(weapon_level(weapon_name), 1, WEAPON_MAX_LEVEL)
	var base_dmg := float(out.get("damage", 0.0))
	var base_rate := float(out.get("fire_rate", 1.0))
	var base_range := float(out.get("range", 400.0))
	var base_splash := float(out.get("splash_radius", 0.0))
	# 默认形态：单发、无扇面、标准弹体/光束；各武器按等级单独改写。
	out["shots"] = 1
	out["fan_step_px"] = 0.0
	out["projectile_scale"] = 1.0
	out["explosion_scale"] = 1.0
	out["beam_width"] = 9.0
	out["beam_color"] = "#ff80ce"
	match weapon_name:
		"PISTOL":
			if lv >= 2:
				out["damage"] = base_dmg * 1.5
				out["penetration"] = "DECAY"
				out["decay_rate"] = 0.35
			if lv >= 3:
				out["damage"] = base_dmg * 2.0
				out["decay_rate"] = 0.15
		"RIFLE":
			if lv >= 2:
				out["damage"] = base_dmg * 1.2
				out["fire_rate"] = base_rate * 1.25
				out["range"] = base_range * 1.2
			if lv >= 3:
				out["damage"] = base_dmg * 1.45
				out["fire_rate"] = base_rate * 1.55
				out["range"] = base_range * 1.45
		"SMG":
			if lv >= 2:
				out["damage"] = base_dmg * 1.15
				out["shots"] = 2
				out["fan_step_px"] = 20.0
			if lv >= 3:
				out["damage"] = base_dmg * 1.3
				out["shots"] = 3
				out["fan_step_px"] = 14.0
		"SHOTGUN":
			if lv >= 2:
				out["damage"] = base_dmg * 1.1
				out["shots"] = 3
				out["fan_step_px"] = 24.0
				out["range"] = base_range * 1.1
			if lv >= 3:
				out["damage"] = base_dmg * 1.25
				out["shots"] = 5
				out["fan_step_px"] = 24.0
				out["range"] = base_range * 1.2
		"SNIPER":
			if lv >= 2:
				out["damage"] = base_dmg * 1.7
				out["range"] = base_range * 1.2
				out["penetration"] = "DECAY"
				out["decay_rate"] = 0.25
			if lv >= 3:
				out["damage"] = base_dmg * 2.6
				out["range"] = base_range * 1.4
				out["penetration"] = "ALL"
				out["decay_rate"] = 0.0
		"LASER":
			if lv >= 2:
				out["damage"] = base_dmg * 1.35
				out["range"] = base_range * 1.1
				out["beam_width"] = 15.0
				out["beam_color"] = "#ffb347"
			if lv >= 3:
				out["damage"] = base_dmg * 1.8
				out["range"] = base_range * 1.2
				out["beam_width"] = 22.0
				out["beam_color"] = "#7dfcff"
		"ROCKET":
			if lv >= 2:
				out["damage"] = base_dmg * 1.4
				out["splash_radius"] = base_splash * 1.35
				out["projectile_scale"] = 1.4
				out["explosion_scale"] = 1.35
			if lv >= 3:
				out["damage"] = base_dmg * 1.9
				out["splash_radius"] = base_splash * 1.75
				out["projectile_scale"] = 1.85
				out["explosion_scale"] = 1.75
		"GRENADE":
			if lv >= 2:
				out["damage"] = base_dmg * 1.45
				out["splash_radius"] = base_splash * 1.2
				out["projectile_scale"] = 1.5
				out["explosion_scale"] = 1.2
			if lv >= 3:
				out["damage"] = base_dmg * 2.0
				out["splash_radius"] = base_splash * 1.5
				out["projectile_scale"] = 1.95
				out["explosion_scale"] = 1.5
	return out

func weapon_damage_multiplier(weapon_name: String) -> float:
	var base: Dictionary = weapon_stats.get(weapon_name, {})
	var base_dmg := float(base.get("damage", 0.0))
	if base_dmg <= 0.0:
		return 1.0
	return float(weapon_effective_stats(weapon_name).get("damage", base_dmg)) / base_dmg

## 每把武器升级后的弹道/弹丸数量（手枪、步枪、激光、火箭、手雷保持单发）。
func weapon_shots(weapon_name: String) -> int:
	return int(weapon_effective_stats(weapon_name).get("shots", 1))

## 升级方向文字说明（给 HUD 和升级提示用，不同武器效果不同）。
func weapon_trait_text(weapon_name: String, level: int = -1) -> String:
	var lv := weapon_level(weapon_name) if level < 0 else clampi(level, 1, WEAPON_MAX_LEVEL)
	match weapon_name:
		"PISTOL":
			if lv >= 3: return "威力翻倍·强穿透"
			if lv == 2: return "威力+50%·穿透"
			return "单发"
		"RIFLE":
			if lv >= 3: return "射速+55%·射程+45%"
			if lv == 2: return "射速+25%·射程+20%"
			return "单发"
		"SMG":
			if lv >= 3: return "弹道×3·威力+30%"
			if lv == 2: return "弹道×2·威力+15%"
			return "单发"
		"SHOTGUN":
			if lv >= 3: return "弹丸×5·重型霰弹"
			if lv == 2: return "弹丸×3·扇面加宽"
			return "单发霰弹"
		"SNIPER":
			if lv >= 3: return "威力+160%·全穿透"
			if lv == 2: return "威力+70%·穿透·射程+"
			return "单发·高伤"
		"LASER":
			if lv >= 3: return "光束极粗·青白高能"
			if lv == 2: return "光束加粗·橙黄高能"
			return "细光束"
		"ROCKET":
			if lv >= 3: return "重型弹体·威力+90%·范围+75%"
			if lv == 2: return "弹体变大·威力+40%·范围+35%"
			return "标准火箭弹"
		"GRENADE":
			if lv >= 3: return "巨型弹体·威力翻倍·范围+50%"
			if lv == 2: return "弹体变大·威力+45%·范围+20%"
			return "标准手雷"
	return "强化"

## 输入右侧武器词：未拥有则永久解锁 Lv1；已拥有只切换装备，不会升级。
## 升级必须靠装备该武器击破敌人积累熟练度（见 add_weapon_mastery）。
func acquire_weapon(weapon_name: String) -> int:
	if not weapon_stats.has(weapon_name):
		return 0
	var before := weapon_level(weapon_name)
	var newly_unlocked := before <= 0
	if newly_unlocked:
		weapon_levels[weapon_name] = 1
		weapon_mastery[weapon_name] = 0
	current_weapon = weapon_name
	if weapon_timer:
		weapon_timer.stop()
	weapon_changed.emit(current_weapon)
	if newly_unlocked:
		weapon_upgraded.emit(weapon_name, 1)
	return weapon_level(weapon_name)

func weapon_mastery_charge(weapon_name: String) -> int:
	return int(weapon_mastery.get(weapon_name, 0))

## 当前等级升到下一级所需熟练度；未拥有或已满级返回 0。
func weapon_mastery_needed(weapon_name: String) -> int:
	var lv := weapon_level(weapon_name)
	if lv <= 0 or lv >= WEAPON_MAX_LEVEL:
		return 0
	return WEAPON_MASTERY_LV1 if lv == 1 else WEAPON_MASTERY_LV2

## 击破敌人时给当前装备的武器充能（长词额外 +1）。
## 充满后永久升到下一级，并同时提升威力与弹道数。
func add_weapon_mastery(base_gain: int) -> void:
	if base_gain <= 0:
		return
	var weapon_name := current_weapon
	var lv := weapon_level(weapon_name)
	if lv <= 0 or lv >= WEAPON_MAX_LEVEL:
		return
	var needed := weapon_mastery_needed(weapon_name)
	var charge := weapon_mastery_charge(weapon_name) + base_gain
	var leveled := false
	while lv < WEAPON_MAX_LEVEL and charge >= needed and needed > 0:
		charge -= needed
		lv += 1
		weapon_levels[weapon_name] = lv
		leveled = true
		needed = weapon_mastery_needed(weapon_name)
	if lv >= WEAPON_MAX_LEVEL:
		charge = 0
	weapon_mastery[weapon_name] = charge
	if leveled:
		weapon_changed.emit(current_weapon)
		weapon_upgraded.emit(weapon_name, lv)
	weapon_mastery_changed.emit(weapon_name, charge, needed)

func weapon_status_text() -> String:
	var weapon_name := current_weapon
	var lv := weapon_level(weapon_name)
	var eff := weapon_effective_stats(weapon_name)
	var dmg := int(round(float(eff.get("damage", 0))))
	var trait_text := weapon_trait_text(weapon_name, lv)
	if lv >= WEAPON_MAX_LEVEL:
		return "%s Lv%d · 已满级\n威力 %d · %s\n本局永久" % [weapon_name, lv, dmg, trait_text]
	return "%s Lv%d · 熟练 %d/%d\n威力 %d · %s\n本局永久" % [
		weapon_name, lv, weapon_mastery_charge(weapon_name), weapon_mastery_needed(weapon_name), dmg, trait_text]

func set_weapon(weapon_name: String):
	# 兼容旧调用：现在等同于“解锁/切换并永久装备”。
	acquire_weapon(weapon_name)

func _on_weapon_timer_timeout():
	# 武器已改为本局永久获得，不再回退手枪。
	pass

func get_weapon_time_left() -> float:
	return 0.0

func heal_base(amount: int):
	current_hp = min(current_hp + amount, max_hp)
	hp_changed.emit(current_hp)

func freeze_all_enemies(duration: float):
	get_tree().call_group("enemies", "freeze", duration)

func activate_skill(skill_name: String):
	if not active_skills.has(skill_name):
		return
	if skill_name == "HEAL":
		heal_base(HEAL_AMOUNT)
		skill_activated.emit("HEAL")
		return
	if skill_name == "ICE":
		_start_timed_skill("ICE", ICE_FREEZE_DURATION)
		freeze_all_enemies(ICE_FREEZE_DURATION)
		skill_activated.emit("ICE")
		return
	_start_timed_skill(skill_name, SKILL_DURATION)
	skill_activated.emit(skill_name)

func _start_timed_skill(skill_name: String, duration: float):
	active_skills[skill_name] = true
	if skill_timers.has(skill_name) and is_instance_valid(skill_timers[skill_name]):
		skill_timers[skill_name].stop()
		skill_timers[skill_name].start(duration)
		return
	var timer = Timer.new()
	timer.one_shot = true
	timer.process_mode = Node.PROCESS_MODE_PAUSABLE
	timer.timeout.connect(func(): deactivate_skill(skill_name))
	add_child(timer)
	skill_timers[skill_name] = timer
	timer.start(duration)

func deactivate_skill(skill_name: String):
	if active_skills.has(skill_name):
		active_skills[skill_name] = false
	if skill_timers.has(skill_name):
		var timer = skill_timers[skill_name]
		if is_instance_valid(timer):
			timer.queue_free()
		skill_timers.erase(skill_name)
	skill_deactivated.emit(skill_name)

func has_skill(skill_name: String) -> bool:
	return active_skills.get(skill_name, false)

func get_damage_multiplier() -> float:
	var multiplier = 1.0
	if has_skill("POWER"):
		multiplier *= 2.0
	if has_skill("FLAME"):
		multiplier *= 1.2
	return multiplier

func get_fire_rate_multiplier() -> float:
	var pace := 2.0 if has_skill("SPEED") else 1.0
	return pace * (1.0 + upgrade_value("RUSH", [0.15, 0.25, 0.35]))

func has_flame_active() -> bool:
	return has_skill("FLAME")

func can_one_shot_tank() -> bool:
	if current_weapon in ["SNIPER", "ROCKET", "GRENADE"]:
		return true
	return has_skill("POWER") or has_skill("FLAME")

func get_active_skill_summary() -> String:
	var active := PackedStringArray()
	for skill_name in active_skills.keys():
		if active_skills[skill_name]:
			active.append(skill_name)
	return "None" if active.is_empty() else ", ".join(active)

func show_skill_feedback(skill_name: String):
	skill_activated.emit(skill_name)


## 左侧道具词的效果短标：HUD 上要写清楚「拿了它到底在干什么」，
## 否则孩子只看到一个英文单词闪一下，根本不知道发生了什么。
const SKILL_LABELS := {
	"POWER": "力量 击退×2",
	"SPEED": "加速 射速×2",
	"FLAME": "火焰 爆炸击退",
	"ICE": "冰冻 定住全场",
	"SHIELD": "护盾 免伤1次",
	"HEAL": "治疗",
}

## HUD「生效中」列表：每个技能带上剩余秒数。
## 以前这里只有 "ACTIVE: POWER" 这种内部代号，而且没有倒计时，看起来就像什么都没发生。
func get_active_effect_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for skill_name in active_skills.keys():
		if not bool(active_skills[skill_name]):
			continue
		var label := String(SKILL_LABELS.get(skill_name, skill_name))
		var timer = skill_timers.get(skill_name)
		if timer != null and is_instance_valid(timer) and timer.time_left > 0.0:
			lines.append("%s %.0fs" % [label, ceil(timer.time_left)])
		else:
			lines.append(label)
	return lines

## 「力量」：炮火的击退也翻倍。
## 伤害翻倍在这个游戏里根本看不出来（打死敌人靠打字，血条无关），被顶回去是看得见的。
func get_knockback_multiplier() -> float:
	return 2.0 if has_skill("POWER") else 1.0

## 有没有某个局内强化
func has_upgrade(id: String) -> bool:
	return upgrade_level(id) > 0


## 这个强化叠到第几层（0 = 没拿过，上限见 UpgradeSystem.MAX_LEVEL）
func upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))


## 强化按层数取值：values 是 Lv1..LvN 的数值表；没拿过返回 0
func upgrade_value(id: String, values: Array) -> float:
	var lv := upgrade_level(id)
	if lv <= 0 or values.is_empty():
		return 0.0
	return float(values[clampi(lv, 1, values.size()) - 1])


## 「金库」：所有得分加成（Lv1 +30% / Lv2 +50% / Lv3 +80%）
func get_score_multiplier() -> float:
	return 1.0 + upgrade_value("GOLD", [0.3, 0.5, 0.8])


## 「铁壁」：基地受到的伤害减免（Lv1 -15% / Lv2 -30% / Lv3 -45%）
func get_base_damage_multiplier() -> float:
	return clampf(1.0 - upgrade_value("WALL", [0.15, 0.30, 0.45]), 0.1, 1.0)


func add_upgrade(id: String) -> void:
	upgrades[id] = mini(upgrade_level(id) + 1, 3)
	upgrade_chosen.emit(id)


## 「连击斩杀」：完整拼出至少 5 个字母的词，连击达标后可额外消灭一只残血小怪。
## 层数越高要求的连击越低（5 / 4 / 3）。
func quick_kill_ready(word_length: int) -> bool:
	if not has_upgrade("FAST"):
		return false
	var need := int(upgrade_value("FAST", [QUICK_KILL_COMBO, QUICK_KILL_COMBO - 1, QUICK_KILL_COMBO - 2]))
	if word_combo < need:
		return false
	return word_length >= 5


func register_enemy_killed(is_boss: bool = false, mastered := true) -> void:
	if _waiting_for_pick or upgrade_pending or not is_game_active:
		return
	if is_boss:
		# 只有完整拼出首领最后一个词才会触发胜利卡，超时撤退不发奖励。
		if boss_battle_active and mastered:
			var bonus: int = BOSS_DEFEAT_BONUS + current_wave * 10
			boss_battle_active = false
			boss_battle_boss = null
			boss_time_left = 0.0
			add_score(bonus)
			boss_battle_ended.emit(true, bonus)
			advance_wave(true)
		elif boss_battle_active:
			return
		else:
			advance_wave(mastered)
	elif not wave_boss_active:
		wave_kills = mini(wave_kills + 1, wave_target)
		wave_changed.emit(current_wave, wave_kills, wave_target)


## 漏到底部的怪也算「这一只处理完了」：照样扣基地血、记 miss、断连击，
## 但波次进度必须往前走。否则越漏越多、越多越漏，孩子会卡在同一波里
## 看着基地血一点点掉光——这种死亡螺旋是最让人沮丧的手感。
func register_leak() -> void:
	if upgrade_pending or _waiting_for_pick or not is_game_active:
		return
	if wave_boss_active or boss_battle_active:
		return
	wave_kills = mini(wave_kills + 1, wave_target)
	wave_changed.emit(current_wave, wave_kills, wave_target)


## 这一波是不是 BOSS 战（每 BOSS_BATTLE_EVERY 波一次）
func is_boss_battle_wave(wave: int = -1) -> bool:
	var w: int = current_wave if wave < 0 else wave
	return w > 0 and w % BOSS_BATTLE_EVERY == 0


# ---------------------------------------------------------------- 波次节奏

## 第 w 波要打掉多少只小怪才有资格见到波末 BOSS
func wave_target_for(w: int) -> int:
	var def: Dictionary = WAVE_MODIFIERS.get(wave_modifier, WAVE_MODIFIERS["NORMAL"])
	var extra: int = int(def.get("extra_kills", 0))
	return clampi(WAVE_TARGET_BASE + (w - 1) * WAVE_TARGET_STEP + extra, 3, WAVE_TARGET_CAP)


## 抽这一波的主题：第一波永远是常规波（先让孩子学会怎么打），之后随机，
## 但不连着重复同一种；BOSS 波固定常规（BOSS 自己就是高潮，不用再叠主题）。
func _roll_wave_modifier() -> void:
	if current_wave <= 1 or is_boss_battle_wave():
		wave_modifier = "NORMAL"
		return
	var pool: Array = []
	for id in WAVE_MODIFIERS.keys():
		if String(id) != wave_modifier:
			pool.append(id)
	if pool.is_empty():
		wave_modifier = "NORMAL"
		return
	wave_modifier = String(pool[randi() % pool.size()])


func modifier_def(id: String = "") -> Dictionary:
	var key: String = wave_modifier if id == "" else id
	return WAVE_MODIFIERS.get(key, WAVE_MODIFIERS["NORMAL"])


## 波次主题对敌人血量 / 速度、刷怪间隔的倍率
func modifier_value(key: String, fallback: float = 1.0) -> float:
	return float(modifier_def().get(key, fallback))


func set_fill_blank_mode(enabled: bool) -> void:
	if fill_blank_mode == enabled:
		return
	fill_blank_mode = enabled
	fill_blank_changed.emit(fill_blank_mode)

func set_enemy_speed_scale(value: float) -> void:
	value = clampf(value, ENEMY_SPEED_STEPS[0], ENEMY_SPEED_STEPS[-1])
	if is_equal_approx(enemy_speed_scale, value):
		return
	enemy_speed_scale = value
	enemy_speed_changed.emit(enemy_speed_scale)

func step_enemy_speed(direction: int) -> void:
	var nearest := 0
	for i in range(ENEMY_SPEED_STEPS.size()):
		if absf(float(ENEMY_SPEED_STEPS[i]) - enemy_speed_scale) < absf(float(ENEMY_SPEED_STEPS[nearest]) - enemy_speed_scale):
			nearest = i
	set_enemy_speed_scale(float(ENEMY_SPEED_STEPS[clampi(nearest + direction, 0, ENEMY_SPEED_STEPS.size() - 1)]))

## 敌人推进速度的总系数：全局油门 × 开局新手减速。
## 只改 GameConfig.ENEMY_SPEED_SCALE 就能整体调快/调慢，不用改每个敌人的 speed。
func enemy_speed_factor() -> float:
	var factor: float = GameConfig.ENEMY_SPEED_SCALE
	if elapsed_time < GameConfig.ROOKIE_TIME:
		var k: float = 1.0 - elapsed_time / GameConfig.ROOKIE_TIME
		factor *= lerpf(1.0, GameConfig.ROOKIE_SPEED_SCALE, k)
	return factor


## 长词速度折扣：词越长走得越慢，给读词 + 找键留出时间。
func word_speed_factor(word_length: int) -> float:
	var extra: int = maxi(0, word_length - 3)
	return 1.0 - minf(
		GameConfig.LONG_WORD_SLOW_CAP,
		extra * GameConfig.LONG_WORD_SLOW_PER_LETTER
	)


func modifier_cn(id: String = "") -> String:
	return String(modifier_def(id).get("cn", "常规波"))


func modifier_tip(id: String = "") -> String:
	return String(modifier_def(id).get("tip", ""))


func modifier_color(id: String = "") -> String:
	return String(modifier_def(id).get("color", "#9fb3c8"))


func _emit_wave_modifier() -> void:
	wave_modifier_changed.emit(wave_modifier, modifier_cn(), modifier_tip())


func _reset_wave_stats() -> void:
	wave_time_start = elapsed_time
	wave_score_start = score
	wave_best_combo = 0


## 本波已经打了多久（秒）
func current_wave_seconds() -> float:
	return maxf(0.0, elapsed_time - wave_time_start)


## 本波拿了多少分
func current_wave_score() -> int:
	return maxi(0, score - wave_score_start)


## 波次推进（打完 BOSS / BOSS 逃走都走这里）
func advance_wave(victory: bool = false) -> void:
	if _waiting_for_pick or upgrade_pending:
		return
	wave_boss_active = false
	wave_reward_due = victory
	wave_cleared.emit(current_wave)
	wave_reward_due = false
	_waiting_for_pick = upgrade_pending
	if not _waiting_for_pick:
		_begin_next_wave()


func finish_wave_offer() -> void:
	if not _waiting_for_pick or upgrade_pending:
		return
	_waiting_for_pick = false
	if is_game_active:
		_begin_next_wave()


func _begin_next_wave() -> void:
	current_wave += 1
	wave_kills = 0
	_roll_wave_modifier()
	wave_target = wave_target_for(current_wave)
	_reset_wave_stats()
	_emit_wave_modifier()
	wave_changed.emit(current_wave, wave_kills, wave_target)


## 全屏 BOSS 战开始：限时、专属音乐、顶部血条倒计时都由 UI 接信号处理
func start_boss_battle(boss: Node) -> void:
	if boss_battle_active or not is_game_active:
		return
	var stage: int = maxi(1, current_wave / BOSS_BATTLE_EVERY)
	boss_time_limit = maxf(BOSS_BATTLE_TIME_MIN, BOSS_BATTLE_TIME_BASE - float(stage - 1) * 6.0)
	boss_time_left = boss_time_limit
	boss_battle_active = true
	boss_battle_boss = boss
	wave_boss_active = true
	boss_battle_started.emit(boss, boss_time_limit)
	boss_battle_timer_changed.emit(boss_time_left, boss_time_limit)


## BOSS 身上又掉了一个词：UI 上「还剩 N 个词」要跟着变
func notify_boss_word_broken(remaining: int, total: int) -> void:
	boss_battle_word_broken.emit(remaining, total)


## 限时到了：BOSS 逃走，基地掉血，不给奖励，但波次照常推进（不能卡住）
func boss_battle_timeout() -> void:
	if not boss_battle_active:
		return
	var boss: Node = boss_battle_boss
	end_boss_battle(false)
	if is_instance_valid(boss) and boss.has_method("retreat"):
		boss.retreat()
	break_combo()
	take_base_damage(BOSS_TIMEOUT_DAMAGE)
	if is_game_active:
		advance_wave(false)


## 结束 BOSS 战状态（胜利结算走 register_enemy_killed，失败走这里）
func end_boss_battle(victory: bool, bonus: int = 0) -> void:
	if not boss_battle_active:
		return
	boss_battle_active = false
	boss_battle_boss = null
	boss_time_left = 0.0
	wave_boss_active = false
	boss_battle_ended.emit(victory, bonus)

# --- 窗口适配 ---------------------------------------------------------------
# 设计单位 1152x648（所有布局都按这套坐标写），但**画布空间是它的 2 倍**（project.godot 里
# viewport 2304x1296），窗口按屏幕大小定。于是：窗口像素 = 设计单位 * fit，而每个按像素写的
# 元素只占画布的 1/2 —— 结果就是 1080P 上元素大小只有原来的 ~0.77 倍（原来是 1.53 倍）。
#
# 为什么这么做：直接把窗口缩到 1152x648 会变成屏幕中间一小块；把画布放大、窗口不变，
# 就能「整屏铺满 + 元素减半」，战场也顺带多出地方放敌人。
# 想再调大小：只改 project.godot 的 viewport（越小元素越大），别动下面的 DESIGN_SIZE。
const DESIGN_SIZE := Vector2(1152.0, 648.0)

## 画布 = 设计单位 × CANVAS_SCALE（project.godot 的 viewport 2304x1296 就是 1152x648 的两倍）。
##
## 为什么要这么做：窗口铺满屏幕时（1080P 上约 1.8 倍），按设计像素写的元素会显得巨大。
## 把画布放大一倍、元素像素不动，屏幕上就只剩 ~0.9 倍（= 原来的一半），战场也顺手多出一倍空地。
## 代价：世界位移（敌人下落、子弹飞行、溅射半径、侧栏滚动、出生边距）也要乘这个倍数，
## 屏幕上看到的速度 / 覆盖范围才跟放大画布前一致，否则整局会慢一半。
const CANVAS_SCALE := 2.0

func _fit_window_to_screen() -> void:
	# 无头 / 测试环境没有真实窗口，跳过
	if DisplayServer.get_name() == "headless":
		return
	var screen := DisplayServer.window_get_current_screen()
	# macOS / Retina 上 screen_get_usable_rect 给的是物理像素，而窗口尺寸按逻辑像素算，
	# 不除缩放系数的话窗口会算出屏幕那么大、底部被裁掉。
	var usable_px := DisplayServer.screen_get_usable_rect(screen).size
	var hidpi: float = clampf(DisplayServer.screen_get_scale(screen), 1.0, 4.0)
	var usable := Vector2(usable_px) / hidpi
	if usable.x <= 0 or usable.y <= 0:
		return
	# 留一点边距，别顶着菜单栏和 Dock
	var fit: float = minf(
		usable.x * 0.94 / DESIGN_SIZE.x,
		usable.y * 0.92 / DESIGN_SIZE.y
	)
	fit = clampf(fit, 1.0, 2.5)
	var target := Vector2i(
		int(round(DESIGN_SIZE.x * fit)),
		int(round(DESIGN_SIZE.y * fit))
	)
	if DisplayServer.window_get_size() != target:
		DisplayServer.window_set_size(target)
	_center_window(target)

func _center_window(win: Vector2i) -> void:
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var pos := Vector2i(
		usable.position.x + (usable.size.x - win.x) / 2,
		usable.position.y + (usable.size.y - win.y) / 2
	)
	DisplayServer.window_set_position(pos)
