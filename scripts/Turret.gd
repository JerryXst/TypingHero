extends ColorRect

var projectile_scene = preload("res://scenes/Projectile.tscn")
var fire_timer: Timer
var can_fire: bool = true

func _ready():
	fire_timer = Timer.new()
	fire_timer.one_shot = true
	fire_timer.timeout.connect(_on_fire_timer_timeout)
	add_child(fire_timer)
	
	# Connect to weapon change signal to update fire rate immediately if needed
	Global.weapon_changed.connect(_on_weapon_changed)

func _process(delta):
	if can_fire:
		var target = find_nearest_enemy()
		if target:
			fire(target)

func find_nearest_enemy():
	var enemies = get_tree().get_nodes_in_group("enemies")
	var nearest_enemy = null
	var min_dist = INF
	
	for enemy in enemies:
		var dist = global_position.distance_to(enemy.global_position)
		if dist < min_dist:
			min_dist = dist
			nearest_enemy = enemy
			
	return nearest_enemy

func fire(target):
	can_fire = false
	
	var stats = Global.weapon_stats[Global.current_weapon]
	var fire_rate = stats.fire_rate
	var base_damage = stats.damage
	
	# Apply skill multipliers
	var final_damage = int(base_damage * Global.get_damage_multiplier())
	
	# Create data packet for projectile/effect
	var weapon_data = stats.duplicate()
	weapon_data["damage"] = final_damage
	
	if stats.get("type") == "INSTANT":
		fire_instant(target, weapon_data)
	else:
		fire_projectile(target, weapon_data)
	
	# Start cooldown
	fire_timer.wait_time = 1.0 / fire_rate
	fire_timer.start()

func fire_projectile(target, data):
	var p = projectile_scene.instantiate()
	# Spawn at top center of turret
	p.global_position = global_position + Vector2(20, -20)
	p.setup(target, data)
	get_tree().root.add_child(p)

func fire_instant(target, data):
	if not is_instance_valid(target): return
	
	# Deal damage
	target.take_damage(data.damage)
	
	# Visual Beam (Laser)
	var line = Line2D.new()
	line.width = 4.0
	line.default_color = Color(0.2, 1.0, 1.0) # Cyan laser
	if Global.current_weapon == "SNIPER":
		line.default_color = Color(1.0, 1.0, 0.0) # Yellow for sniper trail?
	
	# Points are local to Turret if added as child
	line.add_point(Vector2(20, -20))
	line.add_point(target.global_position - global_position)
	add_child(line)
	
	# Fade out
	var tween = create_tween()
	tween.tween_property(line, "width", 0.0, 0.1)
	tween.tween_callback(line.queue_free)

func _on_fire_timer_timeout():
	can_fire = true

func _on_weapon_changed(new_weapon):
	# Optional: Reset timer or play sound
	pass
