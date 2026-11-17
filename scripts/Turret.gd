extends TextureRect

var projectile_scene = preload("res://scenes/Projectile.tscn")
var fire_timer: Timer
var can_fire: bool = true

func _ready():
	rotation = 0
	fire_timer = Timer.new()
	fire_timer.one_shot = true
	fire_timer.timeout.connect(_on_fire_timer_timeout)
	add_child(fire_timer)
	Global.weapon_changed.connect(_on_weapon_changed)
	Global.game_started.connect(_on_game_started)
	Global.game_over.connect(_on_game_over)

func _process(delta):
	if not Global.is_game_active:
		rotation = lerp_angle(rotation, 0, 5 * delta)
		return
	var target = find_nearest_enemy()
	if target:
		var target_dir = target.global_position - global_position
		rotation = lerp_angle(rotation, target_dir.angle() + PI / 2, 10 * delta)
		if can_fire:
			fire(target)
	else:
		rotation = lerp_angle(rotation, 0, 5 * delta)

func find_nearest_enemy():
	var enemies = get_tree().get_nodes_in_group("enemies")
	var nearest_enemy = null
	var min_dist = INF
	var stats = Global.weapon_stats.get(Global.current_weapon, Global.weapon_stats["PISTOL"])
	var max_range = stats.get("range", 450.0)
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.get("is_dying"):
			continue
		var viewport_height = get_viewport_rect().size.y
		if enemy.global_position.y < viewport_height / 3.0:
			continue
		if enemy.get("hp") - enemy.get("incoming_damage") <= 0:
			continue
		var dist = global_position.distance_to(enemy.global_position)
		if dist <= max_range and dist < min_dist:
			min_dist = dist
			nearest_enemy = enemy
	return nearest_enemy

func fire(target):
	if not is_instance_valid(target):
		return
	can_fire = false
	var stats = Global.weapon_stats.get(Global.current_weapon, Global.weapon_stats["PISTOL"])
	var weapon_data = stats.duplicate(true)
	weapon_data["damage"] = int(stats.damage * Global.get_damage_multiplier())
	if stats.get("type") == "INSTANT":
		fire_instant(target, weapon_data)
	else:
		fire_projectile(target, weapon_data)
	var final_fire_rate = max(0.1, stats.fire_rate * Global.get_fire_rate_multiplier())
	fire_timer.wait_time = 1.0 / final_fire_rate
	fire_timer.start()

func fire_projectile(target, data: Dictionary):
	var projectile = projectile_scene.instantiate()
	var barrel_offset = Vector2(0, -20)
	projectile.global_position = global_position + barrel_offset.rotated(rotation)
	projectile.setup(target, data)
	get_tree().root.add_child(projectile)
	if is_instance_valid(target) and target.has_method("register_incoming_damage"):
		if data.get("penetration", "NONE") == "NONE" and data.get("type") != "AOE":
			target.register_incoming_damage(int(data.damage))

func fire_instant(target, data: Dictionary):
	if not is_instance_valid(target):
		return
	var start_pos = Vector2(20, -20)
	var global_start = global_position + start_pos
	var direction = (target.global_position - global_start).normalized()
	var ray_length = data.get("range", 800.0)
	var ray_end = global_start + direction * ray_length
	var penetration = data.get("penetration", "NONE")
	if penetration == "ALL":
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy):
				continue
			var closest_pt = Geometry2D.get_closest_point_to_segment(enemy.global_position, global_start, ray_end)
			if enemy.global_position.distance_to(closest_pt) < 30.0 and enemy.has_method("take_damage"):
				enemy.take_damage(int(data.damage))
	else:
		target.take_damage(int(data.damage))
	_draw_beam(start_pos, ray_end - global_position)

func _draw_beam(start_pos: Vector2, end_pos: Vector2):
	var line = Line2D.new()
	line.width = 4.0
	line.default_color = Color(0.2, 1.0, 1.0)
	line.add_point(start_pos)
	line.add_point(end_pos)
	add_child(line)
	var tween = create_tween()
	tween.tween_property(line, "width", 0.0, 0.1)
	tween.tween_callback(line.queue_free)

func _on_fire_timer_timeout():
	can_fire = true

func _on_weapon_changed(_new_weapon):
	can_fire = true
	if fire_timer:
		fire_timer.stop()

func _on_game_started():
	can_fire = true
	if fire_timer:
		fire_timer.stop()

func _on_game_over():
	can_fire = false
	if fire_timer:
		fire_timer.stop()
