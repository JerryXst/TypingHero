extends Control

@onready var shield_overlay = $ShieldOverlay
@onready var heal_particles = $HealParticles
@onready var speed_particles = $SpeedParticles
@onready var power_overlay = $PowerOverlay

func _ready():
	# Initially hide everything
	shield_overlay.hide()
	power_overlay.hide()
	
	# Connect signals
	Global.skill_activated.connect(_on_skill_activated)
	Global.skill_deactivated.connect(_on_skill_deactivated)

func _on_skill_activated(skill_name):
	match skill_name:
		"SHIELD":
			shield_overlay.show()
			# Tween alpha for a pulse effect
			var tween = create_tween().set_loops()
			tween.tween_property(shield_overlay, "modulate:a", 0.1, 0.5)
			tween.tween_property(shield_overlay, "modulate:a", 0.3, 0.5)
			shield_overlay.set_meta("tween", tween)
			
		"HEAL":
			heal_particles.emitting = true
			
		"SPEED":
			speed_particles.emitting = true
			
		"POWER":
			power_overlay.show()
			power_overlay.modulate.a = 0.0
			var tween = create_tween().set_loops()
			tween.tween_property(power_overlay, "modulate:a", 0.2, 0.5)
			tween.tween_property(power_overlay, "modulate:a", 0.0, 0.5)
			power_overlay.set_meta("tween", tween)
			
		"ICE":
			# Ice effect is handled on enemies, but maybe a screen flash?
			var flash = ColorRect.new()
			flash.color = Color(0, 1, 1, 0.3)
			flash.set_anchors_preset(Control.PRESET_FULL_RECT)
			flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(flash)
			var tween = create_tween()
			tween.tween_property(flash, "modulate:a", 0.0, 0.5)
			tween.tween_callback(flash.queue_free)

func _on_skill_deactivated(skill_name):
	match skill_name:
		"SHIELD":
			if shield_overlay.has_meta("tween"):
				shield_overlay.get_meta("tween").kill()
			shield_overlay.hide()
			
		"SPEED":
			speed_particles.emitting = false
			
		"POWER":
			if power_overlay.has_meta("tween"):
				power_overlay.get_meta("tween").kill()
			power_overlay.hide()
