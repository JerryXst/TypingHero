extends SceneTree

## Typing assist regression checks: typo recovery across all word entry points.

var game = null
var G = null
var US = null
var WM = null
var TE = null
var failures: Array[String] = []
var last_hint: Array = []
var ticks := 0


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		US = root.get_node_or_null("/root/UpgradeSystem")
		if G == null or US == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		TE = game.get_node("TypingEngine")
		WM = game.get_node("WordManager")
		G.typing_hint_updated.connect(_on_typing_hint_updated)
		return false
	if ticks < 8:
		return false
	_run_checks()
	if failures.is_empty():
		print("TEST: PASS")
	else:
		for failure in failures:
			print("TEST: FAIL - ", failure)
	quit(0 if failures.is_empty() else 1)
	return true


func _run_checks() -> void:
	US.enabled = false
	game.get_node("EnemySpawner").spawn_timer.stop()
	WM.timer_left.stop()
	WM.timer_right.stop()
	_clear_enemies()
	_clear_active_words()
	_test_unmatched_first_key()
	_test_enemy_prefix_recovery()
	_test_four_letter_enemy_requires_four_keys()
	_test_backspace_and_unlock()
	_test_ambiguous_next_letters()
	_test_side_word_recovery()
	_test_weapon_word_recovery()
	_test_upgrade_recovery()
	_test_removed_target_clears_prefix()


func _on_typing_hint_updated(expected_letters: Array) -> void:
	last_hint = expected_letters.duplicate()


func _send_key(letter: String) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = OS.find_keycode_from_string(letter)
	TE._unhandled_input(event)


func _send_backspace() -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_BACKSPACE
	TE._unhandled_input(event)


func _spawn_enemy(word: String):
	var enemy = load("res://scenes/Enemy.tscn").instantiate()
	enemy.setup("STANDARD")
	enemy.set_word_data({"w": word, "cn": "测试", "s": "Test " + word + ".", "tier": 1, "e": "🧪"})
	game.get_node("HBoxContainer/MiddlePanel").add_child(enemy)
	enemy.position = Vector2(220, 180)
	return enemy


func _clear_enemies() -> void:
	for enemy in get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			enemy.remove_from_group("enemies")
			enemy.queue_free()
	TE.reset_input()


func _clear_active_words() -> void:
	WM.active_words_left.clear()
	WM.active_words_right.clear()
	for item in get_nodes_in_group("word_items"):
		if is_instance_valid(item):
			item.remove_from_group("word_items")
			item.queue_free()


func _test_unmatched_first_key() -> void:
	G.word_combo = 2
	TE.reset_input()
	last_hint.clear()
	_send_key("Q")
	if TE.current_input != "":
		_fail("unmatched first key was added to the input")
	if G.word_combo != 2:
		_fail("unmatched first key changed the combo")
	if not last_hint.is_empty():
		_fail("unmatched first key showed a misleading next-letter hint")


func _test_enemy_prefix_recovery() -> void:
	_clear_enemies()
	_clear_active_words()
	G.word_combo = 2
	var enemy = _spawn_enemy("CAT")
	_send_key("C")
	_send_key("A")
	last_hint.clear()
	_send_key("X")
	if TE.current_input != "CA":
		_fail("enemy typo cleared or changed the correct prefix: %s" % TE.current_input)
	if G.locked_enemy != enemy:
		_fail("enemy typo released the locked target")
	if bool(enemy.get("is_dying")):
		_fail("enemy was killed by a typo")
	if G.word_combo != 2:
		_fail("enemy typo changed the combo")
	if last_hint != ["T"]:
		_fail("enemy typo hint should be T, got %s" % str(last_hint))
	if not String(game.input_label.text).contains("NEXT: T"):
		_fail("HUD did not show the next expected letter")
	_send_key("T")
	if not bool(enemy.get("is_dying")):
		_fail("corrected enemy prefix did not finish the word")
	if TE.current_input != "":
		_fail("enemy completion did not clear the input")


func _test_four_letter_enemy_requires_four_keys() -> void:
	_clear_enemies()
	_clear_active_words()
	TE.reset_input()
	var enemy = _spawn_enemy("FAST")
	_send_key("F")
	_send_key("A")
	_send_key("S")
	if bool(enemy.get("is_dying")):
		_fail("four-letter enemy died after only three letters")
	if TE.current_input != "FAS":
		_fail("four-letter enemy should retain FAS before the final letter")
	_send_key("T")
	if not bool(enemy.get("is_dying")):
		_fail("four-letter enemy did not die after the fourth letter")
	TE.reset_input()


