extends Node2D

var clock := 0.0
var menu := false
var combo_level := 0.0
var danger_level := 0.0
var wave_level := 1


func set_combat_state(combo: int, hp_ratio: float, wave: int) -> void:
	combo_level = clampf(float(combo) / 20.0, 0.0, 1.0)
	danger_level = 1.0 - clampf(hp_ratio, 0.0, 1.0)
	wave_level = maxi(wave, 1)
	queue_redraw()

func _process(delta):
	if not is_visible_in_tree() or get_tree().paused: return
	clock += delta
	queue_redraw()

func _draw():
	var r: Vector2 = get_parent().size
	if r.x < 1 or r.y < 1: return
	var themed := not menu and Global.run_theme != ""
	var dusk := Color("081934")
	draw_rect(Rect2(Vector2.ZERO,r),Color(dusk,0.44 if themed else 1.0))
	_draw_nebula(r, themed)
	var center := r*Vector2(0.85,0.24)
	var radius := 169.0 if menu else 124.0
	var wave_tint := Color("5889df").lerp(Color("c16dff"), fposmod(float(wave_level - 1) * 0.21, 1.0))
	var energy := wave_tint.lerp(Color("43dcff"), 0.52 + combo_level * 0.40).lerp(Color("ffc75b"), clampf(combo_level * 1.5, 0.0, 1.0)).lerp(Color("f35d9a"), maxf(combo_level - 0.65, 0.0) * 2.4)
	var danger_pulse := (0.5 + 0.5 * sin(clock * 4.2)) * danger_level * 0.12
	draw_circle(center, radius * 1.43, Color(energy, 0.035 + combo_level * 0.08 + danger_pulse))
	if not menu:
		for i in range(3):
			var beat := fposmod(clock * (0.26 + combo_level * 0.12) + float(i) / 3.0, 1.0)
			draw_arc(center, radius * (1.48 + beat * 0.68), 0.08 * TAU, 0.63 * TAU, 72, Color(energy, (0.11 + combo_level * 0.16) * (1.0 - beat)), 2.0 + combo_level * 3.0, true)
		if danger_level > 0.25:
			draw_rect(Rect2(Vector2.ZERO, r), Color(0.58, 0.04, 0.12, danger_pulse * 0.42), false, 13.0)
	draw_set_transform(center,-0.33,Vector2.ONE)
	draw_circle(Vector2.ZERO,radius+5,Color("356d9a"))
	draw_circle(Vector2.ZERO,radius,Color("254883"))
	draw_circle(Vector2(-17,9),radius-16,Color("173362"))
	for i in range(5):
		draw_circle(Vector2(-53+i*19,-59+i*i*3),9+i%3*5,Color("203e70"))
	# 行星极光与高光弧，让背景拥有柔和体积感，同时避开中央战斗阅读区。
	for i in range(7):
		var orbit := radius * (1.20 + i * 0.075)
		draw_arc(Vector2.ZERO, orbit, -0.92 + i * 0.035, 0.56 + i * 0.035, 72, Color(energy, 0.10 - i * 0.008 + combo_level * 0.12), 2.2 + combo_level * 2.0, true)
	draw_circle(Vector2(-radius * 0.30, -radius * 0.48), radius * 0.15, Color(0.55, 0.83, 1.0, 0.09))
	draw_set_transform(center,-0.33,Vector2(1,0.18))
	for i in range(3): draw_arc(Vector2.ZERO,radius*1.52+9*i,-0.7,PI+0.7,80,Color("4083ad"),4,true)
	draw_set_transform(Vector2.ZERO)
	_draw_flyby(r)
	for i in range(int(r.x/6)):
		var p := Vector2(fposmod(i*187.35,r.x),fposmod(i*317.5+clock*(3+i%4*4),r.y))
		var c := Color(0.56,0.83,1,0.19+i%4*0.09)
		draw_circle(p,1+i%3*0.55,c)
		if i%13 == 0:
			draw_line(p-Vector2(7,0),p+Vector2(7,0),c,2)
			draw_line(p-Vector2(0,8),p+Vector2(0,8),c,2)
	var floor_y := r.y-96
	for layer in range(2):
		for i in range(32):
			var x := r.x*i/32+layer*12
			var h := (80+i*73%219)*(0.26+1.1*pow(absf(i-16)/16,4))*(1-layer*0.4)
			var y := floor_y-h
			draw_rect(Rect2(x,y,r.x/32+1,h),Color("102952") if layer == 0 else Color("0a203d"))
			if i%4 == 0:
				draw_line(Vector2(x+10,y),Vector2(x+10,y-54),Color("23507a"),4)
				draw_circle(Vector2(x+10,y-54),4,Color("ff9661"))
			for j in range(int(h/29)):
				draw_rect(Rect2(x+6,y+12+j*24,16,4),Color("276088") if j%3 else Color("b5885a"))
	draw_rect(Rect2(0,floor_y,r.x,96),Color("133458"))
	for i in range(23):
		var x := i*r.x/22
		draw_line(Vector2(x,floor_y),Vector2(x+(i-11)*32,r.y),Color("071935"),5)
		draw_rect(Rect2(x,floor_y+6,30,5),Color("54d8ed"))
	draw_line(Vector2(0,floor_y+40),Vector2(r.x,floor_y+40),Color("266494"),3)
	for side in [-1,1]:
		draw_set_transform(Vector2(r.x/2,r.y),0,Vector2(side,1))
		draw_colored_polygon(PackedVector2Array([Vector2(0,0),Vector2(250,0),Vector2(154,-82),Vector2(0,-82)]),Color("071729"))
		for i in range(4): draw_line(Vector2(85+i*32,-20),Vector2(71+i*32,-37),Color("ffc658"),10)


func _draw_nebula(r: Vector2, themed: bool) -> void:
	var palette := Color(0.13, 0.48, 0.82, 0.055) if not themed else Color(0.28, 0.42, 0.76, 0.07)
	for cloud in range(4):
		var x := r.x * (0.12 + cloud * 0.26) + sin(clock * (0.06 + cloud * 0.012) + cloud) * 38.0
		var y := r.y * (0.17 + float(cloud % 2) * 0.28) + cos(clock * 0.05 + cloud) * 20.0
		var points := PackedVector2Array()
		for i in range(20):
			var angle := TAU * i / 20.0
			var wobble := 1.0 + sin(angle * 3.0 + cloud) * 0.17 + cos(angle * 5.0 + clock * 0.08) * 0.08
			points.append(Vector2(cos(angle) * 145.0 * wobble, sin(angle) * 56.0 * wobble))
		draw_set_transform(Vector2(x, y), -0.18 + cloud * 0.12, Vector2.ONE)
		draw_colored_polygon(points, palette)
	draw_set_transform(Vector2.ZERO)


func _draw_flyby(r: Vector2) -> void:
	var period := 13.0
	var phase := fposmod(clock / period, 1.0)
	var pos := Vector2(phase * (r.x + 140.0) - 70.0, r.y * (0.24 + 0.08 * sin(phase * TAU)))
	var c := Color(0.42, 0.84, 1.0, 0.50)
	draw_line(pos + Vector2(-46, 0), pos, Color(c, 0.08), 5.0)
	draw_line(pos + Vector2(-19, 0), pos + Vector2(11, 0), c, 2.0)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(18,0), pos + Vector2(-5,-5), pos + Vector2(-10,0), pos + Vector2(-5,5)]), Color(0.68, 0.92, 1.0, 0.75))
