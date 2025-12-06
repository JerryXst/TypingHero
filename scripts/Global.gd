extends Node

# Game State
var score: int = 0
var resources: int = 0
var current_weapon: String = "PISTOL" # Default weapon

var weapon_stats = {
	"PISTOL": {"damage": 2, "fire_rate": 2.0, "speed": 600, "type": "PROJECTILE", "scale": 0.5, "texture": "bullet_sprite.png"},
	"RIFLE": {"damage": 10, "fire_rate": 20.0, "speed": 900, "type": "PROJECTILE", "scale": 0.6, "texture": "bullet_sprite.png"},
	"SMG": {"damage": 4, "fire_rate": 30.0, "speed": 800, "type": "PROJECTILE", "scale": 0.5, "texture": "bullet_sprite.png"},
	"GRENADE": {"damage": 20, "fire_rate": 0.5, "speed": 300, "type": "AOE", "radius": 150, "scale": 1.0, "texture": "grenade_sprite.png"},
	"LASER": {"damage": 5, "fire_rate": 10.0, "type": "INSTANT"},
	"SHOTGUN": {"damage": 15, "fire_rate": 1.0, "speed": 700, "type": "PROJECTILE", "scale": 0.7, "texture": "bullet_sprite.png"},
	"SNIPER": {"damage": 50, "fire_rate": 0.5, "speed": 1500, "type": "PROJECTILE", "scale": 0.8, "texture": "bullet_sprite.png"},
	"ROCKET": {"damage": 30, "fire_rate": 0.8, "speed": 400, "type": "AOE", "radius": 120, "scale": 0.8, "texture": "rocket_sprite.png"}
}

var weapon_timer: Timer

# Skill System
var active_skills: Array = []
var skill_timers: Dictionary = {}

# Signals
signal score_updated(new_score)
signal resources_updated(new_resources)
signal weapon_changed(new_weapon)
signal skill_activated(skill_name)
signal skill_deactivated(skill_name)
signal hp_updated(new_hp)
signal game_over

var max_hp: int = 100
var current_hp: int = 100

func _ready():
	weapon_timer = Timer.new()
	weapon_timer.one_shot = true
	weapon_timer.wait_time = 10.0
	weapon_timer.timeout.connect(_on_weapon_timer_timeout)
	add_child(weapon_timer)

func add_score(amount: int):
	score += amount
	score_updated.emit(score)

func add_resources(amount: int):
	resources += amount
	resources_updated.emit(resources)

func take_base_damage(amount: int):
	current_hp -= amount
	if current_hp < 0:
		current_hp = 0
	
	hp_updated.emit(current_hp)
	
	if current_hp == 0:
		game_over.emit()

func set_weapon(weapon_name: String):
	current_weapon = weapon_name
	weapon_changed.emit(current_weapon)
	
	if weapon_name != "PISTOL":
		weapon_timer.start()

func _on_weapon_timer_timeout():
	set_weapon("PISTOL")

# Skill System Methods
func activate_skill(skill_name: String):
	# If already active, restart timer
	if skill_name in active_skills:
		if skill_name in skill_timers:
			skill_timers[skill_name].start()
		return
	
	active_skills.append(skill_name)
	skill_activated.emit(skill_name)
	
	# Create timer for this skill
	var timer = Timer.new()
	timer.one_shot = true
	timer.wait_time = 5.0
	timer.timeout.connect(func(): _on_skill_timeout(skill_name))
	add_child(timer)
	skill_timers[skill_name] = timer
	timer.start()
	
	# Apply instant effects
	if skill_name == "ICE":
		freeze_all_enemies()

func _on_skill_timeout(skill_name: String):
	if skill_name in active_skills:
		active_skills.erase(skill_name)
	
	if skill_name in skill_timers:
		skill_timers[skill_name].queue_free()
		skill_timers.erase(skill_name)
	
	skill_deactivated.emit(skill_name)

func freeze_all_enemies():
	var enemies = get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if enemy.has_method("freeze"):
			enemy.freeze(5.0)

func get_damage_multiplier() -> float:
	var multiplier = 1.0
	
	if "POWER" in active_skills:
		multiplier *= 1.2 # 20% boost
	
	if "FLAME" in active_skills:
		multiplier *= 1.1 # 10% boost
	
	return multiplier

func has_flame_active() -> bool:
	return "FLAME" in active_skills
