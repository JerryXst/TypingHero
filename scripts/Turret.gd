extends TextureRect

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

func _process(_delta):
	# Always try to find a target to look at
	var target = find_nearest_enemy()
	
	if target:
		# Rotate towards target
		var angle = (target.global_position - global_position).angle()
		# Add 90 degrees offset because sprite points UP (-90 deg in Godot space)
		# Or rather: sprite faces -Y. look_at points +X. To align -Y with +X we need +90 deg.
		# However, setting rotation directly:
		# We want local -Y (up) to point to target.
		# Angle to target is based on +X (Right).
		# So if target is UP (-90 deg), angle is -PI/2.
		# If we set rotation to -PI/2, local +X points to target.
		# Since our sprite's "front" is -Y (Up), we need to rotate +90 deg relative to +X.
		# So rotation = angle + PI/2.
		rotation = lerp_angle(rotation, angle + PI / 2, 10 * _delta)
		
		if can_fire:
			fire(target)
	else:
		# Reset rotation to point up
		rotation = lerp_angle(rotation, 0, 5 * _delta) # 0 is upright? No, 0 is Right.
		# Wait, if sprite is UP, and rotation 0 implies +X is Right. Sprite Up is -Y (Up).
		# So 0 rotation means Sprite points Up.
		# If we rotate by PI/2, +X points Down?
		# Let's stick to standard behavior:
		# Rotation 0: Node X Right, Y Down. Sprite drawn Up (-Y). Therefore Visual Up.
		# Target Up (-PI/2). We want Sprite (-Y) to face Target.
		# Node -Y should align with Target Vector.
		# Target Vector angle: -PI/2.
		# Node -Y angle: Rotation - PI/2.
		# So Rotation - PI/2 = TargetAngle.
		# Rotation = TargetAngle + PI/2.
		# If Target is Up (-PI/2): Rotation = 0. Correct.
		pass

func find_nearest_enemy():
	var enemies = get_tree().get_nodes_in_group("enemies")
	var nearest_enemy = null
	var min_dist = INF
	
	for enemy in enemies:
		# Check if strictly somewhat visible on screen
		# User Request: Wait until enemy is 1/3 down the screen
		var viewport_height = get_viewport_rect().size.y
		if enemy.global_position.y < (viewport_height / 3.0): continue
		
		# Skip if effectively dead
		if enemy.get("hp") - enemy.get("incoming_damage") <= 0: continue
		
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
	var final_fire_rate = fire_rate * Global.get_fire_rate_multiplier()
	fire_timer.wait_time = 1.0 / final_fire_rate
	fire_timer.start()

func fire_projectile(target, data):
	var p = projectile_scene.instantiate()
	# Spawn at top center of turret
	p.global_position = global_position + Vector2(20, -20)
	p.setup(target, data)
	get_tree().root.add_child(p)
	
	# Register incoming damage for logic
	if is_instance_valid(target) and target.has_method("register_incoming_damage"):
		if data.get("penetration", "NONE") == "NONE" and data.get("type") != "AOE":
			target.register_incoming_damage(data.damage)

func fire_instant(target, data):
	if not is_instance_valid(target): return
	
	var start_pos = Vector2(20, -20) # Local offset
	var global_start = global_position + start_pos
	var end_pos = target.global_position
	
	# Extend the beam past the target to screen edge or fixed distance
	var dir = (target.global_position - global_start).normalized()
	var ray_length = 2000.0 # Long enough to go off screen
	var ray_end = global_start + dir * ray_length
	
	# Determine penetration
	var penetration = data.get("penetration", "NONE")
	
	if penetration == "ALL":
		# Hit ALL enemies in line
		# Godot intersect_ray only returns first hit.
		# Ideally use Shapecast or intersect_shape, but simple approach:
		# Iterate all enemies and check distance to line segment.
		# Or standard: just deal damage to target if not penetrating? No, user wants penetration.
		# Simple "Raycast All" simulation
		var space_state = get_world_2d().direct_space_state
		# Actually for 2D, ray_query hits first.
		
		# Better approach: Check valid enemies close to the beam
		var enemies = get_tree().get_nodes_in_group("enemies")
		for enemy in enemies:
			# Get point on segment
			var closest_pt = Geometry2D.get_closest_point_to_segment(enemy.global_position, global_start, ray_end)
			var dist = enemy.global_position.distance_to(closest_pt)
			if dist < 30.0: # Approximate hit width
				if enemy.has_method("take_damage"):
					enemy.take_damage(data.damage)
					
	elif penetration == "NONE":
		# Standard single hit instant weapon (Sniper? No, Sniper is projectile in stats. Maybe just legacy)
		target.take_damage(data.damage)

	# Visual Beam (Laser)
	var line = Line2D.new()
	line.width = 4.0
	line.default_color = Color(0.2, 1.0, 1.0) # Cyan laser
	if Global.current_weapon == "SNIPER":
		line.default_color = Color(1.0, 1.0, 0.0)
	
	line.add_point(start_pos)
	
	# Convert ray_end (global) to local space
	var ray_end_local = ray_end - global_position
	line.add_point(ray_end_local) # Draw full beam
	add_child(line)
	
	# Fade out
	var tween = create_tween()
	tween.tween_property(line, "width", 0.0, 0.1)
	tween.tween_callback(line.queue_free)

func _on_fire_timer_timeout():
	can_fire = true

func _on_weapon_changed(_new_weapon):
	# Optional: Reset timer or play sound
	pass
