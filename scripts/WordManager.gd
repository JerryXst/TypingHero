extends Node

signal word_spawned(word_data, column) # column: "left" or "right"

# Dictionary of words. Key: English, Value: Chinese
# In a real game, this would be loaded from a JSON or CSV.
var skill_words = {
	"FLAME": "火焰",
	"ICE": "冰冻",
	"HEAL": "治疗",
	"SHIELD": "护盾",
	"SPEED": "加速",
	"POWER": "力量"
}

var weapon_words = {
	"PISTOL": "手枪",
	"RIFLE": "自动步枪",
	"SMG": "冲锋枪",
	"SHOTGUN": "霰弹枪",
	"SNIPER": "狙击枪",
	"LASER": "激光枪",
	"ROCKET": "火箭筒",
	"GRENADE": "手雷"
}

# Icon mappings using existing assets
# Icon mappings using existing assets
var icon_map = {
	# Skills (Reuse Projectiles/Effects with specific colors)
	"FLAME": {"path": "res://assets/icon_explosion.svg", "color": Color(1, 0.5, 0, 1)}, # Orange
	"ICE": {"path": "res://assets/icon_bullet.svg", "color": Color(0, 1, 1, 1)}, # Cyan
	"HEAL": {"path": "res://assets/icon_turret.svg", "color": Color(0, 1, 0, 1)}, # Green
	"SHIELD": {"path": "res://assets/icon_turret.svg", "color": Color(0, 0.5, 1, 1)}, # Blue
	"SPEED": {"path": "res://assets/icon_rocket.svg", "color": Color(1, 1, 0, 1)}, # Yellow
	"POWER": {"path": "res://assets/icon_grenade.svg", "color": Color(1, 0, 0, 1)}, # Red

	# Weapons
	"PISTOL": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"RIFLE": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"SMG": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"SHOTGUN": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"SNIPER": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"LASER": {"path": "res://assets/icon_bullet.svg", "color": Color(0, 1, 1, 1)}, # Cyan
	"ROCKET": {"path": "res://assets/icon_rocket.svg", "color": Color(1, 1, 1, 1)},
	"GRENADE": {"path": "res://assets/icon_grenade.svg", "color": Color(1, 1, 1, 1)},
}

var active_words_left = []
var active_words_right = []

func _ready():
	# Start spawning timers
	var timer_left = Timer.new()
	timer_left.wait_time = 3.0
	timer_left.autostart = true
	timer_left.timeout.connect(_on_spawn_left)
	add_child(timer_left)

	var timer_right = Timer.new()
	timer_right.wait_time = 4.0
	timer_right.autostart = true
	timer_right.timeout.connect(_on_spawn_right)
	add_child(timer_right)

var word_item_scene = preload("res://scenes/WordItem.tscn")

func _on_spawn_left():
	var keys = skill_words.keys()
	var random_word = keys[randi() % keys.size()]
	var word_data = {
		"text": random_word,
		"translation": skill_words[random_word],
		"type": "SKILL"
	}
	
	if icon_map.has(random_word):
		word_data["icon_path"] = icon_map[random_word].path
		word_data["icon_color"] = icon_map[random_word].color

	active_words_left.append(word_data)
	word_spawned.emit(word_data, "left")
	
	spawn_visual(word_data, "left")

func _on_spawn_right():
	var keys = weapon_words.keys()
	var random_word = keys[randi() % keys.size()]
	var word_data = {
		"text": random_word,
		"translation": weapon_words[random_word],
		"type": "WEAPON"
	}
	
	if icon_map.has(random_word):
		word_data["icon_path"] = icon_map[random_word].path
		word_data["icon_color"] = icon_map[random_word].color
		
	active_words_right.append(word_data)
	word_spawned.emit(word_data, "right")
	
	spawn_visual(word_data, "right")

func spawn_visual(data, side):
	var instance = word_item_scene.instantiate()
	instance.setup(data)
	
	var main_game = get_node("/root/MainGame")
	if side == "left":
		var container = main_game.get_node("HBoxContainer/LeftPanel")
		container.add_child(instance)
		# Random X offset or fixed? Let's keep it simple for now
		instance.position = Vector2(50 + randf() * 100, 0)
	else:
		var container = main_game.get_node("HBoxContainer/RightPanel")
		container.add_child(instance)
		instance.position = Vector2(50 + randf() * 100, 0)
	
	instance.expired.connect(_on_word_expired)

func remove_word(text: String):
	# Check left
	for i in range(active_words_left.size()):
		if active_words_left[i].text == text:
			active_words_left.remove_at(i)
			remove_visual(text)
			return "left"
	
	# Check right
	for i in range(active_words_right.size()):
		if active_words_right[i].text == text:
			active_words_right.remove_at(i)
			remove_visual(text)
			return "right"
	
	return ""

func remove_visual(text: String):
	# Inefficient search, but works for small scale
	# Ideally we map text -> instance
	var main_game = get_node("/root/MainGame")
	var left_panel = main_game.get_node("HBoxContainer/LeftPanel")
	var right_panel = main_game.get_node("HBoxContainer/RightPanel")
	
	for child in left_panel.get_children():
		if child.has_method("setup") and child.text == text:
			child.queue_free()
			return
			
	for child in right_panel.get_children():
		if child.has_method("setup") and child.text == text:
			child.queue_free()
			return

func _on_word_expired(text: String):
	remove_word(text)
	# Optional: Penalize player logic here
