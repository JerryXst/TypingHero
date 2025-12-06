extends Control

@onready var hp_label = $HBoxContainer/MiddlePanel/HPLabel
@onready var game_over_panel = $GameOverPanel

func _ready():
	# Connect global signals
	Global.hp_changed.connect(_on_hp_updated)
	Global.game_over.connect(_on_game_over)
	Global.skill_activated.connect(_on_skill_activated)
	Global.skill_deactivated.connect(_on_skill_deactivated)
	
	# Initial UI state
	_on_hp_updated(Global.current_hp)
	game_over_panel.hide()

func _on_hp_updated(new_hp):
	if hp_label:
		# Check if shielded
		if "SHIELD" in Global.active_skills:
			hp_label.text = "BASE HP: %d (SHIELDED)" % new_hp
			hp_label.modulate = Color.CYAN
		else:
			hp_label.text = "BASE HP: %d" % new_hp
			
			# Change color based on HP
			if new_hp < 30:
				hp_label.modulate = Color.RED
			else:
				hp_label.modulate = Color.WHITE

func _on_skill_activated(skill_name):
	if skill_name == "SHIELD":
		_on_hp_updated(Global.current_hp) # Refresh label

func _on_skill_deactivated(skill_name):
	if skill_name == "SHIELD":
		_on_hp_updated(Global.current_hp) # Refresh label

func _on_game_over():
	game_over_panel.show()
	get_tree().paused = true
	
	# Connect restart button if not already connected
	var btn = game_over_panel.get_node("Button")
	if btn and not btn.pressed.is_connected(_on_restart_pressed):
		btn.pressed.connect(_on_restart_pressed)

func _on_restart_pressed():
	get_tree().paused = false
	get_tree().reload_current_scene()
	
	# Reset Global state manually (Autoloads persist across scene reloads)
	Global.score = 0
	Global.resources = 0
	Global.current_hp = Global.max_hp
	Global.current_weapon = "PISTOL"
	Global.active_skills.clear()
	Global.skill_timers.clear()
