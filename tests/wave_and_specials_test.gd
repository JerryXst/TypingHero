extends SceneTree

# 方案 A 回归测试：首字母锁定与逐字母点射、Wave 波次与多词 Boss、3 种特色功能怪（BOMB / FROST / HEAL）

var game = null
var G = null
var ticks := 0
var phase := "init"
var failures: Array[String] = []


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		if G == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		# 这个测试不测强化卡：关掉，免得清空波次时把整个测试暂停住
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		return false

	if phase == "init":
		if ticks < 5:
			return false
		_clear_enemies()
		_test_lock_and_per_letter_hit()
		_test_wave_and_boss()
		_test_special_enemies()
		phase = "done"

	if phase == "done":
		if failures.is_empty():
			print("TEST: PASS")
		else:
			for f in failures:
				print("TEST: FAIL - ", f)
		quit(0 if failures.is_empty() else 1)
		return true
	return false


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.remove_from_group("enemies")
			e.queue_free()


func _spawn_test_enemy(enemy_type: String, word_str: String, pos: Vector2):
	var middle_panel = game.get_node("HBoxContainer/MiddlePanel")
	var e = load("res://scenes/Enemy.tscn").instantiate()
	e.setup(enemy_type)
	e.set_word_data({"w": word_str, "cn": "测试", "s": "Test " + word_str + ".", "tier": 1, "e": "🧪"})
	middle_panel.add_child(e)
	e.position = pos
	return e


func _send_key(ch: String) -> void:
	var te = game.get_node("TypingEngine")
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = OS.find_keycode_from_string(ch)
	te._unhandled_input(ev)


func _test_lock_and_per_letter_hit() -> void:
	var te = game.get_node("TypingEngine")
	te.reset_input()
	var e1 = _spawn_test_enemy("STANDARD", "APPLE", Vector2(220, 180))
	var e2 = _spawn_test_enemy("STANDARD", "ANT", Vector2(420, 260))
	var hp_before: int = e2.hp

	_send_key("A")
	if G.locked_enemy != e2:
		failures.append("首字母 A 应优先锁定更靠近底部的 ANT，实际锁定=%s" % [str(G.locked_enemy)])
	if not bool(e2.get("is_locked")):
		failures.append("被锁定敌人的 is_locked 应为 true")
	if e2.hp >= hp_before:
		failures.append("逐字母点射未扣减锁定目标血量（before=%d after=%d）" % [hp_before, e2.hp])

	_send_key("N")
	_send_key("T")
	if not bool(e2.get("is_dying")):
		failures.append("打完锁定词 ANT 后敌人应被击杀")
	if G.locked_enemy != null:
		failures.append("击杀锁定目标后 Global.locked_enemy 应清空")
	print("CHECK 锁定与逐字母点射 PASS")
	_clear_enemies()


func _test_wave_and_boss() -> void:
	G.start_game()
	var spawner = game.get_node("EnemySpawner")
	for _i in range(G.wave_target):
		G.register_enemy_killed(false)
	if G.wave_kills != G.wave_target:
		failures.append("击杀计数未达到 wave_target（%d/%d）" % [G.wave_kills, G.wave_target])
		return

	spawner._on_spawn_timer_timeout()
	var boss = null
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e) and String(e.get("type")) == "BOSS":
			boss = e
			break
	if boss == null:
		failures.append("达到 wave_target 后未生成 BOSS")
		return
	if boss.boss_words.size() < 2:
		failures.append("BOSS 词数应 >= 2，实际=%d" % boss.boss_words.size())
		return

	var total_words: int = boss.boss_words.size()
	boss.typed_kill()
	if bool(boss.get("is_dying")):
		failures.append("BOSS 打完第 1 个词就死了，未进入多词阶段")
	if boss.boss_word_index != 1:
		failures.append("BOSS 打完第 1 个词后 boss_word_index 应为 1，实际=%d" % boss.boss_word_index)

	for _k in range(1, total_words):
		boss.typed_kill()
	if not bool(boss.get("is_dying")):
		failures.append("BOSS 打完所有词后应被击杀")
	if G.current_wave != 2:
		failures.append("击败第 1 波 BOSS 后应进入第 2 波，实际=%d" % G.current_wave)
	if G.wave_kills != 0:
		failures.append("进入第 2 波后 wave_kills 应归零，实际=%d" % G.wave_kills)
	print("CHECK Wave 波次与多词 BOSS PASS（words=%d -> wave=%d）" % [total_words, G.current_wave])
	_clear_enemies()


func _test_special_enemies() -> void:
	var victim = _spawn_test_enemy("TANK", "ROCK", Vector2(260, 220))
	var victim_hp0: int = victim.hp
	var bomb = _spawn_test_enemy("BOMB", "BOOM", Vector2(200, 220))
	bomb.typed_kill()
	if victim.hp >= victim_hp0:
		failures.append("BOMB 击杀后未对周围敌人造成爆炸伤害（%d -> %d）" % [victim_hp0, victim.hp])

	var frost = _spawn_test_enemy("FROST", "ICE", Vector2(360, 220))
	frost.typed_kill()
	if not bool(victim.get("is_frozen")):
		failures.append("FROST 击杀后未冻结场上其他敌人")

	G.current_hp = 50
	var heal_e = _spawn_test_enemy("HEAL", "CARE", Vector2(460, 220))
	heal_e.typed_kill()
	if G.current_hp <= 50:
		failures.append("HEAL 击杀后未回复基地血量（hp=%d）" % G.current_hp)

	print("CHECK 3 种特色功能怪（BOMB/FROST/HEAL）PASS（hp=50->%d）" % G.current_hp)
	_clear_enemies()
