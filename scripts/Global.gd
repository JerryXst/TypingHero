extends Node

# --- Domain Design: Game Configuration ---
# Encapsulating data definitions to ensure high cohesion.
class GameConfig:
	const ENEMY_TYPES = {
		"STANDARD": {
			"hp": 20, "speed": 52.5, "damage": 5, "dodge_chance": 0.0,
			"texture": "enemy_standard.svg", "scale": 1.0, "score": 10
		},
		"SCOUT": {
			"hp": 10, "speed": 90.0, "damage": 3, "dodge_chance": 0.2, # 20% dodge
			"texture": "enemy_scout.svg", "scale": 0.8, "score": 15
		},
		"TANK": {
			"hp": 50, "speed": 30.0, "damage": 10, "dodge_chance": 0.0,
			"texture": "enemy_tank.svg", "scale": 1.2, "score": 25
		}
	}

	const WEAPON_STATS = {
		"PISTOL": {
			"damage": 5, "fire_rate": 2.0, "speed": 600, "range": 400,
			"type": "PROJECTILE", "pen_type": "NONE",
			"splash_radius": 0, "knockback": 2.0,
			"texture": "icon_bullet.svg", "scale": 0.5
		},
		"RIFLE": {
			"damage": 12, "fire_rate": 8.0, "speed": 900, "range": 600,
			"type": "PROJECTILE", "pen_type": "NONE",
			"splash_radius": 0, "knockback": 5.0,
			"texture": "icon_bullet.svg", "scale": 0.6
		},
		"SMG": {
			"damage": 4, "fire_rate": 15.0, "speed": 800, "range": 350,
			"type": "PROJECTILE", "pen_type": "NONE",
			"splash_radius": 0, "knockback": 1.5,
			"texture": "icon_bullet.svg", "scale": 0.5
		},
		"SHOTGUN": {
			"damage": 15, "fire_rate": 1.2, "speed": 700, "range": 300,
			"type": "PROJECTILE", "pen_type": "NONE",
			"splash_radius": 0, "knockback": 20.0, # High knockback
			"texture": "icon_bullet.svg", "scale": 0.7
		},
		"SNIPER": {
			"damage": 60, "fire_rate": 0.8, "speed": 1800, "range": 1000,
			"type": "PROJECTILE", "pen_type": "DECAY", "decay_rate": 0.4,
			"splash_radius": 0, "knockback": 10.0,
			"texture": "icon_bullet.svg", "scale": 0.8
		},
		"LASER": {
			"damage": 4, "fire_rate": 12.0, "range": 800,
			"type": "INSTANT", "pen_type": "ALL",
			"splash_radius": 0, "knockback": 0.0
		},
		"ROCKET": {
			"damage": 40, "fire_rate": 0.6, "speed": 450, "range": 800,
			"type": "AOE", "pen_type": "NONE",
			"splash_radius": 120, "knockback": 500.0, # High explosive knockback
			"texture": "icon_rocket.svg", "scale": 0.9
		},
		"GRENADE": {
			"damage": 25, "fire_rate": 1.0, "speed": 350, "range": 500,
			"type": "AOE", "pen_type": "NONE",
			"splash_radius": 150, "knockback": 500.0,
			"texture": "icon_grenade.svg", "scale": 1.0
		}
	}

# Game State
var score: int = 0
var current_hp: int = 100
var max_hp: int = 100
var current_weapon: String = "PISTOL" # Default weapon
var weapon_stats = GameConfig.WEAPON_STATS # Expose for easy access

# Skill System Definitions
# 道具区域当前只有“冰冻”具备冻结怪物5秒的效果，其他的比如火焰、威力、速度等等，也要实装对应的效果。
var active_skills: Dictionary = {
	"FLAME": false, # Effect: Adds Fire DOT (Damage Over Time) to all attacks
	"ICE": false, # Effect: Adds Slow/Freeze chance to attacks
	"HEAL": false, # Instant Effect
	"SHIELD": false, # State: Blocks next damage
	"SPEED": false, # State: Fire rate x2
	"POWER": false # State: Damage x2
}
var skill_timers: Dictionary = {}
var weapon_timer: Timer = null
var weapon_duration: float = 10.0

# Signals
signal score_updated(new_score)
signal weapon_changed(new_weapon)
signal skill_activated(skill_name)
signal skill_deactivated(skill_name)
signal hp_changed(new_hp)
signal game_over

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	# Create weapon timer
	weapon_timer = Timer.new()
	weapon_timer.one_shot = true
	weapon_timer.timeout.connect(_on_weapon_timer_timeout)
	add_child(weapon_timer)

func add_score(amount: int):
	score += amount
	score_updated.emit(score)

func take_base_damage(amount: int):
	if active_skills["SHIELD"]:
		# Shield absorbs one hit then breaks? Or lasts for duration?
		# User requirement: "减弱怪物能力" vs "增加玩家能力"
		# Let's say Shield absorbs damage completely while active? Or just reduces?
		# Original: Immune. Let's keep immunity but maybe flash shield?
		return

	current_hp -= amount
	if current_hp < 0: current_hp = 0
	hp_changed.emit(current_hp)
	
	if current_hp == 0:
		game_over.emit()

func set_weapon(weapon_name: String):
	current_weapon = weapon_name
	weapon_changed.emit(current_weapon)
	
	# Start weapon timer for non-pistol weapons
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
	current_hp += amount
	if current_hp > max_hp:
		current_hp = max_hp
	hp_changed.emit(current_hp)

func freeze_all_enemies(duration: float):
	get_tree().call_group("enemies", "freeze", duration)

# Skill System Methods
func activate_skill(skill_name: String):
	if skill_name == "HEAL":
		heal_base(20)
		skill_activated.emit("HEAL")
		return

	if skill_name == "ICE":
		# Original logic: Freeze all enemies on screen.
		freeze_all_enemies(5.0)
		skill_activated.emit("ICE")
		return

	# Buff Skills
	if active_skills.has(skill_name):
		active_skills[skill_name] = true
	
	var duration = 10.0 # Standard duration
	
	if skill_timers.has(skill_name):
		skill_timers[skill_name].time_left = duration # Reset
	else:
		var timer = get_tree().create_timer(duration)
		skill_timers[skill_name] = timer
		timer.timeout.connect(func(): deactivate_skill(skill_name))
	
	skill_activated.emit(skill_name)

func deactivate_skill(skill_name: String):
	if active_skills.has(skill_name):
		active_skills[skill_name] = false
	skill_timers.erase(skill_name)
	skill_deactivated.emit(skill_name)

func has_skill(skill_name: String) -> bool:
	return active_skills.get(skill_name, false)

func get_damage_multiplier() -> float:
	var multiplier = 1.0
	
	if active_skills.get("POWER", false):
		multiplier *= 2.0 # Double damage
	
	if active_skills.get("FLAME", false):
		multiplier *= 1.2 # 20% boost
	
	return multiplier

func get_fire_rate_multiplier() -> float:
	var multiplier = 1.0
	
	if active_skills.get("SPEED", false):
		multiplier *= 2.0 # Double fire speed
		
	return multiplier

func has_flame_active() -> bool:
	return "FLAME" in active_skills
