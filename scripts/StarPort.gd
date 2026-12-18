extends Node2D

var clock := 0.0
var menu := false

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
	var center := r*Vector2(0.85,0.24)
	var radius := 169.0 if menu else 124.0
	draw_set_transform(center,-0.33,Vector2.ONE)
	draw_circle(Vector2.ZERO,radius+5,Color("356d9a"))
	draw_circle(Vector2.ZERO,radius,Color("254883"))
	draw_circle(Vector2(-17,9),radius-16,Color("173362"))
	for i in range(5):
		draw_circle(Vector2(-53+i*19,-59+i*i*3),9+i%3*5,Color("203e70"))
	draw_set_transform(center,-0.33,Vector2(1,0.18))
	for i in range(3): draw_arc(Vector2.ZERO,radius*1.52+9*i,-0.7,PI+0.7,80,Color("4083ad"),4,true)
	draw_set_transform(Vector2.ZERO)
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
