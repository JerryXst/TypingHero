extends Node

var enemy_scene = preload("res://scenes/Enemy.tscn")
var spawn_timer: Timer

func _ready():
	spawn_timer = Timer.new()
	spawn_timer.wait_time = 2.0 # Spawn every 2 seconds
	spawn_timer.autostart = true
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	add_child(spawn_timer)

func _on_spawn_timer_timeout():
	var enemy = enemy_scene.instantiate()
	
	# Randomize Enemy Type
	# Weighted random? or pure random?
	# Let's do simple weighted: Standard 60%, Scout 25%, Tank 15%
	var roll = randf()
	var type = "STANDARD"
	if roll > 0.85:
		type = "TANK"
	elif roll > 0.60:
		type = "SCOUT"
		
	enemy.setup(type)
	
	# Find the MiddlePanel to spawn inside
	var main_game = get_node("/root/MainGame")
	var middle_panel = main_game.get_node("HBoxContainer/MiddlePanel")
	
	middle_panel.add_child(enemy)
	
	# Random X position within the panel width
	# Panel width might be dynamic, so get it from size
	var panel_width = middle_panel.size.x
	# Keep some padding
	var spawn_x = randf_range(20, panel_width - 20)
	
	enemy.position = Vector2(spawn_x, -50) # Start slightly above
