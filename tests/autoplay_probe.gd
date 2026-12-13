extends SceneTree

## 探针：模拟一个「小朋友水平」的玩家自动玩一局，用来量节奏。
## 不是回归测试，是拿数据用的：每波多久、第几波开始打不过来、血怎么掉。
##
## 运行：
##   Godot --headless --path . --fixed-fps 60 --script res://tests/autoplay_probe.gd

const SPEED := 8.0            # 加速倍率（游戏时间 / 真实时间）
const LETTER_GAP := 0.42      # 每敲一个字母的间隔（约 28 WPM，小朋友水平）
const THINK_TIME := 0.55      # 看到新词到敲第一个字母的反应时间
const TYPO_RATE := 0.06       # 敲错字母的概率
const MAX_GAME_SECONDS := 900.0

var game = null
var G = null
var engine = null
var ticks := 0
var game_time := 0.0
var next_key_at := 0.0
var target = null
var typed := ""
var typo_pending := false
var think_until := 0.0

var last_wave := 0
var wave_start_time := 0.0
var wave_log: Array = []
var hp_log: Array = []
var last_hp := 100
var finished := false
var picks: Array = []
var hp_loss_events: Array = []


func _process(_delta: float) -> bool:
	Engine.time_scale = SPEED
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		engine = game.get_node_or_null("TypingEngine")
		G.start_game()
		last_wave = G.current_wave
		wave_start_time = 0.0
		last_hp = G.current_hp
		Engine.time_scale = SPEED
		return false

	game_time = G.elapsed_time
	_track()

	if game_time >= MAX_GAME_SECONDS or not G.is_game_active:
		_finish()
		return true

	_play()
	return false


func _track() -> void:
	if G.current_wave != last_wave:
		wave_log.append({"wave": last_wave, "dur": game_time - wave_start_time})
		wave_start_time = game_time
		last_wave = G.current_wave
		print("WAVE %d 结束：用时 %.1fs，剩余血量 %d，总分 %d，游戏时间 %.0fs" % [
			last_wave, game_time - wave_start_time + float(wave_log[-1].dur), G.current_hp, G.score, game_time])
	if G.current_hp != last_hp:
		if G.current_hp < last_hp:
			hp_loss_events.append({"t": game_time, "wave": G.current_wave, "from": last_hp, "to": G.current_hp})
		hp_log.append([game_time, G.current_hp])
		last_hp = G.current_hp


func _play() -> void:
	# 1) 强化卡：直接把卡上的词敲出来
	if G.upgrade_pending:
		var sys = root.get_node_or_null("/root/UpgradeSystem")
		if sys != null and sys.offering and not sys.offers.is_empty():
			var pick := String(sys.offers[0])
			picks.append(pick)
			for i in range(pick.length()):
				engine.current_input = pick.substr(0, i + 1)
				engine.check_input()
			engine.current_input = ""
		return

	if game_time < next_key_at:
		return

	# 2) 没目标就挑一个：最靠下的那只（真人也是先救急）
	if target == null or not is_instance_valid(target) or bool(target.get("is_dying")):
		target = _pick_target()
		typed = ""
		think_until = game_time + THINK_TIME
	if target == null:
		return
	if game_time < think_until:
		return

	# 3) 先修错字
	if typo_pending:
		_emit_key(-1)  # backspace
		typo_pending = false
		next_key_at = game_time + LETTER_GAP * 0.6
		return

	var word := String(target.get("word"))
	if typed.length() >= word.length():
		typed = ""
		return
	# 4) 按正确字母（偶尔手滑）
	var idx: int = word.unicode_at(typed.length()) - 65
	if randf() < TYPO_RATE:
		idx = randi() % 26
		typo_pending = true
	_emit_key(idx)
	typed += String.chr(65 + idx)
	next_key_at = game_time + LETTER_GAP


func _emit_key(idx: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	if idx < 0:
		ev.keycode = KEY_BACKSPACE
	else:
		ev.keycode = KEY_A + idx
	root.push_input(ev)


func _pick_target():
	var best = null
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or bool(e.get("is_dying")):
			continue
		if String(e.get("word")) == "":
			continue
		if best == null or e.global_position.y > best.global_position.y:
			best = e
	return best


func _finish() -> void:
	if finished:
		return
	finished = true
	print("===== 自动游玩结果 =====")
	print("存活游戏时间: %.0fs   到达波次: %d   得分: %d   剩余血量: %d" % [game_time, G.current_wave, G.score, G.current_hp])
	print("拿到强化: %s" % str(picks))
	var total := 0.0
	for w in wave_log:
		total += float(w.dur)
		print("  波 %d 耗时 %.1fs" % [int(w.wave), float(w.dur)])
	if not wave_log.is_empty():
		print("平均每波 %.1fs（共 %d 波）" % [total / float(wave_log.size()), wave_log.size()])
	print("掉血事件 %d 次：%s" % [hp_loss_events.size(), str(hp_loss_events.slice(0, 12))])
	quit()
