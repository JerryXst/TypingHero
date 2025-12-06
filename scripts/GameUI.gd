extends Control

@onready var hp_label = $HBoxContainer/MiddlePanel/HPLabel
@onready var game_over_panel = $GameOverPanel

func _ready():
	# Connect global signals
	Global.hp_updated.connect(_on_hp_updated)
	Global.game_over.connect(_on_game_over)
	
	# Initial UI state
	_on_hp_updated(Global.current_hp)
	game_over_panel.hide()

func _on_hp_updated(new_hp):
	if hp_label:
		hp_label.text = "BASE HP: %d" % new_hp
		
		# Change color based on HP
		if new_hp < 30:
			hp_label.modulate = Color.RED
		else:
			hp_label.modulate = Color.WHITE

func _on_game_over():
	game_over_panel.show()
	get_tree().paused = true
