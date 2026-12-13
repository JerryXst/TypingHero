extends Control

var text: String = ""
var translation_text: String = ""
var word_id: int = -1
var word_type: String = ""
var speed: float = 50.0

signal expired(word_id)

@onready var label_en = $VBoxContainer/LabelEN
@onready var label_cn = $VBoxContainer/LabelCN
@onready var icon_rect = $VBoxContainer/Icon

func setup(data):
	text = data.text
	translation_text = data.translation
	word_id = data.get("id", -1)
	word_type = data.get("type", "")
	speed = data.get("speed", speed)
	set_meta("setup_data", data)
	if is_inside_tree():
		_apply_setup_data(data)
		update_labels()

func _ready():
	add_to_group("word_items")
	if has_meta("setup_data"):
		_apply_setup_data(get_meta("setup_data"))
	update_labels()

func _apply_setup_data(data: Dictionary):
	if icon_rect and data.has("icon_path") and data.icon_path:
		icon_rect.texture = load(data.icon_path)
	if icon_rect and data.has("icon_color"):
		icon_rect.modulate = data.icon_color

func update_labels():
	if label_en:
		label_en.text = "[center][color=white]%s[/color][/center]" % text
	if label_cn:
		label_cn.text = translation_text

func _process(delta):
	if not Global.is_game_active:
		return
	# 画布是设计尺寸的 CANVAS_SCALE 倍，滚动速度跟着换算，屏幕上看起来才不变慢
	position.y += speed * Global.CANVAS_SCALE * delta
	if position.y > get_viewport_rect().size.y:
		expired.emit(word_id)
		queue_free()

func highlight(input_text: String):
	if label_en and input_text.length() > 0 and text.begins_with(input_text):
		var matched = text.substr(0, input_text.length())
		var remaining = text.substr(input_text.length())
		label_en.text = "[center][color=red]%s[/color][color=white]%s[/color][/center]" % [matched, remaining]
	elif label_en:
		label_en.text = "[center][color=white]%s[/color][/center]" % text
