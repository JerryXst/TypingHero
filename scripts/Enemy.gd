extends Area2D

var speed: float = 30.0
var hp: int = 20
var is_frozen: bool = false
var freeze_timer: Timer

func _ready():
	add_to_group("enemies")

func _process(delta):
	# Skip movement if frozen
	if is_frozen:
		return
	
	# Move downwards
	position.y += speed * delta
	
	# Simple rotation for visual effect
	rotation += delta
	
	# Check if reached bottom (Simulating hitting the base)
	# Assuming full screen height is the battlefield travel distance
	if position.y > get_viewport_rect().size.y - 50:
		Global.take_base_damage(5) # Deal 5 damage
		queue_free()

func freeze(duration: float):
	is_frozen = true
	modulate = Color(0.5, 0.8, 1.0) # Blue tint for frozen
	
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

func take_damage(amount: int):
	hp -= amount
	$HPLabel.text = str(hp)
	
	# Visual flash?
	modulate = Color(10, 10, 10) # Flash white
	await get_tree().create_timer(0.05).timeout
	
	# Restore color (check if frozen)
	if is_frozen:
		modulate = Color(0.5, 0.8, 1.0)
	else:
		modulate = Color(1, 1, 1)
	
	if hp <= 0:
		die()

func die():
	# Check for FLAME splash damage
	if Global.has_flame_active():
		apply_splash_damage()
	
	queue_free()

func apply_splash_damage():
	var splash_radius = 100.0
	var enemies = get_tree().get_nodes_in_group("enemies")
	
	# Get current weapon damage for splash calculation
	var base_damage = Global.weapon_stats[Global.current_weapon].damage
	var splash_damage = int(base_damage * 0.1) # 10% of weapon damage
	
	for enemy in enemies:
		if enemy == self:
			continue
		
		var dist = global_position.distance_to(enemy.global_position)
		if dist <= splash_radius and enemy.has_method("take_damage"):
			enemy.take_damage(splash_damage)
