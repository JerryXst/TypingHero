extends Node2D

# Keep the existing sentence-mode interface; one node owns the entire suit.
signal defeated
signal escaped

const INK := Color('041129')
const NAVY := Color('18335d')
const STEEL := Color('4874a6')
const WHITE := Color('e7f6ff')
const SHADE := Color('8fb8dc')
const GOLD := Color('ffc44c')
const ICE := Color('54f5ff')
const GREEN := Color('65ffb5')
const PAINT := [Color('ff643c'), Color('388afa'), Color('25bfaa'), Color('ae79ff'), Color('ffb330')]
var sentence := ""
var sentence_cn := ""
var upper_sentence := ""
var typed_prefix := ""
var solved := false
var travel := 0.0
var duration := 0.0
var age := 0.0
var hurt_timer := 0.0
var start_y_canvas := 0.0
var end_y_canvas := 0.0
var word_layouts: Array = []
var line_font_size := 22
var font: Font
var paint: Color
var rail_width := 0.0

func setup(text: String, cn: String, field_width: float, start: float, finish: float) -> void:
	sentence = text.strip_edges().replace('’', "'")
	sentence_cn = cn
	upper_sentence = sentence.to_upper()
	font = ThemeDB.fallback_font
	paint = PAINT[Global.sentence_cleared_count % PAINT.size()]
	start_y_canvas = start
	end_y_canvas = finish
	position.y = start
	scale = Vector2.ONE * Global.CANVAS_SCALE
	duration = clampf(24.0 + sentence.length() * 0.65, 32, 72)
	rail_width = minf(646, field_width - 32)
	_layout()

func _layout() -> void:
	# Measure exactly the advances used by draw_string, including punctuation.
	var words := sentence.split(' ', false)
	var cursor := 0.0
	for fs in range(22, 7, -1):
		line_font_size = fs
		cursor = 0
		word_layouts.clear()
		var index := 0
		for token in words:
			var width := 0.0
			for ch in token:
				width += font.get_string_size(ch, 0, -1, fs).x
			word_layouts.append({'text':token, 'x':cursor, 'w':width, 'start':index})
			cursor += width + 20
			index += token.length() + 1
		cursor -= 20
		if cursor <= rail_width - 48: break
	for slot in word_layouts: slot.x -= cursor * 0.5

func set_typed_prefix(prefix: String) -> void:
	typed_prefix = prefix.to_upper()
	hurt_timer = 0
	queue_redraw()

func get_next_char() -> String:
	return upper_sentence.substr(typed_prefix.length(), 1)

func get_next_display() -> String:
	var ch := get_next_char()
	if ch == ' ': return '空格'
	return '完成' if ch.is_empty() else ch

func expected_alpha_key() -> String:
	var ch := get_next_char()
	return ch if ch >= 'A' and ch <= 'Z' else ''

func is_sentence_complete() -> bool:
	return not sentence.is_empty() and typed_prefix == upper_sentence

func flash_error() -> void:
	hurt_timer = 0.24

func _process(delta: float) -> void:
	age += delta
	hurt_timer = maxf(0, hurt_timer - delta)
	if not solved and Global.is_game_active:
		travel = minf(1, travel + delta * Global.enemy_speed_scale / duration)
		position.y = lerpf(start_y_canvas, end_y_canvas, travel)
		if travel >= 1:
			set_process(false)
			hide()
			queue_free()
			escaped.emit()
	queue_redraw()

func defeat() -> void:
	if solved or not is_sentence_complete(): return
	solved = true
	var boom = preload('res://scenes/Explosion.tscn').instantiate()
	boom.color = ICE
	boom.size_scale = 1.45
	boom.debris_count = 26
	boom.position = position + Vector2(0, 103) * scale.y
	get_parent().add_child(boom)
	GameFeel.on_explosion(3, true)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(self,'modulate:a',0.0,0.46).set_delay(0.14)
	tw.tween_callback(_finish_defeat)

