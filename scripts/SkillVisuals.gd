extends Control

@onready var shield_overlay = $ShieldOverlay
@onready var heal_particles = $HealParticles
@onready var speed_particles = $SpeedParticles
@onready var power_overlay = $PowerOverlay

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	match skill_name:
		"SHIELD":
			shield_overlay.show()
			_start_overlay_pulse(shield_overlay, 0.1, 0.3)
		"HEAL":
			heal_particles.restart()
		"SPEED":
			speed_particles.emitting = true
		"POWER":
			power_overlay.show()
			_start_overlay_pulse(power_overlay, 0.0, 0.2)
		"ICE":
			_flash(Color(0, 1, 1, 0.16))
		"FLAME":
			_flash(Color(1, 0.35, 0, 0.14))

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
