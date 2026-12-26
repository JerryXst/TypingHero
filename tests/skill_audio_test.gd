extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var feel = root.get_node_or_null("/root/GameFeel")
	if feel == null:
		failures.append("GameFeel autoload 未启动")
	else:
		for skill in ["SHIELD", "HEAL", "SPEED", "POWER", "ICE", "FLAME"]:
			var key: String = "skill_" + String(skill).to_lower()
			if not feel._streams.has(key):
				failures.append("技能音效没有加载：" + key)
				continue
			feel.play_skill_activation(skill)
			var stream: AudioStream = feel._streams[key]
			var found := false
			for player in feel._players:
				if player.stream == stream and player.bus == "UI":
					found = true
					break
			if not found:
				failures.append("技能没有播放对应音效：" + skill)
		var game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		var visuals = game.get_node_or_null("SkillVisuals")
		if visuals == null:
			failures.append("战斗场景缺少技能视觉层")
		else:
			var shield = visuals.get_node("ShieldOverlay") as ColorRect
			var power = visuals.get_node("PowerOverlay") as ColorRect
			if not shield.material is ShaderMaterial:
				failures.append("护盾六边形 Shader 没有应用")
			elif (shield.material as ShaderMaterial).shader.resource_path != "res://assets/shaders/shield_hex.gdshader":
				failures.append("护盾 Shader 资源不匹配")
			if power.material == null or (power.material as ShaderMaterial).shader.resource_path != "res://assets/shaders/power_core.gdshader":
				failures.append("力量强化能量场 Shader 没有应用")
		game.queue_free()
		feel.reset()
	if failures.is_empty():
		print("SKILL_AUDIO: PASS")
	else:
		for failure in failures:
			print("SKILL_AUDIO: FAIL - " + failure)
	quit(1 if not failures.is_empty() else 0)
