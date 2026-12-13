extends SceneTree

## 探针：复现「场上看不见怪」。
## 判定标准不是「有没有敌人节点」，而是「有没有敌人节点落在战场可见区域内」——
## 敌人如果被推出画面（被击退、或者面板尺寸变化），节点还在、刷怪器也以为有人，
## 但孩子看到的是一片空白。这正好是「没有怪物」的样子。
##
## 运行：
##   Godot --headless --path . --fixed-fps 60 --script res://tests/empty_field_probe.gd

const SPEED := 20.0
const LETTER_GAP := 1.10     # 慢小孩：一个字母 1.1 秒游戏时间
const THINK_TIME := 1.40
const MAX_GAME_SECONDS := 120.0
const IDLE_EVERY := 25.0     # 每 25 秒游戏时间发呆 8 秒（小孩走神 / 低头找键）
const IDLE_LENGTH := 8.0
const EMPTY_ALERT := 2.5

var game = null
var G = null
var engine = null
var spawner = null
var middle = null
var game_time := 0.0
var next_key_at := 0.0
var target = null
var typed := ""
var think_until := 0.0
var next_idle_at := IDLE_EVERY
var idle_until := 0.0

var wall_start := 0
var empty_since := -1.0
var last_alert := -99.0
var alerts: Array = []
var last_wave := 0
var last_pause_notice := 0.0


func _process(_delta: float) -> bool:
	Engine.time_scale = SPEED
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		engine = game.get_node_or_null("TypingEngine")
		spawner = game.get_node_or_null("EnemySpawner")
		middle = game.get_node_or_null("HBoxContainer/MiddlePanel")
		G.start_game()
		Engine.time_scale = SPEED
		wall_start = Time.get_ticks_msec()
		return false

	game_time = G.elapsed_time
	if G.current_wave != last_wave:
		print("[t=%.0fs] WAVE %d (kills %d/%d hp=%d)" % [game_time, G.current_wave, G.wave_kills, G.wave_target, G.current_hp])
		last_wave = G.current_wave

	_track_empty()
	if game_time >= MAX_GAME_SECONDS or not G.is_game_active:
		_finish()
		return true
	_play()
	return false


func _field_rect() -> Rect2:
	if middle == null:
		return Rect2()
	return Rect2(Vector2.ZERO, middle.size)


## 落在可见战场里的敌人数
func _visible_enemies() -> Array:
	var out: Array = []
	var field := _field_rect()
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or bool(e.get("is_dying")) or e.is_queued_for_deletion():
			continue
		var p: Vector2 = (e as Node2D).position
		# 身体 + 头顶 HP 数字 + 脚下单词标签，大约占 100px 高
		if p.y > -10.0 and p.y < field.size.y - 20.0 and p.x >= -40.0 and p.x <= field.size.x + 40.0:
			out.append(e)
	return out


func _track_empty() -> void:
	var real_time: float = float(Time.get_ticks_msec() - wall_start) / 1000.0
	if paused and real_time - last_pause_notice > 3.0:
		last_pause_notice = real_time
		print("[real=%.0fs] !! 游戏暂停 real_time 走了 3s | upgrade_pending=%s offering=%s game_active=%s" % [
			real_time, str(G.upgrade_pending), str(_offering()), str(G.is_game_active)])
	var vis := _visible_enemies()
	if not vis.is_empty():
		if empty_since >= 0.0:
			var d: float = game_time - empty_since
			if d > 0.5:
				print("[t=%.0fs] 空场结束，持续 %.1fs" % [game_time, d])
			empty_since = -1.0
		return
	if empty_since < 0.0:
		empty_since = game_time
		return
	var dur := game_time - empty_since
	if dur > EMPTY_ALERT and (game_time - last_alert) > EMPTY_ALERT:
		last_alert = game_time
		alerts.append(game_time)
		var total := get_nodes_in_group("enemies").size()
		var info := ""
		for e in get_nodes_in_group("enemies"):
			if is_instance_valid(e):
				info += " %s@(%.0f,%.0f)" % [String(e.get("word")), (e as Node2D).position.x, (e as Node2D).position.y]
		print("[t=%.0fs] !!! 看不见怪 %.1fs | wave=%d kills=%d target=%d 敌人节点=%d[%s] | boss=%s bossbattle=%s pending=%s paused=%s active=%s | field=%s timer_run=%s wait=%.2f left=%.2f" % [
			game_time, dur, G.current_wave, G.wave_kills, G.wave_target, total, info,
			str(G.wave_boss_active), str(G.boss_battle_active), str(G.upgrade_pending), str(paused), str(G.is_game_active),
			str(_field_rect().size), str(not spawner.spawn_timer.is_stopped()), spawner.spawn_timer.wait_time, spawner.spawn_timer.time_left])


func _offering() -> bool:
	var sys = root.get_node_or_null("/root/UpgradeSystem")
	return sys != null and bool(sys.offering)


func _play() -> void:
	if game_time >= next_idle_at and game_time >= idle_until:
		idle_until = game_time + IDLE_LENGTH
		next_idle_at = game_time + IDLE_EVERY
	if game_time < idle_until:
		return
	if G.upgrade_pending:
		var sys = root.get_node_or_null("/root/UpgradeSystem")
		if sys != null and sys.offering and not sys.offers.is_empty():
			var pick := String(sys.offers[0])
			for i in range(pick.length()):
				engine.current_input = pick.substr(0, i + 1)
				engine.check_input()
			engine.current_input = ""
		return
	if game_time < next_key_at:
		return
	if target == null or not is_instance_valid(target) or bool(target.get("is_dying")):
		target = _pick_target()
		typed = ""
		think_until = game_time + THINK_TIME
	if target == null:
		return
	if game_time < think_until:
		return
	var word := String(target.get("word"))
	if typed.length() >= word.length():
		typed = ""
		return
	var idx: int = word.unicode_at(typed.length()) - 65
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_A + idx
	root.push_input(ev)
	typed += String.chr(65 + idx)
	next_key_at = game_time + LETTER_GAP


func _pick_target():
	var best = null
	for e in _visible_enemies():
		if String(e.get("word")) == "":
			continue
		if best == null or e.global_position.y > best.global_position.y:
			best = e
	return best


func _finish() -> void:
	print("===== 空场探针结果 =====")
	print("游戏时间 %.0fs 波次 %d 得分 %d 血量 %d active=%s" % [game_time, G.current_wave, G.score, G.current_hp, str(G.is_game_active)])
	print("看不见怪的时段 %d 次" % alerts.size())
	quit()
