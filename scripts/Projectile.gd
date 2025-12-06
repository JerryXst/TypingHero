extends Area2D

var target: Node2D
var damage: int
var speed: float = 600.0
var type: String = "PROJECTILE"
var radius: float = 0.0

var explosion_scene = preload("res://scenes/Explosion.tscn")

func _ready():
	$VisibleOnScreenNotifier2D.screen_exited.connect(queue_free)

func setup(p_target, p_data):
	target = p_target
	damage = p_data.damage
	speed = p_data.get("speed", 600.0)
	type = p_data.get("type", "PROJECTILE")
	radius = p_data.get("radius", 0.0)
	
	# Setup texture
	if "texture" in p_data:
		$Sprite2D.texture = load("res://assets/" + p_data.texture)
		$Sprite2D.scale = Vector2(p_data.get("scale", 0.5), p_data.get("scale", 0.5))
	
	# Initial rotation
	if is_instance_valid(target):
		look_at(target.global_position)

func _process(delta):
	if is_instance_valid(target):
		# Simple Homing
		var dir = (target.global_position - global_position).normalized()
		position += dir * speed * delta
		rotation = dir.angle()
		
		# Check hit
		if global_position.distance_to(target.global_position) < 20: # Hit threshold
			hit()
	else:
		# Continue flying straight if target lost
		var velocity = Vector2.RIGHT.rotated(rotation) * speed
		position += velocity * delta

func hit():
	if type == "AOE":
		explode()
	else:
		if is_instance_valid(target) and target.has_method("take_damage"):
			target.take_damage(damage)
		queue_free()

func explode():
	# Visual
	var ex = explosion_scene.instantiate()
	ex.global_position = global_position
	get_tree().root.add_child(ex)
	
	# Damage logic
	var enemies = get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if global_position.distance_to(enemy.global_position) <= radius:
			if enemy.has_method("take_damage"):
				enemy.take_damage(damage)
				
	queue_free()
