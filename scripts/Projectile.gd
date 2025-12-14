extends Area2D

var target: Node2D
var damage: float # Changed to float for decay calculations
var speed: float = 600.0
var type: String = "PROJECTILE" # PROJECTILE, AOE, INSTANT (though INSTANT is handled by Turret usually)
var splash_radius: float = 0.0
var penetration_type: String = "NONE" # NONE, ALL, DECAY
var decay_rate: float = 0.0
var current_knockback_force: float = 0.0 # From Config
var hit_list: Array = [] # Track enemies hit to avoid multi-hitting same enemy
var has_hit: bool = false # Track if projectile has hit its primary target

var explosion_scene = preload("res://scenes/Explosion.tscn")

func _ready():
	$VisibleOnScreenNotifier2D.screen_exited.connect(queue_free)
	area_entered.connect(_on_area_entered)

func _exit_tree():
	# Only revert incoming damage if this projectile actually registered it
	if is_instance_valid(target) and not has_hit:
		if type != "AOE" and penetration_type == "NONE":
			if target.has_method("register_incoming_damage"):
				target.register_incoming_damage(-int(damage))

func setup(p_target, p_data):
	target = p_target
	damage = float(p_data.damage)
	speed = p_data.get("speed", 600.0)
	type = p_data.get("type", "PROJECTILE")
	splash_radius = p_data.get("splash_radius", 0.0)
	penetration_type = p_data.get("penetration", "NONE")
	decay_rate = p_data.get("decay_rate", 0.0)
	current_knockback_force = p_data.get("knockback", 0.0) * 100.0 # Convert obscure config unit to pixel impulse (e.g. 5.0 -> 500)
	
	# Setup texture
	if "texture" in p_data:
		$Sprite2D.texture = load("res://assets/" + p_data.texture)
		$Sprite2D.scale = Vector2(p_data.get("scale", 0.5), p_data.get("scale", 0.5))
		$Sprite2D.rotation_degrees = 0 # Assume texture points Right
	
	# Initial rotation with Predictive Aiming
	if is_instance_valid(target):
		var aim_pos = target.global_position
		
		# Allow prediction only if target has velocity properties
		# In this game, enemies move strictly DOWN (Vector2(0, 1) * speed)
		if "speed" in target:
			var enemy_speed = target.speed
			# If frozen, velocity is effectively zero
			if "is_frozen" in target and target.is_frozen:
				enemy_speed = 0.0
			
			var enemy_velocity = Vector2(0, enemy_speed)
			
			# 1st Pass Estimate
			var dist = global_position.distance_to(aim_pos)
			if speed > 0:
				var time = dist / speed
				var predicted_pos = aim_pos + enemy_velocity * time
				
				# 2nd Pass Refinement (Recalculate distance to predicted spot)
				dist = global_position.distance_to(predicted_pos)
				time = dist / speed
				aim_pos = aim_pos + enemy_velocity * time
		
		look_at(aim_pos)
	else:
		# Fallback if target invalid immediately
		rotation = 0

func _process(delta):
	# Move forward based on current rotation
	# If we have a valid target, we might home in, but "bullet hitting anything on path" implies
	# we physically move and collide. Homing fits well here for "aiming", 
	# but actual collision is handled by area_entered.
	if is_instance_valid(target) and type != "AOE" and penetration_type == "NONE":
		# Only homing if it's a simple bullet aiming for a specific guy?
		# Actually user requirement: "Path collision". 
		# If we home too aggressively we might miss path enemies.
		# Let's keep homing for basic look, but collision is authoritative.
		var dir = (target.global_position - global_position).normalized()
		# Smooth turn or instant? Simple homing for now
		rotation = dir.angle()
	
	var velocity = Vector2.RIGHT.rotated(rotation) * speed
	position += velocity * delta

func _on_area_entered(area):
	if area.is_in_group("enemies") and area not in hit_list:
		hit_enemy(area)

func hit_enemy(enemy):
	# Mark as hit to prevent damage reversion in _exit_tree
	if enemy == target:
		has_hit = true
		# Decrement incoming damage as it has arrived
		if type != "AOE" and penetration_type == "NONE":
			if target.has_method("register_incoming_damage"):
				target.register_incoming_damage(-int(damage))
	
	hit_list.append(enemy) # Don't hit twice
	
	# Deal Primary Damage
	if enemy.has_method("take_damage"):
		enemy.take_damage(damage)
	
	# Splash Damage (AOE) logic
	if splash_radius > 0:
		explode_splash(global_position)
		if type == "AOE": # Grenades/Rockets explode on contact and die
			queue_free()
			return

	# Penetration Logic
	match penetration_type:
		"NONE":
			queue_free() # Consumed on impact
		"ALL":
			pass # Continue flying (Laser)
		"DECAY":
			# Decay Logic: Damage reduces by decay_rate (e.g. 0.4 = 40%)
			damage -= damage * decay_rate
			if damage <= 0:
				queue_free()
				
	# Visual effect for hit (small spark?)
	# (Optional, can add later)

func explode_splash(center_pos):
	if type == "AOE":
		# Visual Explosion only for AOE types (Grenade/Rocket)
		var ex = explosion_scene.instantiate()
		ex.global_position = center_pos
		get_tree().root.add_child(ex)
	
	# Splash Damage Calculation
	var all_enemies = get_tree().get_nodes_in_group("enemies")
	for enemy in all_enemies:
		if enemy in hit_list and type != "AOE": continue # Don't double damage the direct target unless it's an explosion
		
		var dist = center_pos.distance_to(enemy.global_position)
		if dist <= splash_radius:
			if enemy in hit_list and type == "AOE":
				pass
			else:
				# Calculate dampening
				var falloff = 1.0 - (dist / splash_radius)
				if falloff < 0: falloff = 0
				var splash_dmg = int(damage * falloff)
				
				if splash_dmg > 0 and enemy.has_method("take_damage"):
					enemy.take_damage(splash_dmg)
					
					# Knockback Logic
					if enemy.has_method("apply_knockback"):
						var dir = (enemy.global_position - center_pos).normalized()
						var base_knockback = current_knockback_force
						
						# Decay based on distance
						var distance_yards = dist / 20.0
						var reduction = pow(0.7, distance_yards)
						
						var final_force = base_knockback * reduction
						if final_force > 10.0:
							enemy.apply_knockback(dir * final_force)
