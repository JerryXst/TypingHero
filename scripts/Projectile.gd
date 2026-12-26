extends Area2D

var target: Node2D
var damage: float
var speed: float = 600.0
var type: String = "PROJECTILE"
var splash_radius: float = 0.0
var penetration_type: String = "NONE"
var decay_rate: float = 0.0
var current_knockback_force: float = 0.0
var max_range: float = 600.0
var distance_traveled: float = 0.0
var hit_list: Array = []
var shot_model := "PISTOL"
## 多发弹道的落点横向偏移（画布像素）：让升级后的多弹道呈小扇面而不是完全重叠。
var aim_offset: Vector2 = Vector2.ZERO
## 升级后的弹体尺寸与爆炸视觉尺寸（火箭/手雷升级会变大）。
var projectile_scale: float = 1.0
var explosion_scale: float = 1.0
var has_hit: bool = false

var explosion_scene = preload("res://scenes/Explosion.tscn")

func _ready():
	$VisibleOnScreenNotifier2D.screen_exited.connect(queue_free)
	var art := Node2D.new()
	art.name = 'ProceduralWeaponArt'
	art.set_script(preload('res://scripts/StarShot.gd'))
	art.set("weapon", shot_model)
	art.scale = Vector2.ONE * projectile_scale
	add_child(art)
	if has_node("CollisionShape2D"):
		$CollisionShape2D.scale = Vector2.ONE * projectile_scale
	if has_node('Sprite2D'): $Sprite2D.visible = false
	area_entered.connect(_on_area_entered)

func _exit_tree():
	if is_instance_valid(target) and not has_hit:
		if type != "AOE" and penetration_type == "NONE" and target.has_method("register_incoming_damage"):
			target.register_incoming_damage(-int(damage))

func setup(p_target, p_data: Dictionary):
	shot_model = str(p_data.get("weapon", "PISTOL"))
	aim_offset = p_data.get("aim_offset", Vector2.ZERO)
	projectile_scale = float(p_data.get("projectile_scale", 1.0))
	explosion_scale = float(p_data.get("explosion_scale", 1.0))
	target = p_target
	damage = float(p_data.damage)
	speed = p_data.get("speed", 600.0)
	type = p_data.get("type", "PROJECTILE")
	splash_radius = p_data.get("splash_radius", 0.0)
	penetration_type = p_data.get("penetration", "NONE")
	decay_rate = p_data.get("decay_rate", 0.0)
	current_knockback_force = p_data.get("knockback", 0.0) * 100.0
	max_range = p_data.get("range", 600.0)
	if get_node_or_null('ProceduralWeaponArt'):
		$ProceduralWeaponArt.weapon = shot_model
	if p_data.has("texture"):
		$Sprite2D.texture = load("res://assets/" + p_data.texture)
		$Sprite2D.scale = Vector2(p_data.get("scale", 0.5), p_data.get("scale", 0.5))
		$Sprite2D.rotation_degrees = 0
	if is_instance_valid(target):
		look_at(_predict_target_position())
	else:
		rotation = -PI / 2

func _process(delta):
	if not Global.is_game_active:
		queue_free()
		return
	if is_instance_valid(target) and penetration_type == "NONE":
		# 普通弹与爆炸弹（火箭/手雷）都持续追踪目标，避免右下角或目标被击退后打空。
		# 穿透类子弹（狙击/手枪贯穿）保持直线弹道（penetration_type != NONE）。
		rotation = (target.global_position + aim_offset - global_position).angle()
	var step = Vector2.RIGHT.rotated(rotation) * speed * delta
	position += step
	distance_traveled += step.length()
	if distance_traveled >= max_range:
		queue_free()

func _predict_target_position() -> Vector2:
	var aim_pos = target.global_position + aim_offset
	if target.get("speed") != null:
		var enemy_speed = float(target.get("speed")) * Global.CANVAS_SCALE
		if target.get("is_frozen") == true:
			enemy_speed = 0.0
		var enemy_velocity = Vector2(0, enemy_speed)
		if speed > 0:
			var time = global_position.distance_to(aim_pos) / speed
			var predicted_pos = aim_pos + enemy_velocity * time
			time = global_position.distance_to(predicted_pos) / speed
			aim_pos = aim_pos + enemy_velocity * time
	return aim_pos

func _on_area_entered(area):
	if area.is_in_group("enemies") and area not in hit_list:
		hit_enemy(area)

func hit_enemy(enemy):
	if enemy == target:
		has_hit = true
		if type != "AOE" and penetration_type == "NONE" and target.has_method("register_incoming_damage"):
			target.register_incoming_damage(-int(damage))
	hit_list.append(enemy)
	# AOE 只由爆炸按距中心衰减结算一次；避免直击 + 同格溅射造成双重伤害。
	if enemy.has_method("take_damage") and type != "AOE":
		enemy.take_damage(int(damage))
	if splash_radius > 0:
		explode_splash(global_position)
		if type == "AOE":
			queue_free()
			return
	match penetration_type:
		"NONE":
			queue_free()
		"ALL":
			pass
		"DECAY":
			damage -= damage * decay_rate
			if damage <= 1.0:
				queue_free()

func explode_splash(center_pos: Vector2):
	if type == "AOE":
		var explosion = explosion_scene.instantiate()
		explosion.global_position = center_pos
		if "size_scale" in explosion:
			explosion.size_scale = explosion_scale
		get_tree().root.add_child(explosion)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		if enemy in hit_list and type != "AOE":
			continue
		var dist = center_pos.distance_to(enemy.global_position)
		if dist <= splash_radius:
			var falloff = max(0.0, 1.0 - dist / splash_radius)
			var splash_damage = int(damage * falloff)
			if splash_damage > 0 and enemy.has_method("take_damage"):
				enemy.take_damage(splash_damage)
				if enemy.has_method("apply_explosion_knockback"):
					enemy.apply_explosion_knockback(center_pos, maxf(0.35, falloff))
				elif enemy.has_method("apply_knockback"):
					# 兼容旧敌人节点：宁可不推，也不能用天文数字击退把怪甩到屏幕角上。
					enemy.apply_knockback(Vector2(0.0, -260.0 * Global.CANVAS_SCALE))
