extends "res://old_boat/ink.gd"

## 同一套暖木、深蓝和黄铜用于门窗、铺面和河上设施。尺度均用场景像素。
const OAK := Color("a45d3d")
const GOLD := Color("f2b552")
const HONEY := Color("db914e")
const SUN := Color("ffdf96")
const CREAM := Color("fff1c7")
const DARK := Color("493131")
const BLUE := Color("304c60")
const SEA := Color("368681")
const JADE := Color("72bca2")
const RUST := Color("c35139")
const GRASS := Color("719842")
const SHADE := Color("412c4540")
const STONE := Color("9f8a7e")
const BLOSSOMS := [Color("f7725a"),Color("ffd05f"),Color("f9f2cc"),Color("fb9a9e")]


func slab(x: float,y: float,w: float,h: float,c: Color,edge := WOOD,weight := 2.4) -> void:
	var r := Rect2(x,y,w,h)
	draw_rect(r,c)
	if weight > 0: draw_rect(r,edge,false,weight,true)


func wash(r: Rect2,a: Color,b: Color) -> void:
	draw_polygon([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)],[a,a,b,b])


func timber(a: Vector2,b: Vector2,w := 14.0,c := HONEY) -> void:
	var n := (b-a).normalized().orthogonal()
	if n.dot(Vector2(-0.7,-1)) < 0: n = -n
	draw_line(a,b,WOOD,w+3,true)
	draw_line(a,b,c,w,true)
	draw_line(a+n*w*0.32,b+n*w*0.32,c.lightened(0.36),w*0.19,true)
	draw_line(a-n*w*0.31,b-n*w*0.31,c.darkened(0.25),w*0.26,true)
	if w > 10:
		draw_line(a.lerp(b,0.28),a.lerp(b,0.77)+n*1.4,c.darkened(0.18),1.7,true)


func tack(x: float,y: float) -> void:
	draw_circle(Vector2(x,y),3.5,DARK,true,-1,true)
	draw_circle(Vector2(x-0.6,y-1),1.9,SUN,true,-1,true)


func stair(x: float,y: float,w: float) -> void:
	for i in 3:
		var half := w*0.5+7*i
		slab(x-half,y+i*9,half*2,13,Color("ab8a72"),Color("765747"),1.7)
		slab(x-half,y+i*9,half*2,7,Color("ebcc97"),WOOD,0)
		draw_line(Vector2(x-half,y+9*i),Vector2(x+half,y+9*i),CREAM,1.6)


func pot(x: float,y: float,hue := 0) -> void:
	oval(x+5,y,23,7,SHADE)
	poly([x-18,y-26,x+18,y-26,x+12,y,x-12,y],RUST,2)
	slab(x-20,y-30,40,9,HONEY)
	sprig(Vector2(x,y-28),hue)


func sprig(p: Vector2,hue: int) -> void:
	for i in 9:
		var v := Vector2.from_angle(-PI*(i+1)/10.0)*(14+int(abs(sin(i*23.0+p.x)) * 20))
		var q := p+v
		var n := v.orthogonal().normalized()*6
		draw_polygon([p,p+v*0.5+n,q,p+v*0.5-n],[Color("36563b"),GRASS,Color("c5cf56"),Color("92b246")])
		if i%3 == 1 and hue >= 0:
			for j in 5:
				draw_circle(q+Vector2.from_angle(TAU*j/5.0)*4,3.7,BLOSSOMS[(i+hue)%4],true,-1,true)
			draw_circle(q,2.8,SUN)


func fruit(x: float,y: float,c := RUST) -> void:
	oval(x+1,y+2,11,10,c.darkened(0.24),1.6,WOOD)
	oval(x-1,y,9,9,c)
	oval(x-4,y-3,3,2,Color("fff2a6c0"))
	draw_line(Vector2(x,y-6),Vector2(x+2,y-13),WOOD,2.4,true)
	oval(x+6,y-10,5,2.5,GRASS)


