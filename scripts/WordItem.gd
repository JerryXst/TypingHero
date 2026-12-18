extends Control

signal expired(word_id)
var text := ""
var translation_text := ""
var word_id := -1
var word_type := ""
var speed := 50.0
var prefix := ""
var icon: Texture2D
var travel := 0.0

func setup(data):
	text = data.text
	translation_text = data.translation
	word_id = data.get("id", -1)
	word_type = data.get("type", "")
	travel = data.get("initial_travel", 0.0)
	speed = data.get("speed", speed)
	var path := "res://assets/dock/%s.svg" % text
	if ResourceLoader.exists(path): icon = load(path)
	queue_redraw()

func _ready():
	add_to_group("word_items")
	$VBoxContainer.hide()
	mouse_filter = MOUSE_FILTER_IGNORE
	_layout_card()

func _process(delta):
	if not Global.is_game_active: return
	_layout_card()
	travel += speed * Global.CANVAS_SCALE * delta
	if travel > get_viewport_rect().size.y:
		expired.emit(word_id)
		queue_free()
	queue_redraw()

func highlight(input_text: String):
	prefix = input_text if text.begins_with(input_text) else ""
	queue_redraw()

func _layout_card():
	var slot := 0
	for peer in get_parent().get_children():
		if peer == self: break
		if peer.is_in_group("word_items") and not peer.is_queued_for_deletion(): slot += 1
	var side := get_parent().name == "LeftPanel"
	position = Vector2(32, (160 if side else 90) + slot * 101)
	size = Vector2(get_parent().size.x - 64, 88)

func _draw():
	var width := size.x
	var accent := Color("53ebf0") if get_parent().name == "LeftPanel" else Color("ffc95b")
	draw_rect(Rect2(0,0,width,88), Color("113056"))
	draw_rect(Rect2(0,0,6,88), accent)
	if icon: draw_texture_rect(icon,Rect2(13,4,78,78),false)
	var font := get_theme_default_font()
	var origin := Vector2(110,38)
	draw_string(font,origin,text,0,-1,30,Color.WHITE)
	if prefix != "":
		draw_rect(Rect2(0,0,width,88),accent,false,3)
		draw_string(font,origin,prefix,0,-1,30,accent)
		var x := 110 + font.get_string_size(prefix,0,-1,30).x
		draw_line(Vector2(x,43),Vector2(x+18,43),Color.GOLD,3)
	draw_string(font,Vector2(110,69),translation_text,0,-1,21,Color("bcddff"))
	draw_rect(Rect2(0,85,width*maxf(0,1-travel/get_viewport_rect().size.y),3),accent)
