extends Control

@onready var shield_overlay = $ShieldOverlay
@onready var heal_particles = $HealParticles
@onready var speed_particles = $SpeedParticles
@onready var power_overlay = $PowerOverlay

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shield_material := ShaderMaterial.new()
	shield_material.shader = preload("res://assets/shaders/shield_hex.gdshader")
	shield_overlay.material = shield_material
	var power_material := ShaderMaterial.new()
	power_material.shader = preload("res://assets/shaders/power_core.gdshader")
	power_overlay.material = power_material
	shield_overlay.hide()
	power_overlay.hide()
	Global.skill_activated.connect(_on_skill_activated)
	Global.skill_deactivated.connect(_on_skill_deactivated)
	Global.game_started.connect(_on_game_started)

func _on_game_started():
	_hide_looping_effect(shield_overlay)
	_hide_looping_effect(power_overlay)
	speed_particles.emitting = false

func _on_skill_activated(skill_name):
	GameFeel.play_skill_activation(skill_name)
	if GameFeel.effect_quality > 0:
		_spawn_skill_burst(skill_name)
	match skill_name:
		"SHIELD":
			shield_overlay.show()
			_start_overlay_pulse(shield_overlay, 0.1, 0.3)
		"HEAL":
			if GameFeel.effect_quality >= 2 and not GameFeel.reduced_motion:
				heal_particles.restart()
		"SPEED":
			speed_particles.emitting = not GameFeel.reduced_motion and GameFeel.effect_quality >= 1
		"POWER":
			power_overlay.show()
			_start_overlay_pulse(power_overlay, 0.0, 0.2)
		"ICE":
			if not GameFeel.reduced_motion and GameFeel.effect_quality >= 1:
				_flash(Color(0, 1, 1, 0.16))
		"FLAME":
			if not GameFeel.reduced_motion and GameFeel.effect_quality >= 1:
				_flash(Color(1, 0.35, 0, 0.14))


func _spawn_skill_burst(skill_name: String) -> void:
	var palette := {
		"SHIELD": Color("63eaff"), "HEAL": Color("81ff9c"),
		"SPEED": Color("ffe66d"), "POWER": Color("ff985b"),
		"ICE": Color("a9f5ff"), "FLAME": Color("ff6238"),
	}
	var tint: Color = palette.get(skill_name, Color.WHITE)
	var burst := Node2D.new()
	burst.name = "SkillBurst_" + skill_name
	burst.position = size * Vector2(0.5, 0.56)
	burst.z_index = 6
	add_child(burst)
	var ring := Line2D.new()
	ring.width = 5.0
	ring.default_color = tint
	for i in range(49):
		var angle := TAU * float(i) / 48.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * 22.0)
	burst.add_child(ring)
	var rays := Node2D.new()
	burst.add_child(rays)
	var ray_count := 2 if GameFeel.reduced_motion else (4 if GameFeel.effect_quality == 1 else 8)
	for i in range(ray_count):
		var angle := TAU * float(i) / float(ray_count)
		var spark := Polygon2D.new()
		spark.polygon = PackedVector2Array([Vector2(19,-2), Vector2(42,-1), Vector2(48,0), Vector2(42,1), Vector2(19,2)])
		spark.rotation = angle
		spark.color = tint.lightened(0.45)
		rays.add_child(spark)
	burst.scale = Vector2.ONE * 0.15
	var tw := burst.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	if GameFeel.reduced_motion:
		burst.scale = Vector2.ONE
		tw.tween_property(burst, "modulate:a", 0.0, 0.26).set_delay(0.08)
	else:
		tw.tween_property(burst, "scale", Vector2.ONE * (0.92 if GameFeel.effect_quality == 1 else 1.35), 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(burst, "rotation", PI * 0.12, 0.5)
		tw.tween_property(burst, "modulate:a", 0.0, 0.42).set_delay(0.12)
	tw.chain().tween_callback(burst.queue_free)

func _on_skill_deactivated(skill_name):
	match skill_name:
		"SHIELD":
			_hide_looping_effect(shield_overlay)
		"SPEED":
			speed_particles.emitting = false
		"POWER":
			_hide_looping_effect(power_overlay)

func _start_overlay_pulse(node: CanvasItem, low_alpha: float, high_alpha: float):
	if node.has_meta("tween") and is_instance_valid(node.get_meta("tween")):
		node.get_meta("tween").kill()
	node.modulate.a = high_alpha
	if GameFeel.reduced_motion:
		return
	var tween = create_tween().set_loops()
	tween.tween_property(node, "modulate:a", low_alpha, 0.5)
	tween.tween_property(node, "modulate:a", high_alpha, 0.5)
	node.set_meta("tween", tween)

func _hide_looping_effect(node: CanvasItem):
	if node.has_meta("tween") and is_instance_valid(node.get_meta("tween")):
		node.get_meta("tween").kill()
	node.hide()

func _flash(color: Color):
	var flash = ColorRect.new()
	flash.color = color
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var tween = create_tween()
	tween.tween_property(flash, "modulate:a", 0.0, 0.5)
	tween.tween_callback(flash.queue_free)
