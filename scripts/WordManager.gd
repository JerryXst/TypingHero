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
