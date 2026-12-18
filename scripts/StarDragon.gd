extends Node2D

const INK = Color('#07132d')
const ICE = Color('#affaff')
const GOLD = Color('#ffc451')
const STEEL = Color('#5275ae')
const DARK = Color('#233964')
var age := 0.0
var stage := 0
var count := 1
var giant := false
var fracture := 1.0
var collapse := -1.0
var kick := 0.0

func sync(e) -> void:
	giant = e.mega_boss
	count = maxi(1,e.boss_words.size())
	if stage < e.boss_word_index:
		fracture = 0
	stage = e.boss_word_index
	var arena = e.get_parent()
	if not arena is Control: return
	var k := minf(2.32 if giant else 1.35, arena.size.x * (0.72 if giant else 0.44)/444.0)
	scale = Vector2.ONE*k
	# Keep the visual rig inside the safe area, never change movement or timers.
	var center := clampf(e.position.y, (144 if giant else 75)+108*k, arena.size.y-266-95*k)
	position.y = center-e.position.y
	var label = e.get_node('WordLabel')
	label.size = Vector2(420, 125)
	label.position = Vector2(-210,position.y+93*k)
	e.emoji_body.visible = false

func finish() -> void:
	var arena = get_parent().get_parent()
	reparent(arena,true)
	collapse = 0.0
	fracture = 0.0

func _process(dt):
	if get_tree().paused: return
	age += dt
	kick = maxf(0,kick-dt*6)
	fracture += dt*2.2
	if collapse >= 0:
		collapse += dt*1.45
		modulate.a = maxf(0,1-collapse*collapse)
		if collapse >= 1: queue_free()
	if get_parent().has_method("typed_kill") and collapse < 0:
		sync(get_parent())
	queue_redraw()

