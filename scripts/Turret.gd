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
	var stats: Dictionary = Global.weapon_effective_stats(Global.current_weapon)
	var weapon_data = stats.duplicate(true)
	# 画布是设计尺寸的 CANVAS_SCALE 倍：长度类字段（子弹速度 / 射程 / 溅射 / 击退）
	# 统一在这里换成画布像素，下游（Projectile / fire_instant）直接用，不重复换算。
	for key in ["speed", "range", "splash_radius", "knockback"]:
		if weapon_data.has(key):
			weapon_data[key] = float(weapon_data[key]) * Global.CANVAS_SCALE
	weapon_data["damage"] = int(round(float(stats.damage) * Global.get_damage_multiplier()))
	weapon_data["shots"] = int(stats.get("shots", 1))
	# 射程跟着实际距离（+120 设计像素缓冲），窗口 resize 后不会打不到目标
	weapon_data["range"] = max(float(weapon_data.get("range", 450.0 * Global.CANVAS_SCALE)), global_position.distance_to(target.global_position) + 120.0 * Global.CANVAS_SCALE)
	weapon_data["weapon"] = Global.current_weapon
	_recoil()
	if stats.get("type") == "INSTANT":
		fire_instant(target, weapon_data)
	else:
		fire_projectile(target, weapon_data)
	_muzzle_flash(_muzzle_world(), target.global_position)
	GameFeel.play_weapon_fire(Global.current_weapon, false)
	var final_fire_rate = max(0.1, float(stats.fire_rate) * Global.get_fire_rate_multiplier())
	fire_timer.wait_time = 1.0 / final_fire_rate
	fire_timer.start()

func fire_projectile(target, data: Dictionary):
	if not is_instance_valid(target):
		return
	var shots: int = clampi(int(data.get("shots", 1)), 1, 5)
	var aim_point: Vector2 = target.global_position
	if str(data.get("type", "PROJECTILE")) == "AOE" or str(data.get("penetration", "NONE")) != "NONE":
		# 弹道类武器按目标移动提前量瞄准，炮管与首发弹道一致。
		var pre_muzzle := _muzzle_world()
		var enemy_speed := 0.0
		if target.get("speed") != null and target.get("is_frozen") != true:
			enemy_speed = float(target.get("speed")) * Global.CANVAS_SCALE
		var shot_speed := maxf(float(data.get("speed", 600.0)), 1.0)
		var eta := pre_muzzle.distance_to(aim_point) / shot_speed
		var predicted: Vector2 = aim_point + Vector2(0, enemy_speed) * eta
		eta = pre_muzzle.distance_to(predicted) / shot_speed
		aim_point = aim_point + Vector2(0, enemy_speed) * eta
	_aim_at(aim_point)
	var muzzle := _muzzle_world()
	var base_dir: Vector2 = (aim_point - muzzle).normalized()
	var perp := base_dir.orthogonal()
	var offsets: Array[float] = [0.0]
	if shots > 1:
		var fan_step := float(data.get("fan_step_px", 0.0))
		if fan_step <= 0.0:
			fan_step = 10.0 if shots == 2 else 14.0
		offsets.clear()
		for shot_i in range(shots):
			offsets.append((float(shot_i) - float(shots - 1) * 0.5) * fan_step)
	for shot_index in range(shots):
		var p_data: Dictionary = data.duplicate(true)
		var aim_offset: Vector2 = perp * offsets[shot_index] * Global.CANVAS_SCALE
		p_data["aim_offset"] = aim_offset
		var projectile = projectile_scene.instantiate()
		projectile.global_position = muzzle
		projectile.setup(target, p_data)
		# 所有弹道都从炮口中心出发，沿炮管方向（含小扇面）飞行。
		projectile.rotation = (aim_point + aim_offset - muzzle).angle()
		get_tree().root.add_child(projectile)
		if is_instance_valid(target) and target.has_method("register_incoming_damage"):
			if p_data.get("penetration", "NONE") == "NONE" and p_data.get("type") != "AOE":
				target.register_incoming_damage(int(p_data.damage))

func _beam_other_targets(exclude, count: int) -> Array:
	var others: Array = []
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy == exclude or bool(enemy.get("is_dying")):
			continue
		if enemy.position.y < 0 or not enemy.has_method("take_damage"):
			continue
		others.append(enemy)
	others.sort_custom(func(a, b): return _muzzle_world().distance_to(a.global_position) < _muzzle_world().distance_to(b.global_position))
	return others.slice(0, count)

