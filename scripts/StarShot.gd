extends Node2D

var weapon := "PISTOL"
var age := 0.0

func _process(delta):
	age += delta
	queue_redraw()

func _draw():
	var gold := Color("ffbf46")
	var cyan := Color("57fff1")
	var white := Color("edffff")
	match weapon:
		"RIFLE":
			draw_line(Vector2(-36,0),Vector2(8,0),cyan,6)
			draw_line(Vector2(-11,0),Vector2(12,0),white,3)
		"SMG":
			for i in range(3):
				draw_line(Vector2(-i*11,-5),Vector2(5-i*11,5),Color("cd9aff"),5)
		"SHOTGUN":
			for side in [-1,0,1]:
				var p := Vector2(-absi(side)*9,side*11)
				draw_circle(p,6,gold)
				draw_circle(p,3,white)
		"SNIPER":
			draw_colored_polygon(PackedVector2Array([Vector2(-76,0),Vector2(5,-4),Vector2(27,0),Vector2(5,4)]),Color("adff57"))
			draw_arc(Vector2.ZERO,10,0,TAU,24,white,2)
		"ROCKET":
			draw_colored_polygon(PackedVector2Array([Vector2(-34,0),Vector2(-14,-6),Vector2(-18,-14),Vector2(7,-8),Vector2(20,0),Vector2(7,8),Vector2(-18,14),Vector2(-14,6)]),Color("ff6848"))
			draw_rect(Rect2(-12,-6,18,12),white)
			draw_line(Vector2(-26,0),Vector2(-12,0),gold,6)
		"GRENADE":
			draw_circle(Vector2.ZERO,14,Color("102241"))
			draw_arc(Vector2.ZERO,11,age*9,age*9+5,24,Color("ceff50"),5)
			draw_circle(Vector2.ZERO,5,gold)
		_:
			draw_colored_polygon(PackedVector2Array([Vector2(14,0),Vector2(-5,-8),Vector2(-14,0),Vector2(-5,8)]),cyan)
			draw_circle(Vector2.ZERO,4,white)
