extends Node2D
var t:=0.0
func _process(d):
	t+=d
	queue_redraw()
func _draw():
	var r=get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO,r),Color('#071426'))
	for i in range(54):
		var x=fposmod(i*191.7+t*(4+i%5),r.x)
		var y=fposmod(i*83.1,r.y*0.78)
		draw_circle(Vector2(x,y),0.6+(i%3)*0.35,Color(0.47,0.77,0.98,0.3+(i%3)*0.12))
	draw_circle(Vector2(r.x*0.77,r.y*0.38),minf(r.x,r.y)*0.155,Color('#142c56'))
	draw_arc(Vector2(r.x*0.77,r.y*0.38),minf(r.x,r.y)*0.19,0,TAU,90,Color('#3678a9'),4)
	draw_circle(Vector2(r.x*0.77-minf(r.x,r.y)*0.04,r.y*0.35),minf(r.x,r.y)*0.035,Color('#24477b'))
	var floor_y=r.y-97
	draw_rect(Rect2(0,floor_y,r.x,97),Color('#102747'))
	for i in range(13):
		var x=i*r.x/12.0
		draw_line(Vector2(x,floor_y+4),Vector2(x+30,r.y),Color(0.18,0.56,0.71,0.28),1)
	draw_line(Vector2(0,floor_y),Vector2(r.x,floor_y),Color('#35c6d0'),3)
	draw_rect(Rect2(r.x*0.34,floor_y+35,r.x*0.32,3),Color(0.33,0.78,0.93,0.48))
