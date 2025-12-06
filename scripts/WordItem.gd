extends Control

var text: String = ""
var translation_text: String = ""
var speed: float = 50.0

signal expired(text)

@onready var label_en = $VBoxContainer/LabelEN
@onready var label_cn = $VBoxContainer/LabelCN
@onready var icon_rect = $VBoxContainer/Icon

func setup(data):
	text = data.text
	translation_text = data.translation
	
	# Wait for ready to set text if nodes aren't ready
	if is_inside_tree():
		update_labels()
	
	# Store data for ready
	set_meta("setup_data", data)
		
func _ready():
	# Retrieve stored data if setup called before ready
	if has_meta("setup_data"):
		var data = get_meta("setup_data")
		if icon_rect and "icon_path" in data and data.icon_path:
			icon_rect.texture = load(data.icon_path)
		if icon_rect and "icon_color" in data:
			icon_rect.modulate = data.icon_color
			
	update_labels()

func update_labels():
	if label_en:
		label_en.text = "[color=white]%s[/color]" % text
	if label_cn:
		label_cn.text = translation_text

func _process(delta):
	position.y += speed * delta
	
	# Remove if off screen
	if position.y > get_viewport_rect().size.y:
		expired.emit(text)
		queue_free()
		# TODO: Penalize player?

func highlight(input_text: String):
	# Use BBCode to highlight matched characters in red
	if label_en and input_text.length() > 0 and text.begins_with(input_text):
		var matched = text.substr(0, input_text.length())
		var remaining = text.substr(input_text.length())
		label_en.text = "[color=red]%s[/color][color=white]%s[/color]" % [matched, remaining]
	elif label_en:
		label_en.text = "[color=white]%s[/color]" % text