func fire_instant(target, data: Dictionary):
	if not is_instance_valid(target):
		return
	_aim_at(target.global_position)
	var shots: int = clampi(int(data.get("shots", 1)), 1, 5)
	var beam_width := float(data.get("beam_width", 9.0))
	var beam_color := Color(str(data.get("beam_color", "#ff80ce")))
	var global_start := _muzzle_world()
	var base_to_target: Vector2 = target.global_position - global_start
	var base_dir: Vector2 = base_to_target.normalized() if base_to_target.length() > 0.01 else Vector2.UP.rotated(rotation)
	var extras := _beam_other_targets(target, shots - 1)
	var ray_length: float = float(data.get("range", 800.0))
	var penetration: String = String(data.get("penetration", "NONE"))
	for shot_index in range(shots):
		var direction := base_dir
		var shot_target = target
		if shot_index > 0:
			if shot_index - 1 < extras.size():
				shot_target = extras[shot_index - 1]
				direction = (shot_target.global_position - global_start).normalized()
			else:
				# 没有额外目标时用轻微扇形分开光束，数量仍然可见；穿透判定照常按射线结算。
				var spread: float = deg_to_rad(6.0) * (float(shot_index) - float(shots - 1) * 0.5)
				direction = base_dir.rotated(spread)
		var ray_end: Vector2 = global_start + direction * ray_length
		var beam_end: Vector2 = shot_target.global_position
		if penetration == "ALL":
			var farthest: float = 0.0
			var any_hit := false
			for enemy in get_tree().get_nodes_in_group("enemies"):
				if not is_instance_valid(enemy) or bool(enemy.get("is_dying")):
					continue
				var closest_pt: Vector2 = Geometry2D.get_closest_point_to_segment(enemy.global_position, global_start, ray_end)
				if enemy.global_position.distance_to(closest_pt) < 30.0 * Global.CANVAS_SCALE and enemy.has_method("take_damage"):
					enemy.take_damage(int(data.damage))
					var d: float = global_start.distance_to(closest_pt)
					if d > farthest:
						farthest = d
						any_hit = true
			beam_end = global_start + direction * (farthest if any_hit else ray_length)
		else:
			if shot_target != null and shot_target.has_method("take_damage"):
				shot_target.take_damage(int(data.damage))
			beam_end = shot_target.global_position if shot_target != null else ray_end
		_draw_beam(global_start, beam_end, beam_width, beam_color)

## 光束用全局坐标画，挂到 root 下：Turret 本身带旋转，
## 挂在它底下会把整条线再转一次，方向就偏了。
func _draw_beam(from_global: Vector2, to_global: Vector2, width: float = 9.0, color: Color = Color("ff80ce")) -> void:
	var line := Line2D.new()
	line.width = width
	line.default_color = color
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
	_muzzle_flash(global_start, target.global_position)
	_draw_typing_tracer(global_start, target.global_position)
	GameFeel.play_weapon_fire(Global.current_weapon, true)
	if target.has_method("on_typing_hit"):
		target.on_typing_hit()


func _muzzle_flash(origin: Vector2, aim: Vector2) -> void:
	var palette := {
		"PISTOL": Color("ffd36d"), "RIFLE": Color("7eeaff"),
		"SMG": Color("ffb34f"), "SHOTGUN": Color("ff774f"),
		"SNIPER": Color("d9f7ff"), "LASER": Color("ff4dff"),
		"ROCKET": Color("ff813d"), "GRENADE": Color("a4ff78"),
	}
	var tint: Color = palette.get(Global.current_weapon, Color("ffd36d"))
	var burst := Node2D.new()
	burst.global_position = origin
	burst.global_rotation = origin.direction_to(aim).angle()
	burst.z_index = 24
	get_tree().root.add_child(burst)
	var core := Polygon2D.new()
	core.polygon = PackedVector2Array([Vector2(-4,-5), Vector2(12,-2), Vector2(20,0), Vector2(12,2), Vector2(-4,5), Vector2(1,0)])
	core.color = tint.lightened(0.55)
	burst.add_child(core)
	for i in range(4):
		var spark := Polygon2D.new()
		var y := -1.0 if i < 2 else 1.0
		var reach := randf_range(13.0, 27.0)
		spark.polygon = PackedVector2Array([Vector2(2,0), Vector2(reach,-2), Vector2(reach + 4,0), Vector2(reach,2)])
		spark.rotation = randf_range(-0.58, 0.58) + y * 0.2
		spark.color = tint if i % 2 == 0 else tint.lightened(0.3)
		burst.add_child(spark)
	var tw := burst.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(burst, "scale", Vector2(1.2, 1.35), 0.075).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(burst, "modulate:a", 0.0, 0.105)
	tw.chain().tween_callback(burst.queue_free)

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