func plate(coords:Array,c:Color,w:=4.0):
	var p := PackedVector2Array()
	for i in range(0,coords.size(),2): p.append(Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(p,c)
	p.append(p[0])
	if w>0: draw_polyline(p,INK,w,true)

func _draw():
	var open := 1.0-pow(1.0-minf(age/0.74,1),3)
	var out := maxf(collapse,0)
	var lift := sin(age*2.6)*3+18*(1-open)-kick*5+out*34
	var flame := Color('#ff6761') if giant else Color('#37eadd')
	var n := maxi(count-1,1)
	if giant:
		for i in range(12):
			var a := i*TAU/12+age*0.24
			draw_arc(Vector2.ZERO, 96+out*64,a,a+0.35,16,Color('ffb25572'),2,true)
			draw_circle(Vector2.from_angle(a)*96,2,GOLD)
		# Secondary swept blade array behind primary wing spars.
		for s in [-1,1]:
			draw_set_transform(Vector2(42*s,lift),s*(0.6*(1-open)+out),Vector2(s*open,1))
			for j in range(3):
				var x := 157-j*29
				var y := 12+j*25
				plate([4,-22,x,-46+j*20,x-29,y,47,y-13,20,10],Color('533c89'),5)
				plate([53,y-28,x-9,y-44,x-32,y-6],flame,0)
				plate([52,y-22,x-35,y-5,64,y-10],GOLD,0)
	for s in [-1,1]:
		var side := Vector2(s,1)
		draw_set_transform(Vector2(s*(33+out*70),lift),s*(0.36*(1-open)+sin(age*2)*0.055+out),Vector2(s*(0.34+0.66*open),1))
		plate([0,-8,56,-61,174,-88,133,-28,154,-29,112,17,84,14,47,52,9,24],DARK,6)
		for j in range(3):
			var x := 15+j*32
			var y := 47-j*27
			plate([x,-14-j*13,x+64,-41-j*15,x+38,y-6,x+19,y-12,x+6,y],STEEL)
			plate([x+13,-9-j*13,x+50,-31-j*15,x+13,y-12],flame,0)
		plate([-5,-9,48,-68,178,-88,125,-53,62,-40,17,8],GOLD if giant else STEEL,5)
		plate([9,-11,53,-63,148,-80,60,-54],ICE,0)
		plate([53,-64,174,-88,124,-63,65,-48],Color('fff4c1') if giant else ICE,0)
		for t in range(3):
			var b := 73+t*24
			plate([b,-42-t*5,b+17,-46-t*5,b+6,-26-t*5],INK,2)
			draw_circle(Vector2(b+7,-39-t*5),3,flame)
		if giant and stage < n:
			plate([34,-19,121,-37,98,-15,55,7],Color('#905baf'))
			plate([49,-16,110,-31,80,-17],GOLD,0)
		draw_set_transform(Vector2(0,lift),0,side)
		plate([2,-12,58,-19,67,25,24,66,0,77],DARK)
		plate([34,12,65,-5,99,22,84,47,54,40],STEEL)
		for j in range(3):
			var a := 56+j*14
			plate([a,33,a+15,30,a+14,49,a+2,62-j*3,a+5,47],Color('#c5deef'),3)
		if stage*2 < n:
			plate([28,-6,58,-39,94,-30,109,3,72,-4,52,17],STEEL,5)
			plate([46,-14,61,-34,91,-27,67,-25],ICE,0)
			plate([66,-22,92,-24,104,-1,82,-10],GOLD if giant else DARK,0)
		else: plate([49,-4,70,-19,66,-6,83,-10,75,6,55,11],DARK)
		draw_circle(Vector2(71,18),12,INK)
		draw_circle(Vector2(71,18),7,GOLD)
	draw_set_transform(Vector2(0,lift),0,Vector2.ONE)
	var core := Vector2(0,40)
	draw_circle(core,31,INK)
	draw_arc(core,25,0,TAU,36,GOLD,4,true)
	draw_circle(core,13+sin(age*5)*2+stage*5.0/n,flame)
	if stage >= n:
		for j in range(6):
			var a := j*TAU/6+age*2
			draw_arc(core,21,a,a+0.62,10,ICE,3,true)
	plate([0,27,9,40,0,53,-9,40],ICE,0)
	for j in range(n):
		var y := 15+52.0*j/n
		var h := 52.0/n
		if j>=stage:
			plate([-35,y,0,y+6,35,y,29,y+h,0,y+h+6,-29,y+h],STEEL if j%2==0 else DARK,3)
			draw_line(Vector2(-22,y+4),Vector2(0,y+9),ICE,2)
			draw_line(Vector2(0,y+9),Vector2(25,y+4),GOLD,2)
			for s in [-1,1]: draw_circle(Vector2(s*27,y+h/2),2,INK)
		else: draw_line(Vector2(-33,y),Vector2(-26,y+6),flame,3)
	for s in [-1,1]:
		draw_set_transform(Vector2(0,lift-3*sin(age*3)),0,Vector2(s,1))
		plate([12,-46,43,-59,67,-85,58,-46,27,-20],GOLD)
		plate([28,-47,57,-69,51,-49,33,-33],Color('fff6bd'),0)
		plate([18,-21,57,-29,39,-6,51,3,18,11],STEEL)
		plate([31,-15,48,-23,32,-3],ICE,0)
		if giant: plate([4,-52,24,-89,29,-54,12,-32],flame)
	draw_set_transform(Vector2(0,lift-3*sin(age*3)),0,Vector2.ONE)
	plate([-39,-38,-21,-57,0,-65,21,-57,39,-38,27,0,0,17,-27,0],DARK,5)
	plate([-35,-41,0,-66,35,-41,0,-27],STEEL)
	plate([-11,-51,0,-76,11,-51,0,-24],GOLD)
	for s in [-1,1]:
		draw_set_transform(Vector2(0,lift-3*sin(age*3)),0,Vector2(s,1))
		plate([4,-23,34,-35,24,-13,9,-12],flame,3)
		draw_line(Vector2(11,-19),Vector2(25,-25),ICE,4)
		plate([7,-29,42,-48,32,-35,10,-24],GOLD if giant else ICE,2)
		draw_circle(Vector2(19,-21),3,Color.WHITE)
		plate([10,4,22,0,16,19],ICE,3)
	draw_set_transform(Vector2(0,lift),0,Vector2.ONE)
	plate([-23,-5,0,-18,23,-5,16,9,0,15,-16,9],STEEL)
	for s in [-1,1]: draw_circle(Vector2(s*10,-2),3,INK)
	for i in range(n):
		draw_rect(Rect2((i-n*0.5)*18,76,15,5),GOLD if i>=stage else DARK)
	if fracture<1:
		draw_arc(core,32+fracture*52,0,TAU,48,Color(1,0.78,0.3,1-fracture),3,true)
		for i in range(12):
			var v := Vector2.RIGHT.rotated(i*TAU/12)
			draw_set_transform(core+v*fracture*(100+i*5),i+fracture*6,Vector2.ONE*(1-fracture))
			plate([-11,-6,13,-4,-2,12],GOLD if i%3==0 else ICE,2)
