extends "res://old_boat/ink.gd"

## 同一套暖木、深蓝和黄铜用于门窗、铺面和河上设施。尺度均用场景像素。
const Craft = preload("res://mill_3d/town/art/craft.gd")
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
	if w >= 6:
		var tint := Color(1.35,1.3,1.2).lerp(c,.35) if c==HONEY else Color.WHITE.lerp(c,.42)
		Craft.beam(self,a,b,w,tint)
		return
	var n := (b-a).normalized().orthogonal()
	if n.dot(Vector2(-0.7,-1)) < 0: n = -n
	draw_line(a,b,WOOD,w+3,true)
	draw_line(a,b,c,w,true)
	draw_line(a+n*w*0.32,b+n*w*0.32,c.lightened(0.36),w*0.19,true)
	draw_line(a-n*w*0.31,b-n*w*0.31,c.darkened(0.25),w*0.26,true)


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
	halo(Vector2(x+9,y+2),Vector2(46,12),Color("231323c8"))
	halo(Vector2(x,y),Vector2(27,4),Color("23161cfa"))
	Craft.part(self,Craft.POT,Rect2(x-30,y-62,60,64),Color("e7decc"),hue%2==1)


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
	halo(Vector2(x+3,y+10),Vector2(17,5),Color("220e1de3"))
	oval(x+1,y+1,11,10,c.darkened(.45),.8,WOOD)
	oval(x,y,10.5,9.4,c.darkened(.18))
	halo(Vector2(x-3,y-2),Vector2(12,11),c.lightened(.18))
	arc_line([x+6,y+6,x+4,y+8,x,y+10,x-5,y+7],Color("f2a2506b"),1.2)
	oval(x-4,y-4,2,1.4,Color("fff2a6be"))
	oval(x,y-7,3,1.6,c.darkened(.44))
	draw_line(Vector2(x,y-6),Vector2(x+2,y-13),WOOD,1.8,true)
	draw_polygon([Vector2(x+1,y-10),Vector2(x+6,y-14),Vector2(x+12,y-14),Vector2(x+8,y-9)],
		[Color("2f4d34"),GRASS,Color("b7c950"),Color("526c3c")])


func bag(x: float,y: float,factor := 1.,mirror := false) -> void:
	halo(Vector2(x+9,y),Vector2(57,14)*factor,Color("2a1828cf"))
	halo(Vector2(x,y),Vector2(44,5)*factor,Color("231820f5"))
	var extent := Vector2(62,68)*factor
	Craft.part(self,Craft.GRAIN,Rect2(x-extent.x*.5,y-extent.y+1,extent.x,extent.y),Color("e2d1ba") if mirror else Color("f2e2c9"),mirror)


func bell(x: float,y: float,c := GOLD) -> void:
	Craft.part(self,Craft.BELL,Rect2(x-21,y-24,42,55),Color.WHITE.lerp(c,.39))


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
	halo(Vector2(3,8),Vector2(42,11),Color("321321c0"))
	Craft.part(self,Craft.LOAF,Rect2(-30,-21,60,35))
	draw_set_transform(Vector2.ZERO)


func wheel(x: float,y: float,r: float,n := 10) -> void:
	var at := Vector2(x,y)
	for i in n:
		var u := Vector2.from_angle(TAU*i/n)
		timber(at,at+u*r,clampf(r*0.1,4,16),HONEY)
	for band in [[r+3,Color("382730"),12],[r,Color("885132"),9],[r-4,Color("472a21"),2],[r+2,Color("bc7e46"),2]]:
		draw_arc(at,band[0],0,TAU,96,band[1],band[2],true)
	draw_arc(at,r+4,3.,5.48,32,Color("f6d99a"),1.3,true)
	for i in n:
		var pt:=at+Vector2.from_angle(TAU*i/n)*r
		oval(pt.x,pt.y,2.2,2.2,Color("5f352f"))
		oval(pt.x-.6,pt.y-.5,1.25,1.25,Color("e8bc72"))
	oval(x,y,r*0.22+3,r*0.22+3,Color("99572e"),1.6,DARK)
	oval(x,y,r*0.13+2,r*0.13+2,Color("55322c"),1.5,Color("c59354"))
	tack(x,y)
