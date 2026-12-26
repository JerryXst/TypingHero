extends Node

var enemy_scene = preload("res://scenes/Enemy.tscn")
var spawn_timer: Timer

# 场上敌人上限：一次性堆太多就变成一墙红色圆点 + 一堆叠在一起的单词，
# 小朋友反而不知道该敲哪一个。难度越低上限越小。
const MAX_ALIVE_BASE := 4
const MAX_ALIVE_CAP := 8

func _ready():
	spawn_timer = Timer.new()
	spawn_timer.wait_time = 2.0
	spawn_timer.autostart = true
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	add_child(spawn_timer)
	Global.game_started.connect(_on_game_started)
	Global.game_over.connect(_on_game_over)
	WordBank.lesson_cleared.connect(_on_lesson_cleared)
	UpgradeSystem.offer_ended.connect(_schedule_refill)

func _on_lesson_cleared(_old: int, _next: int) -> void:
	_schedule_refill()

func _schedule_refill() -> void:
	if Global.is_game_active and not Global.boss_battle_active and not Global.sentence_mode:
		spawn_timer.start(0.15)

func _on_game_started():
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.queue_free()
	if Global.sentence_mode:
		spawn_timer.stop()
		return
	spawn_timer.wait_time = 2.0
	spawn_timer.start()


## 场上太干净就提前补刷：一口气清完怪不该让孩子干等定时器。
## 以前平均每波 65 秒，一半时间是站在原地等下一只怪，就是被这个拖出来的。
func _process(_delta: float) -> void:
	if not Global.is_game_active or get_tree().paused or Global.sentence_mode:
		return
	if Global.boss_battle_active or Global.wave_boss_active:
		return
	# 只按战场中看得见的敌人补刷：被击退到画面外的节点不能让玩家面对空场干等。
	if _visible_alive_count() < _alive_floor():
		# stopped() 也要重启；若计时器恰好快到点则让原来的 timeout 执行。
		if spawn_timer.is_stopped() or spawn_timer.time_left > 0.3:
			spawn_timer.start(0.15)


func _alive_floor() -> int:
	return clampi(_max_alive() - 2, 2, 5)


## 下一只怪的间隔：随时间变快，再乘上波次主题的刷怪倍率
func _next_interval() -> float:
	var base: float = maxf(0.65, 2.0 - Global.elapsed_time / 160.0)
	return maxf(0.4, base * Global.modifier_value("spawn", 1.0))

func _on_game_over():
	spawn_timer.stop()

func _has_alive_boss() -> bool:
	for other in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(other) and not bool(other.get("is_dying")) and String(other.get("type")) == "BOSS":
			return true
	return false


