extends Node2D
var weapon:="pistol"
var age:=0.0
func _ready():
	rotation = PI / 2.0
	queue_redraw()
func _process(d):
	age+=d
	queue_redraw()
func _draw():
	var c=Color('#43f3ea')
	match weapon.to_lower():
		"laser","beam":
			c=Color('#69f6ff'); draw_line(Vector2(0,24),Vector2(0,-34),Color(0.22,0.9,1,0.28),18); draw_line(Vector2(0,19),Vector2(0,-30),c,7); draw_line(Vector2(0,15),Vector2(0,-24),Color.WHITE,2)
		"rocket","missile":
			c=Color('#ffb844'); draw_colored_polygon(PackedVector2Array([Vector2(0,-18),Vector2(8,-7),Vector2(6,12),Vector2(0,17),Vector2(-6,12),Vector2(-8,-7)]),Color('#dceafa')); draw_colored_polygon(PackedVector2Array([Vector2(-6,6),Vector2(-15,14),Vector2(-6,12),Vector2(0,25),Vector2(6,12),Vector2(15,14),Vector2(6,6)]),c); draw_arc(Vector2.ZERO,8,0,TAU,20,Color('#243d5f'),2)
		"spread","shotgun":
			c=Color('#ffd56b')
			for i in range(3):
				draw_circle(Vector2((i-1)*9,0),5,c)
				draw_circle(Vector2((i-1)*9,-1),2,Color.WHITE)
		"plasma","orb":
			c=Color('#b77bff'); draw_circle(Vector2.ZERO,12,Color(0.55,0.25,0.95,0.3)); draw_circle(Vector2.ZERO,7,c); draw_circle(Vector2(-2,-3),2,Color.WHITE)
		"railgun","rail":
			c=Color('#ff6d8a'); draw_rect(Rect2(-3,-23,6,46),c); draw_line(Vector2(-9,18),Vector2(9,-18),Color.WHITE,2)
		"ice":
			c=Color('#9ee9ff'); draw_colored_polygon(PackedVector2Array([Vector2(0,-15),Vector2(10,-4),Vector2(0,15),Vector2(-10,-4)]),c); draw_line(Vector2(-6,-4),Vector2(6,-4),Color.WHITE,2)
		"drone":
			c=Color('#8aff9d'); draw_circle(Vector2.ZERO,8,c); draw_arc(Vector2.ZERO,14,age*5,age*5+4,24,Color('#c8ffb2'),2)
		_:
			draw_colored_polygon(PackedVector2Array([Vector2(0,-13),Vector2(7,4),Vector2(0,10),Vector2(-7,4)]),c); draw_line(Vector2(0,-8),Vector2(0,5),Color.WHITE,2)
