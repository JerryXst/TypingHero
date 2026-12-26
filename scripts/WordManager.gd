extends Node

signal word_spawned(word_data, column)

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

var icon_map = {
	"FLAME": {"path": "res://assets/icon_explosion.svg", "color": Color(1, 0.5, 0, 1)},
	"ICE": {"path": "res://assets/icon_bullet.svg", "color": Color(0, 1, 1, 1)},
	"HEAL": {"path": "res://assets/icon_turret.svg", "color": Color(0, 1, 0, 1)},
	"SHIELD": {"path": "res://assets/icon_turret.svg", "color": Color(0, 0.5, 1, 1)},
	"SPEED": {"path": "res://assets/icon_rocket.svg", "color": Color(1, 1, 0, 1)},
	"POWER": {"path": "res://assets/icon_grenade.svg", "color": Color(1, 0, 0, 1)},
	"PISTOL": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"RIFLE": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"SMG": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"SHOTGUN": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"SNIPER": {"path": "res://assets/icon_bullet.svg", "color": Color(1, 1, 1, 1)},
	"LASER": {"path": "res://assets/icon_bullet.svg", "color": Color(0, 1, 1, 1)},
	"ROCKET": {"path": "res://assets/icon_rocket.svg", "color": Color(1, 1, 1, 1)},
	"GRENADE": {"path": "res://assets/icon_grenade.svg", "color": Color(1, 1, 1, 1)}
}

var active_words_left: Array = []
var active_words_right: Array = []
var word_item_scene = preload("res://scenes/WordItem.tscn")
var timer_left: Timer
var timer_right: Timer
var next_word_id: int = 1

func _ready():
	timer_left = _make_spawn_timer(2.8, Callable(self, "_on_spawn_left"))
	timer_right = _make_spawn_timer(3.4, Callable(self, "_on_spawn_right"))
	Global.game_started.connect(reset_words)
	Global.game_over.connect(_on_game_over)

func _make_spawn_timer(wait_time: float, callback: Callable) -> Timer:
	var timer = Timer.new()
	timer.wait_time = wait_time
	timer.autostart = true
	timer.timeout.connect(callback)
	add_child(timer)
	return timer

func reset_words():
	active_words_left.clear()
	active_words_right.clear()
	next_word_id = 1
	for item in get_tree().get_nodes_in_group("word_items"):
		item.queue_free()
	if Global.sentence_mode:
		timer_left.stop()
		timer_right.stop()
		return
	_update_timer_speeds()

func _on_game_over():
	timer_left.stop()
	timer_right.stop()

func _on_spawn_left():
	if not _can_spawn("left"):
		_update_timer_speeds()
		return
	_spawn_word(skill_words, "SKILL", "left")
	_update_timer_speeds()

func _on_spawn_right():
	if not _can_spawn("right"):
		_update_timer_speeds()
		return
	_spawn_word(weapon_words, "WEAPON", "right")
	_update_timer_speeds()

func _can_spawn(side: String) -> bool:
	if not Global.is_game_active or Global.sentence_mode:
		return false
	var words = active_words_left if side == "left" else active_words_right
	return words.size() < _max_words_for_side(side)

func _spawn_word(source_words: Dictionary, word_type: String, side: String):
	var random_word = _pick_available_word(source_words.keys(), side)
	if random_word == "":
		return
	var word_data = {
		"id": next_word_id,
		"spawn_order": next_word_id,
		"text": random_word,
		"translation": source_words[random_word],
		"type": word_type,
		"speed": _current_word_speed()
	}
	next_word_id += 1
	if icon_map.has(random_word):
		word_data["icon_path"] = icon_map[random_word].path
		word_data["icon_color"] = icon_map[random_word].color
	if side == "left":
		active_words_left.append(word_data)
	else:
		active_words_right.append(word_data)
	word_spawned.emit(word_data, side)
	spawn_visual(word_data, side)

func _pick_available_word(keys: Array, side: String) -> String:
	var active = active_words_left if side == "left" else active_words_right
	var active_texts = {}
	for word in active:
		active_texts[word.text] = true
	var candidates = []
	for key in keys:
		if not active_texts.has(key):
			candidates.append(key)
	if candidates.is_empty():
		return ""
	return candidates[randi() % candidates.size()]

func spawn_visual(data: Dictionary, side: String):
	var instance = word_item_scene.instantiate()
	instance.setup(data)
	var main_game = get_node_or_null("/root/MainGame")
	if not main_game:
		return
	var container = main_game.get_node("HBoxContainer/LeftPanel" if side == "left" else "HBoxContainer/RightPanel")
	# Preserve the original staggered expiry without moving the card off its slot.
	var slot: int = active_words_left.size() if side == "left" else active_words_right.size()
	instance.travel = 32.0 + float(slot % 3) * 46.0
	container.add_child(instance)
	instance.expired.connect(_on_word_expired)

func remove_word_by_id(word_id: int) -> String:
	for i in range(active_words_left.size()):
		if active_words_left[i].id == word_id:
			active_words_left.remove_at(i)
			remove_visual(word_id)
			return "left"
	for i in range(active_words_right.size()):
		if active_words_right[i].id == word_id:
			active_words_right.remove_at(i)
			remove_visual(word_id)
			return "right"
	return ""

func remove_word(text: String):
	for word in active_words_left + active_words_right:
		if word.text == text:
			return remove_word_by_id(word.id)
	return ""

func remove_visual(word_id: int):
	for item in get_tree().get_nodes_in_group("word_items"):
		if item.get("word_id") == word_id:
			item.queue_free()
			return

func _on_word_expired(word_id: int):
	remove_word_by_id(word_id)

func _update_timer_speeds():
	if timer_left:
		timer_left.wait_time = max(1.2, 2.8 - Global.elapsed_time / 180.0)
		if timer_left.is_stopped() and Global.is_game_active:
			timer_left.start()
	if timer_right:
		timer_right.wait_time = max(1.5, 3.4 - Global.elapsed_time / 170.0)
		if timer_right.is_stopped() and Global.is_game_active:
			timer_right.start()

func _current_word_speed() -> float:
	return min(92.0, 42.0 + Global.elapsed_time / 8.0)

func _max_words_for_side(side: String) -> int:
	var base = 4 if side == "left" else 5
	var bonus = int(min(3.0, Global.elapsed_time / 90.0))
	return base + bonus
