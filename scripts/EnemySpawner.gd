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
	# 敌人带单词：按时间升层，屏已有单词不重发
	var on_screen: Array = []
	for other in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(other):
			on_screen.append(other.word)
	var wd := WordBank.pick_word(WordBank.current_tier(Global.elapsed_time), on_screen)
	enemy.set_word_data(wd)
	var main_game = get_node_or_null("/root/MainGame")
	if not main_game:
		return
	var middle_panel = main_game.get_node("HBoxContainer/MiddlePanel")
	middle_panel.add_child(enemy)
	var panel_width = max(middle_panel.size.x, 80.0)
	# 单词标签宽 250（±125），左右各留边距，否则会压在左上角的 HUD 文字上
	var min_x: float = 133.0
	var max_x: float = panel_width - 133.0
	if max_x <= min_x:
		min_x = panel_width * 0.5
		max_x = min_x
	# y=104：给顶部标题 + 敌人头顶的 HP 数字留出空间，不让它们叠在一起
	enemy.position = Vector2(randf_range(min_x, max_x), 104)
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