func _finish_defeat():
	defeated.emit()
	queue_free()

func plate(coords: Array, fill: Color, border := 3.0):
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2): points.append(Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(points,fill)
	if border > 0:
		points.append(points[0])
		draw_polyline(points,INK,border,true)

func joint(p: Vector2, r: float, color: Color):
	draw_circle(p,r,INK)
	draw_circle(p,r-3,STEEL)
	draw_circle(p,r-6,INK)
	draw_circle(p,r-8,color)

func _draw():
	if not font: return
	var bob := sin(age*2.7)*3.0
	var shake := sin(age*70)*hurt_timer*19
	var energy := Color('ff5264') if hurt_timer > 0 else ICE
	var progress := float(typed_prefix.length()) / upper_sentence.length()
	var lift := 38.0 + bob
	var split: float = (1.0-modulate.a)*54
	for side: int in [-1,1]:
		var origin := Vector2(shake+side*split,lift)
		draw_set_transform(origin,0,Vector2(side,1))
		_draw_engine(energy)
		_draw_boot()
		_draw_arm(energy,side,origin)
	draw_set_transform(Vector2(shake,lift),0,Vector2.ONE)
	_draw_chest(energy,progress)
	_draw_helmet(energy)
	draw_set_transform(Vector2.ZERO)
	_draw_rail()

func _draw_engine(energy: Color):
	var jet := 13*sin(age*19)
	plate([134,39,153,-27,208,-27,236,15,201,74],NAVY,5)
	plate([153,-14,157,-62+jet,166,-43,187,-83-jet,197,-14],Color(energy,0.48),0)
	plate([163,-22,178,-56+jet,190,-22],WHITE,0)
	plate([143,-24,151,-35,204,-35,211,-23,202,5,150,5],STEEL)
	plate([150,-29,201,-29,196,-21,155,-21],energy,0)
	plate([174,18,247,-22,226,35,189,53],paint,4)
	plate([194,18,237,-11,222,17],WHITE,0)

func _draw_boot():
	plate([8,93,48,84,72,128,44,160,13,139],NAVY,5)
	plate([20,119,60,110,75,129,64,157,23,155],SHADE,4)
	plate([27,126,56,117,64,129,47,144,27,139],paint)
	plate([20,143,55,150,78,138,91,161,84,173,25,173,15,164],STEEL,4)
	plate([25,151,51,156,79,149,82,160,28,162],WHITE,0)
	draw_line(Vector2(31,168),Vector2(78,168),INK,4)

func _draw_arm(energy: Color, side: int, origin: Vector2):
	var punch := sin(age*3.0)*side*6.0+travel*6
	plate([79,22,143,15,166,77,133,111,85,79],NAVY,6)
	joint(Vector2(136,71),25,GOLD)
	# Forward shoulder shell and recessed heat vents.
	plate([47,15,76,-9,149,-9,186,17,176,49,111,61,69,42],SHADE,5)
	plate([53,15,78,-5,147,-5,177,17,108,36],WHITE,0)
	plate([68,15,88,-4,147,-4,173,15,119,31,91,29],paint)
	plate([84,9,95,0,141,0,151,6],Color('fff3cf'),0)
	plate([110,37,178,21,171,42,122,52],INK)
	for i in 3:
		var p := Vector2(127+i*15,40-i*3)
		draw_line(p,p+Vector2(7,-8),energy,4,true)
	var offset := Vector2(side*(142+3*sin(age*3)),88+punch)
	draw_set_transform(origin + offset,side * 0.1,Vector2(side,1))
	_fist(energy)

func _fist(energy: Color):
	plate([-41,-13,-25,-31,29,-31,46,-8,39,40,5,56,-37,37],STEEL,5)
	plate([-38,-12,-23,-28,26,-28,41,-9,21,18,-23,18],paint,3)
	plate([-33,-11,-21,-23,21,-23,30,-16,-21,-16],WHITE,0)
	plate([-25,2,0,11,25,2,18,15,0,22,-19,15],GOLD,2)
	plate([-37,19,0,29,37,20,31,55,16,66,-21,66,-35,48],NAVY,4)
	for i in 3:
		var x := -28+i*19
		plate([x,35,x+15,35,x+15,56,x+11,61,x+3,61,x,57],SHADE,3)
		draw_line(Vector2(x+3,40),Vector2(x+12,40),WHITE,3)
	joint(Vector2(0,-6),14,energy)

func _draw_chest(energy: Color, progress: float):
	plate([-65,29,0,6,65,29,50,98,22,120,-22,120,-50,98],NAVY,5)
	for side in [-1,1]:
		var mirror := Vector2(side,1)
		var p := PackedVector2Array([Vector2(0,57),Vector2(58,14),Vector2(97,30),Vector2(76,69),Vector2(36,94),Vector2(0,84)])
		for i in p.size(): p[i] *= mirror
		draw_colored_polygon(p,WHITE)
		p.append(p[0])
		draw_polyline(p,INK,5,true)
		draw_line(Vector2(25,64)*mirror,Vector2(84,36)*mirror,paint,16,true)
		draw_line(Vector2(39,79)*mirror,Vector2(75,61)*mirror,STEEL,6,true)
	var core := Vector2(0,73)
	joint(core,35,NAVY)
	for i in 12:
		var a := i*TAU/12-PI/2
		draw_arc(core,29,a,a+0.41,10,GREEN if i < progress*12 else STEEL,5,true)
	draw_circle(core,19,energy)
	plate([-12,68,12,68,0,84],WHITE,2)

func _draw_helmet(energy: Color):
	plate([-48,0,-30,-21,30,-21,48,0,43,35,21,54,-21,54,-43,35],SHADE,5)
	plate([-42,0,-27,-17,27,-17,43,2,31,20,-32,20],WHITE,0)
	plate([-40,8,0,16,40,8,34,34,0,44,-34,34],INK)
	plate([-32,16,-6,23,-10,30,-28,27],energy,0)
	plate([32,16,6,23,10,30,28,27],energy,0)
	plate([-72,-25,-12,0,0,-16,12,0,72,-25,43,3,0,19,-43,3],GOLD,3)
	plate([0,-23,10,-6,0,12,-10,-6],paint)
	plate([-19,37,0,29,19,37,12,54,0,60,-12,54],WHITE,3)
	for i in [-1,0,1]: draw_line(Vector2(i*6,40),Vector2(i*6,49),NAVY,3)

func _draw_rail():
	var half := rail_width/2
	plate([-half,-15,-half+12,-30,half-12,-30,half,-15,half,14,half-12,29,-half+12,29,-half,14],NAVY,4)
	for side in [-1,1]:
		draw_line(Vector2(side*(half-9),-12),Vector2(side*(half-9),13),GOLD,5)
	var count := typed_prefix.length()
	for slot in word_layouts:
		var x := float(slot.x)
		var end: int = int(slot.start)+slot.text.length()
		var edge := GREEN if count >= end else (GOLD if count >= slot.start else STEEL)
		var rect := Rect2(x-5,-20,slot.w+10,40)
		draw_rect(rect,INK)
		draw_rect(rect,edge,false,2)
		for i in range(String(slot.text).length()):
			var ch := String(slot.text[i])
			var idx := int(slot.start)+i
			var width := font.get_string_size(ch,0,-1,line_font_size).x
			var color := GREEN if idx < count else (GOLD if idx == count else WHITE)
			draw_string(font,Vector2(x,line_font_size*0.35),ch,0,-1,line_font_size,color)
			if idx == count: draw_rect(Rect2(x,13,width,2),GOLD)
			x += width
		if end < sentence.length():
			draw_circle(Vector2(x+10,0),3,GOLD if count == end else (GREEN if count > end else STEEL))
	draw_string(font,Vector2(-half,-55),sentence_cn,HORIZONTAL_ALIGNMENT_CENTER,rail_width,19,Color('ffe4a1'))
