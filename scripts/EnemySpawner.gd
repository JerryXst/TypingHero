extends Node

var enemy_scene = preload("res://scenes/Enemy.tscn")
var spawn_timer: Timer

func _ready():
	spawn_timer = Timer.new()
	spawn_timer.wait_time = 2.0
	spawn_timer.autostart = true
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	add_child(spawn_timer)
	Global.game_started.connect(_on_game_started)
	Global.game_over.connect(_on_game_over)

func _on_game_started():
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.queue_free()
	spawn_timer.wait_time = 2.0
	spawn_timer.start()

func _on_game_over():
	spawn_timer.stop()

func _on_spawn_timer_timeout():
	if not Global.is_game_active:
		return
	var enemy = enemy_scene.instantiate()
	enemy.setup(_pick_enemy_type())
	enemy.apply_difficulty(_difficulty_multiplier())
	var main_game = get_node_or_null("/root/MainGame")
	if not main_game:
		return
	var middle_panel = main_game.get_node("HBoxContainer/MiddlePanel")
	middle_panel.add_child(enemy)
	var panel_width = max(middle_panel.size.x, 80.0)
	enemy.position = Vector2(randf_range(24, panel_width - 24), -50)
	spawn_timer.wait_time = max(0.65, 2.0 - Global.elapsed_time / 160.0)

func _pick_enemy_type() -> String:
	var t = Global.elapsed_time
	var roll = randf()
	var tank_threshold = 0.88 - min(0.18, t / 900.0)
	var scout_threshold = 0.58 - min(0.10, t / 1200.0)
	if roll > tank_threshold:
		return "TANK"
	if roll > scout_threshold:
		return "SCOUT"
	return "STANDARD"

func _difficulty_multiplier() -> float:
	return 1.0 + min(0.75, Global.elapsed_time / 300.0)