func _on_spawn_timer_timeout():
	if not Global.is_game_active or Global.upgrade_pending or get_tree().paused or Global.sentence_mode:
		return
	# 先把下一次的间隔排好（特殊分支会用更慢的值覆盖）；
	# 补刷走 start(0.15)，下一次 timeout 又会恢复成正常节奏
	spawn_timer.wait_time = _next_interval()
	var main_game = get_node_or_null("/root/MainGame")
	if not main_game:
		return
	var middle_panel = main_game.get_node("HBoxContainer/MiddlePanel")
	var panel_width = max(middle_panel.size.x, 80.0)
	var min_x: float = 110.0 * Global.CANVAS_SCALE
	var max_x: float = panel_width - 110.0 * Global.CANVAS_SCALE
	if max_x <= min_x:
		min_x = panel_width * 0.5
		max_x = min_x

	var on_screen: Array = []
	for other in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(other):
			on_screen.append(other.word)

	if Global.wave_boss_active and not _has_alive_boss():
		Global.wave_boss_active = false

	if not Global.wave_boss_active and Global.wave_kills >= Global.wave_target:
		Global.wave_boss_active = true
		# 每 BOSS_BATTLE_EVERY 波：波末不是普通 BOSS，而是一场全屏 BOSS 战
		var boss_battle: bool = Global.is_boss_battle_wave()
		var boss = enemy_scene.instantiate()
		boss.setup("BOSS")
		boss.apply_difficulty(_difficulty_multiplier())
		var word_count := mini(2 + int((Global.current_wave - 1) / 2), 4)
		if boss_battle:
			# 全屏 BOSS 战：一次要连续打掉 5 个词，词越长越有“打不动”的错觉
			word_count = 5
		var boss_words: Array = []
		var tier := WordBank.current_tier(Global.elapsed_time)
		for _i in range(word_count):
			var bwd := WordBank.pick_word(tier, on_screen)
			boss_words.append(bwd)
			on_screen.append(String(bwd.get("w", "")))
		middle_panel.add_child(boss)
		if boss_battle:
			boss.set_boss_challenge(boss_words)
			boss.position = Vector2(panel_width * 0.5, 300.0 * Global.CANVAS_SCALE)
			Global.start_boss_battle(boss)
			spawn_timer.wait_time = 3.2
			return
		boss.set_boss_words(boss_words)
		boss.position = Vector2(panel_width * 0.5, 104.0 * Global.CANVAS_SCALE)
		Global.boss_spawned.emit(boss)
		spawn_timer.wait_time = 2.6
		return

	if Global.boss_battle_active:
		# BOSS 战里只放零星的骚扰小怪：主战场留给大 BOSS，
		# 否则孩子一边读长词一边被小怪压到底线，挫败感太强。
		if _minion_count() >= 1:
			return
		var minion = enemy_scene.instantiate()
		minion.setup("SCOUT" if randf() < 0.5 else "STANDARD")
		minion.apply_difficulty(_difficulty_multiplier())
		var mwd := WordBank.pick_word(WordBank.current_tier(Global.elapsed_time), on_screen)
		minion.set_word_data(mwd)
		middle_panel.add_child(minion)
		minion.position = Vector2(_pick_spawn_x(min_x, max_x), 104.0 * Global.CANVAS_SCALE)
		spawn_timer.wait_time = 3.2
		return

	if Global.wave_boss_active and _alive_count() >= 3:
		return
	if _alive_count() >= _max_alive():
		_trim_crowd()
		return

	var enemy = enemy_scene.instantiate()
	enemy.setup(_pick_enemy_type())
	enemy.apply_difficulty(_difficulty_multiplier())
	var spawn_tier := WordBank.current_tier(Global.elapsed_time)
	# 蜂群波用短一点的词：怪一下子变多了，别再让孩子一次读 6 个字母
	if Global.wave_modifier == "SWARM":
		spawn_tier = maxi(1, spawn_tier - 1)
	var wd := WordBank.pick_word(spawn_tier, on_screen)
	enemy.set_word_data(wd)
	middle_panel.add_child(enemy)
	# y=104：给顶部标题 + 敌人头顶的 HP 数字留出空间，不让它们叠在一起
	enemy.position = Vector2(_pick_spawn_x(min_x, max_x), 104.0 * Global.CANVAS_SCALE)


## 挑一个离现有敌人（还没下掉上半场的）最远的落点，
## 否则同时几只敌人挤在同一列，单词标签互相叠成一团。
func _pick_spawn_x(min_x: float, max_x: float) -> float:
	const MIN_GAP := 170.0
	var occupied: Array = []
	for other in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(other):
			continue
		var node2d := other as Node2D
		if node2d == null:
			continue
		if node2d.position.y < 300.0 * Global.CANVAS_SCALE:
			occupied.append(node2d.position.x)
	if occupied.is_empty() or max_x <= min_x:
		return randf_range(min_x, max_x)
	var best_x: float = min_x
	var best_gap: float = -1.0
	for i in range(16):
		var candidate: float = randf_range(min_x, max_x)
		var nearest: float = INF
		for cx in occupied:
			nearest = minf(nearest, absf(candidate - float(cx)))
		if nearest > best_gap:
			best_gap = nearest
			best_x = candidate
		if nearest >= MIN_GAP * Global.CANVAS_SCALE:
			break
	return best_x