func bag(x: float,y: float) -> void:
	halo(Vector2(x+7,y-2),Vector2(61,16),Color("392332ad"))
	draw_set_transform(Vector2(x,y))
	curve([-29,-2,-41,-19,-19,-36,-14,-48,-14,-53,-22,-59,-20,-64,-5,-61,6,-67,16,-63,
		18,-59,10,-48,12,-45,16,-34,42,-10,25,-1,10,5,-18,4,-29,-2],Color("eabb7c"),2.3)
	arc_line([-15,-49,-8,-47,7,-46,14,-49],OAK,4)
	arc_line([-13,-42,-19,-33,-30,-19,-25,-10],SUN,4)
	arc_line([10,-41,18,-24,23,-19,20,-12],HONEY,3)
	for i in 3:
		oval(-7+i*6,-23-(i%2)*6,3,4,WOOD)
	draw_set_transform(Vector2.ZERO)


func bell(x: float,y: float,c := GOLD) -> void:
	draw_set_transform(Vector2(x,y))
	oval(0,24,6,8,HONEY,2)
	curve([-23,18,-7,8,-23,-19,0,-20,23,-19,7,8,23,18,15,25,-14,25,-23,18],c,2.8)
	arc_line([-10,7,-9,2,-12,-8,-5,-12],CREAM,3)
	arc_line([-20,16,-7,13,8,13,20,16],WOOD,2)
	draw_set_transform(Vector2.ZERO)


static var _fuzz: GradientTexture2D


func halo(at: Vector2,radii: Vector2,c := Color("ffb64780")) -> void:
	if not _fuzz:
		var ramp := Gradient.new()
		ramp.offsets = [0,0.18,0.5,0.8,1.0]
		ramp.colors = [Color.WHITE,Color("ffffff9c"),Color("ffffff39"),Color("ffffff07"),Color("ffffff00")]
		_fuzz = GradientTexture2D.new()
		_fuzz.gradient = ramp
		_fuzz.width = 192
		_fuzz.height = 192
		_fuzz.fill = GradientTexture2D.FILL_RADIAL
		_fuzz.fill_from = Vector2(0.5,0.5)
		_fuzz.fill_to = Vector2(1,0.5)
	draw_texture_rect(_fuzz,Rect2(at-radii,2*radii),false,c)


func awning(x: float,y: float,w: float,c: Color) -> void:
	# 斜撑上绷紧帆布，檐口交替垂下两色圆边布瓣。
	var count := 2*floori(w/74)+1
	for i in count:
		var tint := c if i%2==0 else CREAM
		var a := x+w*(float(i)/count-0.5)
		var b := a+w/count
		var u := x+(a-x)*0.88
		var v := x+(b-x)*0.88
		draw_polygon([Vector2(u,y-50),Vector2(v,y-50),Vector2(b,y),Vector2(a,y)],
			[tint.darkened(0.12),tint,tint.darkened(0.06),tint.lightened(0.2)])
		draw_line(Vector2(a,y),Vector2(u,y-50),Color("55353758"),1.6,true)
		curve([a,y,a,y+25,b,y+25,b,y,b,y-3,a,y-3,a,y],tint.darkened(0.12),1.8,WOOD)
		arc_line([a+4,y+4,a+7,y+18,b-7,y+18,b-4,y+4],SUN,2)
	timber(Vector2(x-w*0.45,y-50),Vector2(x+w*0.45,y-50),6,OAK)


func loaf(x: float,y: float,tilt := 0.0) -> void:
	draw_set_transform(Vector2(x,y),tilt)
	curve([-27,7,-38,-21,28,-28,30,4,24,15,-19,13,-27,7],GOLD,2.4,WOOD)
	arc_line([-21,5,-2,11,21,8,25,3],Color("d27932"),4)
	for i in 3:
		arc_line([-17+i*12,-10,-12+i*12,-10,-11+i*12,-6,-10+i*12,-3],CREAM,3.5)
	draw_set_transform(Vector2.ZERO)


func wheel(x: float,y: float,r: float,n := 10) -> void:
	var at := Vector2(x,y)
	for i in n:
		var u := Vector2.from_angle(TAU*i/n)
		timber(at,at+u*r,clampf(r*0.1,4,16),HONEY)
	for band in [[r+3,WOOD,12],[r,HONEY,9],[r-4,OAK,3],[r+2,SUN,2]]:
		draw_arc(at,band[0],0,TAU,96,band[1],band[2],true)
	oval(x,y,r*0.22+3,r*0.22+3,OAK,2)
	oval(x,y,r*0.13+2,r*0.13+2,GOLD,2)
	tack(x,y)
