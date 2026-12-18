extends SceneTree

# 回归测试：
#  1) 敌人头顶单词标签必须是 RichTextLabel 且 BBCode 真的被解析（不能出现裸标签）
#  2) LASER 光束的端点必须落在目标敌人身上，且从炮口出发

var done := false
var failures: Array[String] = []
var G = null


func _process(_delta: float) -> bool:
	if done:
		return true
	done = true
	G = root.get_node_or_null("/root/Global")
	if G == null:
		return true

	_check_word_label()
	_check_laser()

	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit()
	return true


func _check_word_label() -> void:
	var e = load("res://scenes/Enemy.tscn").instantiate()
	root.add_child(e)
	e.set_word_data({"w": "HAND", "cn": "手", "s": "Her hand is warm.", "tier": 1})
	var lbl = e.get_node("WordLabel")
	if not (lbl is RichTextLabel):
		failures.append("WordLabel 不是 RichTextLabel，BBCode 不会解析")
		return
	print("CHECK label.bbcode=", lbl.bbcode_enabled)
	print("CHECK label.raw=", lbl.text.replace("\n", " | "))
	var parsed: String = lbl.get_parsed_text()
	print("CHECK label.parsed=", parsed.replace("\n", " | "))
	if parsed.contains("[color") or parsed.contains("[font_size") or parsed.contains("[center"):
		failures.append("标签里还有裸 BBCode 标签未解析")
	if not parsed.contains("HAND"):
		failures.append("标签里没有英文单词")
	if not parsed.contains("手"):
		failures.append("标签里没有中文释义")
	e.queue_free()


func _check_laser() -> void:
	var game = load("res://scenes/MainGame.tscn").instantiate()
	root.add_child(game)
	var turret = game.get_node("HBoxContainer/MiddlePanel/Turret")
	var panel = game.get_node("HBoxContainer/MiddlePanel")

	var enemy = load("res://scenes/Enemy.tscn").instantiate()
	enemy.setup("STANDARD")
	panel.add_child(enemy)
	enemy.position = Vector2(220.0, 150.0)
	enemy.rotation = 0.0

	var data: Dictionary = G.weapon_stats["LASER"].duplicate(true)
	turret.fire_instant(enemy, data)

	# 找这次射出的光束
	var beam = null
	for child in root.get_children():
		if child is Line2D:
			beam = child
			break
	if beam == null:
		failures.append("没有画出激光光束")
		return
	var pts: PackedVector2Array = beam.points
	var start_g: Vector2 = beam.global_position + pts[0]
	var end_g: Vector2 = beam.global_position + pts[1]
	var frame: Sprite2D = turret.get_node("HeroFrame")
	# hero.svg is 240 px wide; muzzle top and reactor center are at y=10 and 144.
	var muzzle := frame.to_global(frame.offset + Vector2(0, -110))
	var turret_center := frame.to_global(frame.offset + Vector2(0, 24))
	print("CHECK beam.start=", start_g, " muzzle=", muzzle, " turret_center=", turret_center)
	print("CHECK beam.end=", end_g, " enemy=", enemy.global_position)
	# 光束必须从炮塔中心附近（炮口）发出，不能从半屏外飘进来
	var from_center: float = start_g.distance_to(turret_center)
	print("CHECK 起点到炮塔中心=", from_center)
	if absf(from_center - 134.0 * frame.scale.y) > 0.5:
		failures.append("光束起点到炮塔核心距离异常（%.1f px）" % from_center)
	if start_g.distance_to(muzzle) > 2.0:
		failures.append("光束起点不在炮口（偏了 %.1f px）" % start_g.distance_to(muzzle))
	if end_g.distance_to(enemy.global_position) > 2.0:
		failures.append("光束终点没打到敌人（偏了 %.1f px）" % end_g.distance_to(enemy.global_position))
	# 方向校验：光束方向应当与炮口->敌人方向一致
	var beam_dir: Vector2 = (end_g - start_g).normalized()
	var want_dir: Vector2 = (enemy.global_position - start_g).normalized()
	print("CHECK beam.dir=", beam_dir, " want=", want_dir)
	if beam_dir.dot(turret_center.direction_to(muzzle)) < 0.99999:
		failures.append("激光偏离炮管中轴")
	if beam_dir.dot(want_dir) < 0.999:
		failures.append("光束方向偏了（dot=%.3f）" % beam_dir.dot(want_dir))
	print("CHECK 偏移距离=", start_g.distance_to(enemy.global_position))
	if start_g.distance_to(enemy.global_position) < 40.0:
		failures.append("测试场景没拉开距离，验不出方向问题")
	game.queue_free()
