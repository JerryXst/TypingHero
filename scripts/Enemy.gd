extends Area2D

var hp: int = 20
var max_hp: int = 20
var speed: float = 30.0
var damage_to_base: int = 5
var dodge_chance: float = 0.0
var score_value: int = 10
var type: String = "STANDARD"
var base_modulate: Color = Color.WHITE
var is_frozen: bool = false
var is_dying: bool = false
var freeze_timer: Timer
var knockback_velocity: Vector2 = Vector2.ZERO
var incoming_damage: int = 0

func _ready():
	add_to_group("enemies")

func register_incoming_damage(amount: int):
	incoming_damage = max(incoming_damage + amount, 0)

func setup(p_type: String):
	type = p_type
	var data = Global.GameConfig.ENEMY_TYPES.get(type, Global.GameConfig.ENEMY_TYPES["STANDARD"])
	hp = data.hp
	max_hp = hp
	speed = data.speed
	damage_to_base = data.damage
	dodge_chance = data.get("dodge_chance", 0.0)
	score_value = data.score
	if data.has("texture"):
		$Sprite2D.texture = load("res://assets/" + data.texture)
		$Sprite2D.scale = Vector2(data.scale, data.scale)
	$CollisionShape2D.scale = Vector2(data.scale, data.scale)
	_update_hp_label()

func apply_difficulty(multiplier: float):
	hp = int(ceil(hp * multiplier))
	max_hp = hp
	speed *= min(1.45, 0.85 + multiplier * 0.15)
	damage_to_base = int(ceil(damage_to_base * min(1.5, multiplier)))
	score_value = int(ceil(score_value * multiplier))
	_update_hp_label()

func _process(delta):
	if is_dying or not Global.is_game_active:
		return
	if is_frozen and knockback_velocity.length() <= 5.0:
		return
	if knockback_velocity.length() > 0:
		position += knockback_velocity * delta
		knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 500 * delta)
	position.y += speed * delta
	if type != "TANK":
		rotation += delta
	var panel := get_parent() as Control
	var panel_bottom: float = panel.size.y if panel else get_viewport_rect().size.y - 50
	if position.y > panel_bottom + 40:
		Global.take_base_damage(damage_to_base)
		queue_free()

func freeze(duration: float):
	is_frozen = true
	modulate = Color(0.5, 0.8, 1.0)
	if freeze_timer and is_instance_valid(freeze_timer):
		freeze_timer.queue_free()
	freeze_timer = Timer.new()
	freeze_timer.one_shot = true
	freeze_timer.wait_time = duration
	freeze_timer.timeout.connect(_on_freeze_timeout)
	add_child(freeze_timer)
	freeze_timer.start()

func _on_freeze_timeout():
	is_frozen = false
	modulate = base_modulate

func apply_knockback(force: Vector2):
	knockback_velocity = force

func take_damage(amount: int):
	if is_dying:
		return
	if dodge_chance > 0.0 and randf() < dodge_chance:
		show_floating_text("MISS", Color.YELLOW)
		return
	hp -= amount
	_update_hp_label()
	_flash_damage()
	if hp <= 0:
		die()

func die():
	if is_dying:
		return
	is_dying = true
	Global.add_score(score_value)
	if Global.has_flame_active():
		apply_splash_damage()
	queue_free()

func apply_splash_damage():
	var splash_radius = 100.0
	var splash_damage = 10
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy == self or not is_instance_valid(enemy):
			continue
		if global_position.distance_to(enemy.global_position) <= splash_radius and enemy.has_method("take_damage"):
			enemy.take_damage(splash_damage)

func _update_hp_label():
	if has_node("HPLabel"):
		$HPLabel.text = str(max(hp, 0))

func _flash_damage():
	var return_color = Color(0.5, 0.8, 1.0) if is_frozen else base_modulate
	var tween = create_tween()
	tween.tween_property(self, "modulate", Color(10, 10, 10), 0.05)
	tween.tween_property(self, "modulate", return_color, 0.05)

func show_floating_text(text: String, color: Color = Color.WHITE):
	var label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", 16)
	label.position = Vector2(-20, -60)
	add_child(label)
	var tween = create_tween()
	tween.tween_property(label, "position:y", label.position.y - 30, 0.5)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5)
	tween.tween_callback(label.queue_free)
