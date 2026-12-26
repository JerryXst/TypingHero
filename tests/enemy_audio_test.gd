extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var feel = root.get_node_or_null("/root/GameFeel")
	if feel == null:
		failures.append("GameFeel autoload 未启动")
	else:
		for enemy_type in ["SCOUT", "STANDARD", "TANK", "BOSS"]:
			var expected: String = "enemy_" + String(enemy_type).to_lower()
			if not feel._streams.has(expected):
				failures.append("敌人音效未加载：" + expected)
				continue
			feel.on_explosion(2, enemy_type in ["TANK", "BOSS"], enemy_type)
			var found := false
			for player in feel._players:
				if player.stream == feel._streams[expected] and player.bus == "Impacts":
					found = true
					break
			if not found:
				failures.append("敌人销毁没有播放对应冲击音：" + enemy_type)
		feel.reset()
	if failures.is_empty():
		print("ENEMY_AUDIO: PASS")
	else:
		for failure in failures:
			print("ENEMY_AUDIO: FAIL - " + failure)
	quit(1 if not failures.is_empty() else 0)