## 场上活着的敌人数量（正在爆炸的不算）
func _alive_count() -> int:
	var n := 0
	for other in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(other) and not bool(other.get("is_dying")):
			n += 1
	return n


## 可见战场里的存活敌人数量。出生和波次逻辑仍用完整节点计数，补刷看门只关心玩家能否看到目标。
func _visible_alive_count() -> int:
	var main_game = get_node_or_null("/root/MainGame")
	if main_game == null:
		return 0
	var panel := main_game.get_node_or_null("HBoxContainer/MiddlePanel") as Control
	if panel == null or panel.size.y <= 0.0:
		return 0
	var n := 0
	for other in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(other) or bool(other.get("is_dying")):
			continue
		var node := other as Node2D
		if node == null:
			continue
		if node.position.x >= -40.0 and node.position.x <= panel.size.x + 40.0 and node.position.y >= -80.0 and node.position.y <= panel.size.y + 40.0:
			n += 1
	return n


## BOSS 之外的小怪数量（BOSS 战里用来限制骚扰小怪）
func _minion_count() -> int:
	var n := 0
	for other in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(other) or bool(other.get("is_dying")):
			continue
		if String(other.get("type")) != "BOSS":
			n += 1
	return n


func _max_alive() -> int:
	var tier: int = WordBank.current_tier(Global.elapsed_time)
	var limit := mini(MAX_ALIVE_BASE + tier, MAX_ALIVE_CAP)
	# 窗口窄的时候战场放不下那么多目标，否则标签还是会互相压
	var field: float = _field_width()
	if field > 0.0:
		limit = mini(limit, maxi(3, int(field / 130.0)))
	return limit


## 窗口缩小后场上挤不下那么多目标：把最挤的那只悄悄收掉。
## 不能走漏怪流程，否则窗口一缩就把连击和血量算在孩子头上。
func _trim_crowd() -> void:
	if _field_width() <= 0.0:
		return
	var excess: int = _alive_count() - _max_alive()
	var guard := 0
	while excess > 0 and guard < 20:
		guard += 1
		var victim := _most_crowded_enemy()
		if victim == null:
			return
		victim.queue_free()
		excess -= 1


func _most_crowded_enemy() -> Node2D:
	var alive: Array = []
	for other in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(other) and not bool(other.get("is_dying")):
			alive.append(other as Node2D)
	if alive.size() < 2:
		return null
	var worst: Node2D = null
	var worst_gap: float = INF
	for i in range(alive.size()):
		var node := alive[i] as Node2D
		var nearest: float = INF
		for j in range(alive.size()):
			if i == j:
				continue
			var other := alive[j] as Node2D
			if absf(other.position.y - node.position.y) > 80.0 * Global.CANVAS_SCALE:
				continue
			nearest = minf(nearest, absf(other.position.x - node.position.x))
		if nearest < worst_gap:
			worst_gap = nearest
			worst = node
	return worst


func _field_width() -> float:
	var main_game = get_node_or_null("/root/MainGame")
	if main_game == null:
		return 0.0
	var mid = main_game.get_node_or_null("HBoxContainer/MiddlePanel")
	if mid == null:
		return 0.0
	return (mid as Control).size.x

func _pick_enemy_type() -> String:
	var t = Global.elapsed_time
	var roll = randf()
	if roll < 0.08:
		return "BOMB"
	if roll < 0.15:
		return "FROST"
	if roll < 0.22:
		return "HEAL"
	# 精英波：普通小怪退场，换成皮厚的 TANK（少而硬，读一个词要抵三只）
	if Global.wave_modifier == "ELITE":
		return "TANK" if roll < 0.7 else "STANDARD"
	var tank_threshold = 0.88 - min(0.18, t / 900.0)
	var scout_threshold = 0.58 - min(0.10, t / 1200.0)
	if roll > tank_threshold:
		return "TANK"
	if roll > scout_threshold:
		return "SCOUT"
	return "STANDARD"


func _difficulty_multiplier() -> float:
	return 1.0 + min(0.75, Global.elapsed_time / 300.0)
