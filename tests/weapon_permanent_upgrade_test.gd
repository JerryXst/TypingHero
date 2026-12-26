extends SceneTree

# 武器永久升级回归：
# 右侧武器词第一次输入解锁 Lv1，重复输入升到 Lv2/Lv3；不再倒计时回退。
# 升级必须靠装备武器击破敌人攒熟练度；不同武器升级效果各不相同，重新开局才复位。
var game = null
var G = null
var US = null
var WM = null
var TE = null
var turret = null
var failures: Array[String] = []
var ticks := 0
var events: Array = []


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		US = root.get_node_or_null("/root/UpgradeSystem")
		if G == null or US == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		G.set_fill_blank_mode(false)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		TE = game.get_node("TypingEngine")
		WM = game.get_node("WordManager")
		turret = game.get_node("HBoxContainer/MiddlePanel/Turret")
		G.weapon_upgraded.connect(_on_weapon_upgraded)
		return false
	if ticks < 8:
		return false
	US.enabled = false
	game.get_node("EnemySpawner").process_mode = Node.PROCESS_MODE_DISABLED
	WM.process_mode = Node.PROCESS_MODE_DISABLED
	game.menu_overlay.hide()
	G.is_game_active = true
	_test_defaults_and_ui()
	_test_acquire_and_upgrade()
	_test_multishot_and_damage()
	_test_reset()
	if failures.is_empty():
		print("WEAPON_UPGRADE: PASS")
	else:
		for f in failures:
			print("WEAPON_UPGRADE: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
	return true


func _on_weapon_upgraded(name: String, level: int) -> void:
	events.append([name, level])


func _test_defaults_and_ui() -> void:
	if G.current_weapon != "PISTOL" or G.weapon_level("PISTOL") != 1:
		_fail("开局应为永久手枪 Lv1")
	if G.weapon_shots("PISTOL") != 1 or not is_equal_approx(G.weapon_damage_multiplier("PISTOL"), 1.0):
		_fail("Lv1 手枪应为单发、1.0× 威力")
	if G.is_weapon_owned("SHOTGUN") or G.weapon_level("SHOTGUN") != 0:
		_fail("未输入的武器不应默认拥有")
	var header: Label = game.right_panel.get_node("Label")
	if not header.text.contains("解锁") or not header.text.contains("切换"):
		_fail("右侧栏标题未说明解锁/切换：" + header.text)
	game._update_weapon_timer_bar()
	if game.weapon_timer_bar.visible:
		_fail("永久武器系统不应显示限时进度条")
	if not G.weapon_timer.is_stopped():
		_fail("武器倒计时器不应启动")


func _test_acquire_and_upgrade() -> void:
	events.clear()
	_clear_active_words()
	_clear_enemies()
	# 1) 右侧武器词只解锁/切换，重复输入不再直接升级
	_type_weapon_word("SHOTGUN")
	if G.current_weapon != "SHOTGUN" or G.weapon_level("SHOTGUN") != 1:
		_fail("首次输入 SHOTGUN 应解锁永久 Lv1，实际 %s Lv%d" % [G.current_weapon, G.weapon_level("SHOTGUN")])
	if not G.is_weapon_owned("SHOTGUN") or G.get_weapon_time_left() != 0.0:
		_fail("SHOTGUN 解锁后应永久拥有且没有倒计时")
	if not G.weapon_timer.is_stopped():
		_fail("解锁武器时不应启动倒计时")
	if events.size() != 1 or events[0] != ["SHOTGUN", 1]:
		_fail("首次解锁的升级信号异常：" + str(events))
	if not game.weapon_label.text.contains("SHOTGUN Lv1"):
		_fail("HUD 武器标签未显示等级：" + game.weapon_label.text)
	if not game.learn_toast.text.contains("永久") or not game.learn_toast.text.contains("单发霰弹"):
		_fail("解锁后没有永久武器/方向反馈：" + game.learn_toast.text)
	G._on_weapon_timer_timeout()
	if G.current_weapon != "SHOTGUN":
		_fail("旧的倒计时回调仍会把武器切回手枪")
	_type_weapon_word("SHOTGUN")
	if G.weapon_level("SHOTGUN") != 1 or events.size() != 1:
		_fail("重复输入已拥有的武器不应直接升级（当前 Lv%d，事件 %d）" % [G.weapon_level("SHOTGUN"), events.size()])
	if not game.upgrade_label.text.contains("熟练 0/6"):
		_fail("左侧栏没有显示武器熟练度进度：" + game.upgrade_label.text)

	# 2) 装备中击破敌人才会加熟练度；长词额外 +1
	_clear_active_words()
	var short_enemy = _spawn_enemy("CAT", "猫", 190.0)
	_type("CAT")
	if _alive(short_enemy):
		_fail("测试用 CAT 没有被击破")
	if G.weapon_mastery_charge("SHOTGUN") != 1 or G.weapon_level("SHOTGUN") != 1:
		_fail("击破普通词应给当前武器 +1 熟练，实际 %d" % G.weapon_mastery_charge("SHOTGUN"))
	_clear_enemies()
	var long_enemy = _spawn_enemy("ELEPHANT", "大象", 190.0)
	_type("ELEPHANT")
	if _alive(long_enemy):
		_fail("测试用 ELEPHANT 没有被击破")
	if G.weapon_mastery_charge("SHOTGUN") != 3:
		_fail("8 字母长词应额外 +1 熟练（实际 %d）" % G.weapon_mastery_charge("SHOTGUN"))
	if not game.upgrade_label.text.contains("熟练 3/6"):
		_fail("击破后熟练度进度未刷新：" + game.upgrade_label.text)

	# 3) 攒满 6 点自动升 Lv2：霰弹枪变成 3 弹丸、扇面加宽、威力 +10%
	G.add_weapon_mastery(3)
	if G.weapon_level("SHOTGUN") != 2 or G.weapon_mastery_charge("SHOTGUN") != 0:
		_fail("熟练度满 6 应升 Lv2 并清零，实际 Lv%d/%d" % [G.weapon_level("SHOTGUN"), G.weapon_mastery_charge("SHOTGUN")])
	var sg2: Dictionary = G.weapon_effective_stats("SHOTGUN")
	if G.weapon_shots("SHOTGUN") != 3 or not is_equal_approx(float(sg2.damage), 16.5) or float(sg2.fan_step_px) <= 0.0:
		_fail("SHOTGUN Lv2 应为 3 弹丸/威力 16.5/扇面加宽（shots=%d, dmg=%.1f）" % [G.weapon_shots("SHOTGUN"), float(sg2.damage)])
	if not game.learn_toast.text.contains("熟练度达标") or not game.learn_toast.text.contains("Lv2") or not game.learn_toast.text.contains("弹丸×3"):
		_fail("升级反馈没写明熟练度达标/等级/霰弹方向：" + game.learn_toast.text)
	if not game.weapon_label.text.contains("SHOTGUN Lv2"):
		_fail("升级后 HUD 没显示 Lv2：" + game.weapon_label.text)
	if events.size() != 2 or events[1] != ["SHOTGUN", 2]:
		_fail("Lv2 升级事件异常：" + str(events))

	# 4) 再攒 12 点升 Lv3：重型霰弹 5 弹丸；满级后不再充能
	G.add_weapon_mastery(11)
	if G.weapon_level("SHOTGUN") != 2 or G.weapon_mastery_charge("SHOTGUN") != 11:
		_fail("11/12 时不应提前升 Lv3")
	G.add_weapon_mastery(1)
	if G.weapon_level("SHOTGUN") != 3 or G.weapon_shots("SHOTGUN") != 5:
		_fail("熟练度满 12 应升 Lv3 五弹丸，实际 Lv%d/%d发" % [G.weapon_level("SHOTGUN"), G.weapon_shots("SHOTGUN")])
	if not G.weapon_trait_text("SHOTGUN", 3).contains("弹丸×5"):
		_fail("SHOTGUN Lv3 方向文案异常：" + G.weapon_trait_text("SHOTGUN", 3))
	G.add_weapon_mastery(99)
	if G.weapon_level("SHOTGUN") != 3 or G.weapon_mastery_charge("SHOTGUN") != 0:
		_fail("满级武器不应继续累积熟练度")

	# 5) 已拥有武器重复输入只切换；熟练度按武器分别保留
	_type_weapon_word("RIFLE")
	if G.current_weapon != "RIFLE" or G.weapon_level("RIFLE") != 1:
		_fail("RIFLE 未正确解锁并切换")
	_type_weapon_word("RIFLE")
	if G.weapon_level("RIFLE") != 1:
		_fail("RIFLE 重复输入不应直接升级")
	G.add_weapon_mastery(2)
	_type_weapon_word("SHOTGUN")
	if G.current_weapon != "SHOTGUN" or G.weapon_level("SHOTGUN") != 3:
		_fail("切回已满级 SHOTGUN 失败")
	_type_weapon_word("RIFLE")
	if G.current_weapon != "RIFLE" or G.weapon_mastery_charge("RIFLE") != 2:
		_fail("切回 RIFLE 后熟练度未保留（实际 %d）" % G.weapon_mastery_charge("RIFLE"))
	if not G.is_weapon_owned("SHOTGUN") or not G.is_weapon_owned("RIFLE"):
		_fail("已解锁武器应同时永久保留")
	print("CHECK 武器熟练升级：SHOTGUN Lv1 ->熟练-> Lv2 ->熟练-> Lv3；重复输入只切换，事件=", str(events))

func _test_multishot_and_damage() -> void:
	_clear_enemies()
	_clear_active_words()
	var target = load("res://scenes/Enemy.tscn").instantiate()
	target.setup("TANK")
	target.set_word_data({"w": "WALL", "cn": "墙", "s": "A wall.", "tier": 2, "e": ""})
	game.middle_panel.add_child(target)
	target.position = Vector2(300, 180)
	target.process_mode = Node.PROCESS_MODE_DISABLED
	target.hp = 100000
	target.max_hp = 100000
	var mult: float = G.get_damage_multiplier()
	# 1) PISTOL：升级方向是威力 + 穿透，不增加弹道数
	for lv in [2, 3]:
		G.current_weapon = "PISTOL"
		G.weapon_levels["PISTOL"] = lv
		var eff: Dictionary = G.weapon_effective_stats("PISTOL")
		if int(eff.shots) != 1 or str(eff.penetration) != "DECAY":
			_fail("PISTOL Lv%d 应为单发穿透弹" % lv)
		_fire_once(target)
		var ps: Array = _root_projectiles()
		if ps.size() != 1:
			_fail("PISTOL Lv%d 应仍为 1 发，实际 %d" % [lv, ps.size()])
		elif int(ps[0].damage) != int(round(float(eff.damage) * mult)) or str(ps[0].penetration_type) != "DECAY":
			_fail("PISTOL Lv%d 穿透/伤害属性未生效" % lv)
		_free_root_projectiles()
	# 2) RIFLE：升级方向是射速 + 射程 + 威力
	var rifle_base: Dictionary = G.weapon_stats["RIFLE"]
	G.weapon_levels["RIFLE"] = 2
	var rifle2: Dictionary = G.weapon_effective_stats("RIFLE")
	if int(rifle2.shots) != 1 or float(rifle2.fire_rate) <= float(rifle_base.fire_rate) or float(rifle2.range) <= float(rifle_base.range) or float(rifle2.damage) <= float(rifle_base.damage):
		_fail("RIFLE Lv2 应提升射速/射程/威力且不加弹道")
	G.weapon_levels["RIFLE"] = 3
	var rifle3: Dictionary = G.weapon_effective_stats("RIFLE")
	if float(rifle3.fire_rate) <= float(rifle2.fire_rate) or float(rifle3.damage) <= float(rifle2.damage):
		_fail("RIFLE Lv3 射速/威力未继续提升")
	# 3) SMG：升级方向是弹道数量
	for lv in [2, 3]:
		G.current_weapon = "SMG"
		G.weapon_levels["SMG"] = lv
		var eff: Dictionary = G.weapon_effective_stats("SMG")
		_fire_once(target)
		var ps: Array = _root_projectiles()
		if ps.size() != lv or int(eff.shots) != lv:
			_fail("SMG Lv%d 应一次发射 %d 发弹道，实际 %d" % [lv, lv, ps.size()])
		elif ps.size() > 1:
			var offsets := {}
			for p in ps: offsets[str(p.aim_offset)] = true
			if offsets.size() != ps.size(): _fail("SMG Lv%d 多弹道没有扇面差异" % lv)
		_free_root_projectiles()
	# 4) SHOTGUN：升级方向是弹丸数量与扇面加宽
	for lv in [2, 3]:
		G.current_weapon = "SHOTGUN"
		G.weapon_levels["SHOTGUN"] = lv
		var expect_shots: int = 3 if lv == 2 else 5
		_fire_once(target)
		var ps: Array = _root_projectiles()
		if ps.size() != expect_shots:
			_fail("SHOTGUN Lv%d 应一次发射 %d 弹丸，实际 %d" % [lv, expect_shots, ps.size()])
		_free_root_projectiles()
	# 5) SNIPER：升级方向是重威力 + 射程 + 穿透，不加弹道
	G.current_weapon = "SNIPER"
	G.weapon_levels["SNIPER"] = 2
	var sn2: Dictionary = G.weapon_effective_stats("SNIPER")
	G.weapon_levels["SNIPER"] = 3
	var sn3: Dictionary = G.weapon_effective_stats("SNIPER")
	if str(sn2.penetration) != "DECAY" or str(sn3.penetration) != "ALL" or float(sn3.damage) <= float(sn2.damage) or int(sn3.shots) != 1:
		_fail("SNIPER 升级应为威力/射程/穿透，不是多弹道")
	# 6) LASER：升级方向是光束变粗 + 变色 + 威力，不增加光束数量
	for spec in [[1, 9.0, "ff80ce"], [2, 15.0, "ffb347"], [3, 22.0, "7dfcff"]]:
		G.current_weapon = "LASER"
		G.weapon_levels["LASER"] = int(spec[0])
		_clear_root_lines()
		_fire_once(target)
		var lines: Array = _root_lines_list()
		if lines.size() != 1:
			_fail("LASER Lv%d 应只打 1 道光束，实际 %d 道" % [int(spec[0]), lines.size()])
		else:
			var line: Line2D = lines[0]
			if absf(line.width - float(spec[1])) > 0.1:
				_fail("LASER Lv%d 光束宽度应为 %.0f，实际 %.1f" % [int(spec[0]), float(spec[1]), line.width])
			if line.default_color.to_html(false).to_lower() != String(spec[2]):
				_fail("LASER Lv%d 光束颜色应为 #%s，实际 #%s" % [int(spec[0]), String(spec[2]), line.default_color.to_html(false)])
		_clear_root_lines()
	# 7) ROCKET / GRENADE：升级方向是弹体变大 + 威力 + 爆炸范围，不增加弹道数量
	for spec in [
		["ROCKET", 1, 1.0, 100.0, 18.0], ["ROCKET", 2, 1.4, 135.0, 25.2], ["ROCKET", 3, 1.85, 175.0, 34.2],
		["GRENADE", 1, 1.0, 150.0, 25.0], ["GRENADE", 2, 1.5, 180.0, 36.25], ["GRENADE", 3, 1.95, 225.0, 50.0],
	]:
		G.current_weapon = String(spec[0])
		G.weapon_levels[G.current_weapon] = int(spec[1])
		var eff: Dictionary = G.weapon_effective_stats(G.current_weapon)
		if int(eff.shots) != 1:
			_fail("%s Lv%d 不应增加弹道数" % [spec[0], spec[1]])
		if not is_equal_approx(float(eff.projectile_scale), float(spec[2])) or not is_equal_approx(float(eff.splash_radius), float(spec[3])) or not is_equal_approx(float(eff.damage), float(spec[4])):
			_fail("%s Lv%d 弹体/范围/威力升级数值不对（scale=%.2f, splash=%.1f, dmg=%.1f）" % [spec[0], spec[1], float(eff.projectile_scale), float(eff.splash_radius), float(eff.damage)])
		_fire_once(target)
		var ps: Array = _root_projectiles()
		if ps.size() != 1:
			_fail("%s Lv%d 应只发射 1 发大弹体，实际 %d" % [spec[0], spec[1], ps.size()])
		elif absf(float(ps[0].projectile_scale) - float(spec[2])) > 0.01 or absf(float(ps[0].splash_radius) - float(spec[3]) * G.CANVAS_SCALE) > 0.5:
			_fail("%s Lv%d 弹体尺寸/爆炸范围未传入弹丸" % [spec[0], spec[1]])
		elif absf(float(ps[0].get_node("ProceduralWeaponArt").scale.x) - float(spec[2])) > 0.01:
			_fail("%s Lv%d 实际渲染弹体没有随升级变大" % [spec[0], spec[1]])
		_free_root_projectiles()
	print("CHECK 差异化武器升级：PISTOL穿透 / RIFLE射速 / SMG多弹道 / SHOTGUN多弹丸 / SNIPER穿透 / LASER加粗变色 / ROCKET&GRENADE大弹体+范围")


func _fire_once(target) -> void:
	turret.can_fire = true
	turret.fire(target)
	turret.fire_timer.stop()


func _test_reset() -> void:
	_clear_enemies()
	_clear_active_words()
	G.start_game()
	if G.current_weapon != "PISTOL" or G.weapon_level("PISTOL") != 1:
		_fail("重新开局没有回到 PISTOL Lv1")
	if G.is_weapon_owned("SHOTGUN") or G.is_weapon_owned("RIFLE") or G.is_weapon_owned("LASER") or G.is_weapon_owned("SMG") or G.is_weapon_owned("ROCKET"):
		_fail("重新开局没有清空本局解锁的武器")
	if not G.weapon_mastery.is_empty():
		_fail("重新开局没有清空武器熟练度")
	if not game.weapon_label.text.contains("PISTOL Lv1"):
		_fail("重新开局后 HUD 武器标签没有复位：" + game.weapon_label.text)


func _type_weapon_word(word: String) -> void:
	_clear_active_words()
	WM.active_words_right.append({"id": 9900, "spawn_order": 9900, "text": word, "type": "WEAPON"})
	TE.reset_input()
	_type(word)


func _spawn_enemy(word: String, cn: String, y: float):
	var enemy = load("res://scenes/Enemy.tscn").instantiate()
	enemy.setup("STANDARD")
	enemy.set_word_data({"w": word, "cn": cn, "s": "Test " + word + ".", "tier": 1, "e": ""})
	game.middle_panel.add_child(enemy)
	enemy.position = Vector2(260, y)
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	return enemy


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.remove_from_group("enemies")
			e.queue_free()
	TE.reset_input()


func _clear_active_words() -> void:
	WM.active_words_left.clear()
	WM.active_words_right.clear()
	for item in get_nodes_in_group("word_items"):
		if is_instance_valid(item):
			item.remove_from_group("word_items")
			item.queue_free()


func _type(text: String) -> void:
	for i in range(text.length()):
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.keycode = OS.find_keycode_from_string(text.substr(i, 1).to_upper())
		TE._unhandled_input(ev)


func _root_projectiles() -> Array:
	var out: Array = []
	for child in root.get_children():
		if child is Area2D and child.has_method("setup") and child.get("damage") != null:
			out.append(child)
	return out


func _free_root_projectiles() -> void:
	for p in _root_projectiles():
		p.get_parent().remove_child(p)
		p.queue_free()


func _root_lines_list() -> Array:
	var out: Array = []
	for child in root.get_children():
		if child is Line2D:
			out.append(child)
	return out


func _clear_root_lines() -> void:
	for child in root.get_children():
		if child is Line2D:
			child.get_parent().remove_child(child)
			child.queue_free()


func _alive(enemy) -> bool:
	return is_instance_valid(enemy) and not bool(enemy.get("is_dying")) and not enemy.is_queued_for_deletion()

func _fail(message: String) -> void:
	failures.append(message)