func _test_backspace_and_unlock() -> void:
	_clear_enemies()
	var enemy = _spawn_enemy("DOG")
	_send_key("D")
	_send_key("O")
	_send_backspace()
	if TE.current_input != "D" or G.locked_enemy != enemy:
		_fail("Backspace should remove one character and keep the target locked")
	if not _backspace_sfx_is_active():
		_fail("Backspace did not play its typing sound")
	_send_backspace()
	if TE.current_input != "" or G.locked_enemy != null:
		_fail("Backspace to empty should release the target")
	_clear_enemies()


func _backspace_sfx_is_active() -> bool:
	var mixer = root.get_node_or_null("/root/GameFeel/AudioMixer")
	if mixer == null:
		return false
	var variants: Array = mixer.stream_variants.get("backspace", [])
	for player in mixer.players:
		if player.playing and variants.has(player.stream):
			return true
	return false


func _test_side_word_recovery() -> void:
	_clear_enemies()
	_clear_active_words()
	WM.active_words_left.append({"id": 9001, "spawn_order": 9001, "text": "FLAME", "type": "SKILL"})
	TE.reset_input()
	_send_key("F")
	_send_key("L")
	_send_key("A")
	last_hint.clear()
	_send_key("X")
	if TE.current_input != "FLA":
		_fail("skill typo cleared the correct prefix")
	if last_hint != ["M"]:
		_fail("skill typo hint should be M, got %s" % str(last_hint))
	_send_key("M")
	_send_key("E")
	if not G.has_skill("FLAME"):
		_fail("corrected skill word did not activate")
	if TE.current_input != "":
		_fail("skill activation did not clear the input")
	_clear_active_words()


func _test_ambiguous_next_letters() -> void:
	_clear_enemies()
	_clear_active_words()
	WM.active_words_left.append({"id": 9002, "spawn_order": 9002, "text": "FAST", "type": "SKILL"})
	WM.active_words_right.append({"id": 9003, "spawn_order": 9003, "text": "FLAME", "type": "SKILL"})
	TE.reset_input()
	_send_key("F")
	last_hint.clear()
	_send_key("X")
	if last_hint != ["A", "L"]:
		_fail("ambiguous prefix should show A/L, got %s" % str(last_hint))
	if TE.current_input != "F":
		_fail("ambiguous-prefix typo cleared the valid prefix")
	_clear_active_words()
	TE.reset_input()


func _test_weapon_word_recovery() -> void:
	_clear_enemies()
	_clear_active_words()
	WM.active_words_right.append({"id": 9004, "spawn_order": 9004, "text": "SHOTGUN", "type": "WEAPON"})
	TE.reset_input()
	_send_key("S")
	_send_key("H")
	_send_key("O")
	last_hint.clear()
	_send_key("X")
	if TE.current_input != "SHO" or last_hint != ["T"]:
		_fail("weapon typo should keep SHO and hint T")
	_send_key("T")
	_send_key("G")
	_send_key("U")
	_send_key("N")
	if G.current_weapon != "SHOTGUN":
		_fail("corrected weapon word did not select SHOTGUN")
	_clear_active_words()


func _test_upgrade_recovery() -> void:
	TE.reset_input()
	US.offers = ["FAST", "POWER", "ZAP"]
	US.offering = true
	G.upgrade_pending = true
	paused = true
	_send_key("F")
	_send_key("A")
	last_hint.clear()
	_send_key("X")
	if TE.current_input != "FA":
		_fail("upgrade typo cleared the correct prefix")
	if last_hint != ["S"]:
		_fail("upgrade typo hint should be S, got %s" % str(last_hint))
	_send_key("S")
	_send_key("T")
	if not G.has_upgrade("FAST"):
		_fail("corrected upgrade word did not select FAST")
	if US.offering or G.upgrade_pending or paused:
		_fail("choosing an upgrade did not resume the game")
	if TE.current_input != "":
		_fail("upgrade selection did not clear the input")


func _test_removed_target_clears_prefix() -> void:
	_clear_enemies()
	G.current_wave = 1
	G.wave_kills = 0
	G.wave_target = 100
	G.wave_boss_active = false
	var enemy = _spawn_enemy("BIRD")
	_send_key("B")
	if G.locked_enemy != enemy:
		_fail("test setup did not lock the target")
	enemy.die()
	TE._process(0.0)
	if TE.current_input != "" or G.locked_enemy != null:
		_fail("target removal left a stale input prefix")
	_clear_enemies()


func _fail(message: String) -> void:
	failures.append(message)
