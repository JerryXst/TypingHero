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

	const ENEMY_TYPES = {
		"STANDARD": {
			"hp": 50, "speed": 52.5, "damage": 5, "dodge_chance": 0.0,
			"texture": "enemy_body_standard.svg", "scale": 1.0, "score": 10
		},
		"SCOUT": {
			"hp": 25, "speed": 90.0, "damage": 3, "dodge_chance": 0.2,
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
			"damage": 40, "fire_rate": 0.6, "speed": 450, "range": 800,
			"type": "AOE", "penetration": "NONE",
			"splash_radius": 120, "knockback": 500.0,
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
var weapon_stats = GameConfig.WEAPON_STATS
var active_skills: Dictionary = {}
var skill_timers: Dictionary = {}
var weapon_timer: Timer = null
var weapon_duration: float = 10.0
var elapsed_time: float = 0.0
var is_game_active: bool = false

signal score_updated(new_score)
signal weapon_changed(new_weapon)
signal skill_activated(skill_name)
signal skill_deactivated(skill_name)
signal hp_changed(new_hp)
signal game_over
signal game_started
signal pause_changed(is_paused)
signal input_updated(input_text, is_error)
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

var locked_enemy: Node = null
## 主题挑战局的主题（空 = 主线关卡）
var run_theme: String = ""
var current_wave: int = 1
var wave_kills: int = 0
var wave_target: int = 6
var wave_boss_active: bool = false

# ---------------------------------------------------------------- BOSS 战（每 5 波）
## 每几波出一场全屏 BOSS 战：清完小怪的波末换成「打掉大 BOSS 身上的 N 个单词」
const BOSS_BATTLE_EVERY := 5
## 限时：超时 BOSS 逃走，基地掉血、不给奖励（逼着孩子一口气读词，而不是拖着磨）
const BOSS_BATTLE_TIME_BASE := 60.0
const BOSS_BATTLE_TIME_MIN := 40.0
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

func reset_game_state(emit_updates: bool = true):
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
	elapsed_time = 0.0
	word_combo = 0
	best_combo = 0
	locked_enemy = null
	current_wave = 1
	wave_kills = 0
	wave_target = 6
	wave_boss_active = false
	boss_battle_active = false
	boss_battle_boss = null
	boss_time_left = 0.0
	boss_time_limit = 0.0
	upgrades.clear()
	upgrade_pending = false
	run_theme = ""
	if is_instance_valid(WordBank):
		WordBank.set_run_theme("")
	is_game_active = false
	if emit_updates:
		score_updated.emit(score)
		hp_changed.emit(current_hp)
		weapon_changed.emit(current_weapon)
		input_updated.emit("", false)
		wave_changed.emit(current_wave, wave_kills, wave_target)

func start_game(theme: String = ""):
	reset_game_state(false)
	run_theme = String(theme).strip_edges()
	if is_instance_valid(WordBank):
		WordBank.set_run_theme(run_theme)
		if run_theme == "":
			WordBank.save_progress()
	is_game_active = true
	get_tree().paused = false
	score_updated.emit(score)
	hp_changed.emit(current_hp)
	weapon_changed.emit(current_weapon)
	input_updated.emit("", false)
	wave_changed.emit(current_wave, wave_kills, wave_target)
	game_started.emit()
	pause_changed.emit(false)

func set_paused(paused: bool):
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


## 主题挑战局结束时把最高分存下来（图鉴里显示）
func record_theme_best() -> void:
	if run_theme == "" or not is_instance_valid(WordBank):
		return
	WordBank.record_theme_score(run_theme, score)
	if is_instance_valid(WordBank):
		WordBank.save_progress()

func set_weapon(weapon_name: String):
	if not weapon_stats.has(weapon_name):
		return
	current_weapon = weapon_name
	weapon_changed.emit(current_weapon)
	if weapon_name != "PISTOL":
		weapon_timer.start(weapon_duration)
	else:
		weapon_timer.stop()

func _on_weapon_timer_timeout():
	set_weapon("PISTOL")

func get_weapon_time_left() -> float:
	if weapon_timer and not weapon_timer.is_stopped():
		return weapon_timer.time_left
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
	return 2.0 if has_skill("SPEED") else 1.0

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


## 「连击斩杀」：连击够高时，4 字母以上的词少敲最后一个字母也算打对。
## 层数越高要求的连击越低（5 / 4 / 3）。
func quick_kill_ready(word_length: int) -> bool:
	if not has_upgrade("FAST"):
		return false
	var need := int(upgrade_value("FAST", [QUICK_KILL_COMBO, QUICK_KILL_COMBO - 1, QUICK_KILL_COMBO - 2]))
	if word_combo < need:
		return false
	return word_length >= 4


func register_enemy_killed(is_boss: bool = false) -> void:
	if not is_game_active:
		return
	if is_boss:
		# BOSS 战里的大 BOSS 打掉了：先结算奖励，再推进波次
		if boss_battle_active:
			var bonus: int = BOSS_DEFEAT_BONUS + current_wave * 10
			boss_battle_active = false
			boss_battle_boss = null
			boss_time_left = 0.0
			add_score(bonus)
			boss_battle_ended.emit(true, bonus)
		advance_wave()
	elif not wave_boss_active:
		wave_kills = mini(wave_kills + 1, wave_target)
		wave_changed.emit(current_wave, wave_kills, wave_target)


## 这一波是不是 BOSS 战（每 BOSS_BATTLE_EVERY 波一次）
func is_boss_battle_wave(wave: int = -1) -> bool:
	var w: int = current_wave if wave < 0 else wave
	return w > 0 and w % BOSS_BATTLE_EVERY == 0


## 波次推进（打完 BOSS / BOSS 逃走都走这里）
func advance_wave() -> void:
	var cleared_wave := current_wave
	wave_boss_active = false
	wave_cleared.emit(cleared_wave)
	current_wave += 1
	wave_kills = 0
	wave_target = mini(6 + (current_wave - 1) * 2, 16)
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
		advance_wave()


## 结束 BOSS 战状态（胜利结算走 register_enemy_killed，失败走这里）
func end_boss_battle(victory: bool, bonus: int = 0) -> void:
	if not boss_battle_active:
		return
	boss_battle_active = false
	boss_battle_boss = null
	boss_time_left = 0.0
	wave_boss_active = false
	boss_battle_ended.emit(victory, bonus)
