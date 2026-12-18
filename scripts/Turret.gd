extends TextureRect

var projectile_scene = preload("res://scenes/Projectile.tscn")
var fire_timer: Timer
var can_fire: bool = true

func _ready():
	rotation = 0
	texture = null
	var frame := Sprite2D.new()
	frame.name = "HeroFrame"
	frame.texture = load("res://assets/dock/hero.svg")
	frame.centered = true
	frame.scale = Vector2.ONE * 0.46
	frame.position = pivot_offset
	add_child(frame)
	move_child(frame,0)
	fire_timer = Timer.new()
	fire_timer.one_shot = true
	fire_timer.timeout.connect(_on_fire_timer_timeout)
	add_child(fire_timer)
	Global.weapon_changed.connect(_on_weapon_changed)
	Global.game_started.connect(_on_game_started)
	Global.game_over.connect(_on_game_over)
	Global.typing_target_hit.connect(_on_typing_target_hit)

var _live_line: Line2D
var _kick: Tween

func _pivot_world() -> Vector2:
	return get_global_transform() * pivot_offset

func _muzzle_world() -> Vector2:
	# hero.svg: the gold lip begins at (60, 5) in the 120-unit viewBox.
	var frame: Sprite2D = $HeroFrame
	var rect := frame.get_rect()
	return frame.to_global(rect.position + rect.size * Vector2(0.5, 5.0 / 120.0))

func _aim_at(point: Vector2):
	var local := get_parent().get_global_transform().affine_inverse() as Transform2D
	var direction := local * point - (position + pivot_offset)
	if not direction.is_zero_approx():
		rotation = direction.angle() + PI / 2

func _process(delta):
	if is_instance_valid(_live_line) and _live_line.width > 0 and not can_fire:
		return
	if not Global.is_game_active:
		rotation = lerp_angle(rotation, 0, 5 * delta)
		return
	var target = find_nearest_enemy()
	if target:
		var target_dir = target.global_position - _pivot_world()
		if not is_instance_valid(_live_line) or _live_line.width <= 0:
			rotation = lerp_angle(rotation, target_dir.angle() + PI / 2, 10 * delta)
		if can_fire:
			fire(target)
	elif not is_instance_valid(_live_line) or _live_line.width <= 0:
		rotation = lerp_angle(rotation, 0, 5 * delta)

func find_nearest_enemy():
	var locked = Global.locked_enemy
	if is_instance_valid(locked) and not bool(locked.get("is_dying")) and locked.position.y >= 0:
		return locked
	var nearest_enemy = null
	var min_dist = INF
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy.get("is_dying"):
			continue
		if enemy.position.y < 0:
			continue
		if enemy.get("hp") - enemy.get("incoming_damage") <= 0:
			continue
		var dist = global_position.distance_to(enemy.global_position)
		if dist < min_dist:
			min_dist = dist
			nearest_enemy = enemy
	return nearest_enemy

func fire(target):
	if not is_instance_valid(target):
		return
	can_fire = false
	var stats = Global.weapon_stats.get(Global.current_weapon, Global.weapon_stats["PISTOL"])
	var weapon_data = stats.duplicate(true)
	# 画布是设计尺寸的 CANVAS_SCALE 倍：长度类字段（子弹速度 / 射程 / 溅射 / 击退）
	# 统一在这里换成画布像素，下游（Projectile / fire_instant）直接用，不重复换算。
	for key in ["speed", "range", "splash_radius", "knockback"]:
		if weapon_data.has(key):
			weapon_data[key] = float(weapon_data[key]) * Global.CANVAS_SCALE
	weapon_data["damage"] = int(stats.damage * Global.get_damage_multiplier())
	# 射程跟着实际距离（+120 设计像素缓冲），窗口 resize 后不会打不到目标
	weapon_data["range"] = max(float(weapon_data.get("range", 450.0 * Global.CANVAS_SCALE)), global_position.distance_to(target.global_position) + 120.0 * Global.CANVAS_SCALE)
	weapon_data["weapon"] = Global.current_weapon
	_recoil()
	if stats.get("type") == "INSTANT":
		fire_instant(target, weapon_data)
	else:
		fire_projectile(target, weapon_data)
	GameFeel.play_weapon_fire(Global.current_weapon, false)
	var final_fire_rate = max(0.1, stats.fire_rate * Global.get_fire_rate_multiplier())
	fire_timer.wait_time = 1.0 / final_fire_rate
	fire_timer.start()

