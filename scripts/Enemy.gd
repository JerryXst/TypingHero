extends Area2D

var hp: int = 20
var max_hp: int = 20
var speed: float = 30.0
var damage_to_base: int = 5
var dodge_chance: float = 0.0
var score_value: int = 10
var type: String = "STANDARD"

var is_frozen: bool = false
var is_dying: bool = false
var freeze_timer: Timer
var knockback_velocity: Vector2 = Vector2.ZERO
var incoming_damage: int = 0

func _ready():
	add_to_group("enemies")

func register_incoming_damage(amount: int):
	incoming_damage += amount
	if incoming_damage < 0: incoming_damage = 0

func setup(p_type: String):
	type = p_type
	var data = Global.GameConfig.ENEMY_TYPES.get(type, Global.GameConfig.ENEMY_TYPES["STANDARD"])
	
	hp = data.hp
	max_hp = hp
	speed = data.speed
	damage_to_base = data.damage
	dodge_chance = data.get("dodge_chance", 0.0)
	score_value = data.score
	
	# Setup sprite
	if "texture" in data:
		$Sprite2D.texture = load("res://assets/" + data.texture)
		$Sprite2D.scale = Vector2(data.scale, data.scale)
		
	# Adjust collision shape if needed (based on scale)
	$CollisionShape2D.scale = Vector2(data.scale, data.scale)
	
	# Initialize HP display
	if has_node("HPLabel"):
		$HPLabel.text = str(hp)

func _process(delta):
	# Skip movement if frozen
	if is_frozen:
		if knockback_velocity.length() > 5.0:
			pass # Allow slide
		else:
			return

	# Handle Knockback decay
	if knockback_velocity.length() > 0:
		position += knockback_velocity * delta
		knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 500 * delta)
	
	# Move downwards
	position.y += speed * delta
	
	# Simple rotation for visual effect (Standard ones only maybe?)
	if type != "TANK": # Tanks don't spin?
		rotation += delta
	
	# Check boundary
	if position.y > get_viewport_rect().size.y - 50:
		Global.take_base_damage(damage_to_base)
		queue_free()

func freeze(duration: float):
	is_frozen = true
	modulate = Color(0.5, 0.8, 1.0) # Blue tint
	
	if freeze_timer:
		freeze_timer.queue_free()
	
	freeze_timer = Timer.new()
	freeze_timer.one_shot = true
	freeze_timer.wait_time = duration
	freeze_timer.timeout.connect(_on_freeze_timeout)
	add_child(freeze_timer)
	freeze_timer.start()

func _on_freeze_timeout():
	is_frozen = false
	modulate = Color(1, 1, 1)

func apply_knockback(force: Vector2):
	knockback_velocity = force

func take_damage(amount: int):
	# Dodge Logic
	if dodge_chance > 0.0:
		if randf() < dodge_chance:
			# Dodged! Visual feedback?
			show_floating_text("MISS")
			return

	hp -= amount
	if has_node("HPLabel"):
		$HPLabel.text = str(hp)
	
	# Visual flash
	var tween = create_tween()
	tween.tween_property(self, "modulate", Color(10, 10, 10), 0.05)
	tween.tween_property(self, "modulate", Color(1, 1, 1), 0.05)
	# Note: This overwrites Freeze color. Maybe fix logic later.
	
	if hp <= 0:
		die()

func die():
	if is_dying: return
	is_dying = true
	
	Global.add_score(score_value)
	
	# Check for FLAME splash damage (Passive Skill)
	if Global.has_flame_active():
		apply_splash_damage()
	
	queue_free()

func apply_splash_damage():
	var splash_radius = 100.0
	var enemies = get_tree().get_nodes_in_group("enemies")
	
	# Flame damage on death: 20% of current weapon damage? Or fixed?
	# Let's say fixed 10 damage for flame pop.
	var splash_damage = 10
	
	for enemy in enemies:
		if enemy == self: continue
		var dist = global_position.distance_to(enemy.global_position)
		if dist <= splash_radius and enemy.has_method("take_damage"):
			# Direct damage, no recursion to avoid triggering dodge/flash spam?
			enemy.hp -= splash_damage # Direct HP mod to avoid triggering dodge/flash spam?
			if enemy.hp <= 0:
				enemy.die() # Chain reaction possible
			elif enemy.has_node("HPLabel"):
				enemy.get_node("HPLabel").text = str(enemy.hp)

func show_floating_text(text: String):
	var label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color.YELLOW)
	label.add_theme_font_size_override("font_size", 16)
	label.position = Vector2(-20, -60) # Above enemy
	add_child(label)
	
	var tween = create_tween()
	tween.tween_property(label, "position:y", label.position.y - 30, 0.5)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5)
	tween.tween_callback(label.queue_free)