func fire_projectile(target, data: Dictionary):
	var projectile = projectile_scene.instantiate()
	_aim_at(target.global_position)
	projectile.global_position = _muzzle_world()
	projectile.setup(target, data)
	# Ballistic shots lead moving targets. Align the barrel before launch.
	if projectile.type == "AOE" or projectile.penetration_type != "NONE":
		_aim_at(projectile._predict_target_position())
		projectile.global_position = _muzzle_world()
	projectile.rotation = $HeroFrame.global_transform.x.angle() - PI / 2
	get_tree().root.add_child(projectile)
	if is_instance_valid(target) and target.has_method("register_incoming_damage"):
		if data.get("penetration", "NONE") == "NONE" and data.get("type") != "AOE":
			target.register_incoming_damage(int(data.damage))

func fire_instant(target, data: Dictionary):
	if not is_instance_valid(target):
		return
	_aim_at(target.global_position)
	var global_start := _muzzle_world()
	var to_target: Vector2 = target.global_position - global_start
	var direction: Vector2 = to_target.normalized() if to_target.length() > 0.01 else Vector2.UP.rotated(rotation)
	var ray_length: float = float(data.get("range", 800.0))
	var ray_end: Vector2 = global_start + direction * ray_length
	var penetration: String = String(data.get("penetration", "NONE"))
	var beam_end: Vector2 = target.global_position
	if penetration == "ALL":
		var farthest: float = 0.0
		var any_hit := false
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy):
				continue
			var closest_pt: Vector2 = Geometry2D.get_closest_point_to_segment(enemy.global_position, global_start, ray_end)
			if enemy.global_position.distance_to(closest_pt) < 30.0 * Global.CANVAS_SCALE and enemy.has_method("take_damage"):
				enemy.take_damage(int(data.damage))
				var d: float = global_start.distance_to(closest_pt)
				if d > farthest:
					farthest = d
					any_hit = true
		# 穿透光束只画到最后一个被击中的敌人，不跑到屏幕外
		beam_end = global_start + direction * (farthest if any_hit else ray_length)
	else:
		target.take_damage(int(data.damage))
		beam_end = target.global_position
	_draw_beam(global_start, beam_end)

## 光束用全局坐标画，挂到 root 下：Turret 本身带旋转，
## 挂在它底下会把整条线再转一次，方向就偏了。
func _draw_beam(from_global: Vector2, to_global: Vector2) -> void:
	var line := Line2D.new()
	line.width = 9.0
	line.default_color = Color("ff80ce")
	line.z_index = 10
	line.add_point(from_global)
	line.add_point(to_global)
	get_tree().root.add_child(line)
	line.global_position = Vector2.ZERO
	_live_line = line
	var tween := line.create_tween()
	tween.tween_property(line, "width", 0.0, 0.12)
	tween.tween_property(line, "modulate:a", 0.0, 0.12)
	tween.tween_callback(line.queue_free)

func _recoil():
	if is_instance_valid(_live_line):
		_live_line.hide()
		_live_line = null
	if _kick: _kick.kill()
	_kick = create_tween()
	_kick.tween_method(_set_kick, 0.0, 6.0, 0.035)
	_kick.tween_method(_set_kick, 6.0, 0.0, 0.085)

func _set_kick(amount: float):
	$HeroFrame.position.y = pivot_offset.y + amount
	if is_instance_valid(_live_line):
		_live_line.set_point_position(0, _muzzle_world())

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

## 逐字母点射：玩家每敲对一个字母，炮塔立刻朝锁定目标打出一道亮线并轻推目标
func _on_typing_target_hit(target) -> void:
	if not Global.is_game_active or not is_instance_valid(target) or bool(target.get("is_dying")):
		return
	_aim_at(target.global_position)
	var global_start := _muzzle_world()
	_recoil()
	_draw_typing_tracer(global_start, target.global_position)
	GameFeel.play_weapon_fire(Global.current_weapon, true)
	if target.has_method("on_typing_hit"):
		target.on_typing_hit()

func _draw_typing_tracer(from_global: Vector2, to_global: Vector2) -> void:
	var line := Line2D.new()
	line.width = 3.5
	line.default_color = Color(1.0, 0.9, 0.35, 0.95)
	line.z_index = 10
	line.add_point(from_global)
	line.add_point(to_global)
	get_tree().root.add_child(line)
	line.global_position = Vector2.ZERO
	_live_line = line
	var tween := line.create_tween()
	tween.tween_property(line, "width", 0.0, 0.09)
	tween.parallel().tween_property(line, "modulate:a", 0.0, 0.09)
	tween.tween_callback(line.queue_free)
