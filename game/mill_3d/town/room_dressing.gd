extends RefCounted

## 陈设只靠后壁。最底下的柜脚到 y=214 为止，留出 y=224 以南的可走地板。
## 房屋按用途配套，柜上摆设和可操作的桌面分开，靠窗的一面略亮。
const Paint = preload("res://mill_3d/town/landscape_paint.gd")
const Craft = Paint.Craft
const Etch = preload("res://mill_3d/town/etching.gd")
const LEATHER := [Color("6d3932"),Color("285454"),Color("975432"),Color("7e6b3c"),Color("424c59")]
const JADE := Color("578582")
const CLAY := Color("b8643d")
const BRASS := Color("dbad65")
const BONE := Color("e6cea1")
const INK := Color("302027")
const BRIGHT := Color(1.35,1.24,1.11)
const LEFT := 103.
const RIGHT := 1177.
var p: Paint
var light := Color.WHITE


static func has_clock(house: String,upper: bool) -> bool:
	return (house=="02" and not upper) or (house=="06" and upper) or house=="17"


static func draw_room(room: Paint,house: String,upper: bool,lit: bool) -> void:
	var fit := new()
	fit.p = room
	fit.light = Color("b8b3c6") if lit else Color("fff8ed")
	fit._arrange(house,upper)


func _arrange(house: String,upper: bool) -> void:
	if has_clock(house,upper): _clock(LEFT)
	match house:
		"01":
			if upper:
				_rack(LEFT,"rope")
				_cupboard(RIGHT,"ledger")
				_chest("tools")
			else:
				_bundle(LEFT)
				_cupboard(RIGHT,"grain")
				_chest("grain")
		"02":
			if upper:
				_bundle(LEFT,true)
				_rack(RIGHT,"rope")
				_settle(JADE)
			else:
				_cupboard(RIGHT,"music")
				_chest("music")
		"03":
			_bundle(LEFT,true)
			_cupboard(RIGHT,"ledger")
			_chest("atlas")
		"05":
			if upper:
				_rack(LEFT,"linen")
				_cupboard(RIGHT,"letters")
				_settle(CLAY)
			else:
				_rack(LEFT,"kitchen")
				_bundle(RIGHT)
				_chest("baking")
				_shelf(920,1020,69)
				_jars(939,63,1.)
		"06":
			if upper:
				_rack(RIGHT,"linen")
				_chest("linen")
			else:
				_cupboard(LEFT,"letters")
				_bundle(RIGHT,true)
				_settle(Color("506b86"))
		"07":
			_rack(LEFT,"kitchen")
			_rack(RIGHT,"rope")
			_chest("supper")
		"12":
			_rack(LEFT,"tools")
			_cupboard(RIGHT,"dye")
			_chest("tools")
			_shelf(1012,1121,71)
			_jars(1032,65,1.06)
		"17":
			_cupboard(RIGHT,"ledger")
			_chest("ledger")


func _bundle(x: float,banner := false) -> void:
	p.halo(Vector2(x,101),Vector2(50,91),Color("31141ea6"))
	Craft.part(p,Craft.BANNER if banner else Craft.HERBS,Rect2(x-35,46,70,113),light,x>640.)
	if not banner: p.tack(x,49)


func _shelf(left: float,right: float,y: float) -> void:
	p.wash(Rect2(left,y,right-left,13),Color("3f201c81"),Color("36152300"))
	for x in [left+9,right-9]:
		Craft.beam(p,Vector2(x,y),Vector2(x,y+11),6,light)
	p.draw_polygon([Vector2(left+4,y-9),Vector2(right-4,y-9),Vector2(right,y-2),Vector2(left,y-2)],
		[Color("815032"),Color("986239"),Color("deac70"),Color("bd8051")])
	Craft.beam(p,Vector2(left,y),Vector2(right,y),6,BRIGHT*light)


static func glaze_surface(canvas: Paint,rect: Rect2,dye: Color) -> void:
	# 一道窄反光沿釉面、书脊或陶器的圆转处移动到左上侧。
	var hues := [dye.darkened(.52),dye,dye.lightened(.28),dye,dye.darkened(.3),dye.darkened(.57)]
	for j in 5:
		var a := rect.position+Vector2(rect.size.x*.2*j,0)
		var b := a+Vector2(rect.size.x*.2,0)
		var h := Vector2(0,rect.size.y)
		canvas.draw_polygon([a,b,b+h,a+h],[hues[j],hues[j+1],hues[j+1].darkened(.17),hues[j].darkened(.17)])


func _jar(x: float,y: float,w: float,h: float,dye: Color) -> void:
	var r := w*.5
	var glaze := dye*light
	p.halo(Vector2(x+2,y),Vector2(w,6),Color("1d1518dc"))
	p.oval(x,y-2,r-1,3,glaze.darkened(.42))
	glaze_surface(p,Rect2(x-r,y-h*.74,w,h*.74-2),glaze)
	p.oval(x,y-h*.74,r,h*.14,glaze)
	glaze_surface(p,Rect2(x-r*.55,y-h+2,r*1.1,h*.25),glaze)
	p.oval(x,y-h+2,r*.64,2.3,INK)
	p.oval(x,y-h+1,r*.63,2,BRASS*light)
	p.line(Vector2(x-r*.61,y-h*.65),Vector2(x-r*.61,y-h*.5),Color("fff9da92"),1.4)


func _jars(x: float,y: float,s: float) -> void:
	_jar(x,y,20*s,25*s,JADE)
	_jar(x+23*s,y,18*s,19*s,BONE)
	_jar(x+44*s,y,14*s,28*s,CLAY)


func _books(x: float,y: float,n: int) -> void:
	for i in n:
		var h := 24.+posmod(11*i+roundi(x),10)
		var dye: Color = LEATHER[(i+roundi(y))%LEATHER.size()]*light
		var r := Rect2(x+9*i,y-h,8.8,h)
		p.draw_rect(r.grow(.6),INK)
		glaze_surface(p,r,dye)
		for t in [r.position.y+4,y-3]:
			p.draw_line(Vector2(r.position.x+1,t),Vector2(r.end.x-1,t),BRASS*light,1.25)
		if i%3!=1: p.draw_rect(Rect2(r.position+Vector2(2,7),Vector2(4,6)),Color("e1c18895"))


func _drawer(face: Rect2) -> void:
	p.draw_rect(face.grow(1),INK)
	p.draw_texture_rect_region(Craft.sheet(Craft.SURFACES),face,Rect2(677,956,332,54),BRIGHT*light)
	p.draw_rect(face.grow(-2),Color("e8b5707c"),false,1.)
	var at := face.get_center()
	p.oval(at.x+1,at.y+1,5,3,INK)
	p.oval(at.x,at.y,4,2.5,BRASS*light)
	p.oval(at.x-1,at.y-1,1.6,.9,BONE)


func _cupboard(x: float,stock: String) -> void:
	var left := x-30.
	var right := x+30.
	p.halo(Vector2(x+3,195),Vector2(56,14),Color("211323c9"))
	p.draw_rect(Rect2(left,60,65,126),Color("23111c61"))
	p.wash(Rect2(left,61,60,119),Color("351d21"),Color("513329"))
	for xx in [left,right]:
		Craft.beam(p,Vector2(xx,59),Vector2(xx,195),7,light)
	for y in [60,101,142,185]:
		_shelf(left-3,right+3,y)
	for y in [148,166]: _drawer(Rect2(left+5,y,50,16))
	match stock:
		"grain","dye":
			_jars(left+13,96,.77)
			if stock=="grain":
				Craft.part(p,Craft.GRAIN,Rect2(left+13,104,31,33),light)
			else:
				_jar(left+18,137,22,24,Color("435993"))
				_jar(left+42,137,18,29,Color("9c4955"))
		_:
			_books(left+8,96,5)
			if stock in ["music","ledger"]: _books(left+11,137,4)
			else:
				for i in 4:
					p.wash(Rect2(x-20+i%2,131-5*i,39,4),BONE*light,Color("b48958"))
				p.draw_line(Vector2(x+2,115),Vector2(x+2,136),Color("893936"),3.)


func _rack(x: float,stock: String) -> void:
	_shelf(x-32,x+32,63)
	p.halo(Vector2(x+4,111),Vector2(44,77),Color("2d182090"))
	match stock:
		"kitchen":
			for i in 2:
				var u := x-13+i*28
				var v := 124.-i*19
				Craft.beam(p,Vector2(u,62),Vector2(u,v-14),5,light)
				p.tack(u,64)
				var metal := Color("ab663f") if i==0 else Color("86756a")
				p.oval(u,v+3,15,19,INK)
				p.oval(u,v,15,18,metal.darkened(.42),1.,BRASS)
				p.oval(u-2,v-2,12,15,metal*light)
				p.halo(Vector2(u-6,v-8),Vector2(8,9),Color("ffdb95d1"))
		"rope":
			p.tack(x,63)
			p.line(Vector2(x,63),Vector2(x,82),Color("854a35"),5)
			for i in 5:
				p.oval(x+i%2,112,26-2*i,34-i*2,Color.TRANSPARENT,3.,Color("65432e"))
				p.oval(x+i%2,111,26-2*i,34-i*2,Color.TRANSPARENT,1.6,BRASS*light)
			Craft.beam(p,Vector2(x-8,82),Vector2(x+8,82),10,light)
		"linen":
			for i in 3:
				var u := x-24+i*16
				var shade := [JADE,BONE,CLAY][i] as Color
				glaze_surface(p,Rect2(u,63,19,67-8*i),shade*light)
				p.draw_line(Vector2(u,123-8*i),Vector2(u+18,123-8*i),Color("ecd68a"),2.)
				p.tack(u+7,63)
		"tools":
			for i in 3:
				var u := x-20+i*20
				Craft.beam(p,Vector2(u,63),Vector2(u,124+6*i),6,light)
				p.tack(u,64)
				glaze_surface(p,Rect2(u-5,98+6*i,10,38),[CLAY,JADE,BRASS][i]*light)


func _clock(x: float) -> void:
	p.halo(Vector2(x+4,116),Vector2(48,91),Color("2916219f"))
	Craft.beam(p,Vector2(x,72),Vector2(x,160),43,light)
	p.draw_rect(Rect2(x-15,94,30,61),Color("2c1a22bc"))
	p.draw_line(Vector2(x,98),Vector2(x,139),BRASS*light,3.)
	p.oval(x,141,10,11,BRASS*light,2,INK)
	p.oval(x-3,138,4,4,BONE*light)
	for y in [55,158]: _shelf(x-31,x+31,y)
	p.oval(x,83,29,29,INK,1,BRASS)
	p.oval(x,82,25,25,BONE*light,1,BRASS)
	for i in 12:
		var d := Vector2.from_angle(TAU*i/12.)
		p.draw_line(Vector2(x,82)+d*19,Vector2(x,82)+d*23,INK,1.8,true)
	var t := float(p.get("flags").get("minute",540))
	for i in 2:
		var d := Vector2.from_angle(t*TAU/(60. if i==1 else 720.)-PI*.5)
		p.line(Vector2(x,82),Vector2(x,82)+d*(18. if i==1 else 12.),INK,1.7 if i else 3.)
	p.tack(x,82)


func _base() -> void:
	p.halo(Vector2(642,209),Vector2(164,17),Color("22111bbb"))
	for x in [543,737]: Craft.beam(p,Vector2(x,181),Vector2(x,214),13,light)
	Craft.beam(p,Vector2(537,195),Vector2(743,195),24,light)
	Craft.surface(p,[Vector2(545,172),Vector2(735,172),Vector2(750,183),Vector2(530,183)],
		Rect2(641,649,588,56),[light,light,BRIGHT*light,BRIGHT*light])
	Craft.beam(p,Vector2(530,184),Vector2(750,184),7,BRIGHT*light)
	for x in [543,737]: p.tack(x,195)


func _chest(stock: String) -> void:
	_base()
	var count := 4 if stock in ["ledger","letters","tools"] else 2
	for i in count: _drawer(Rect2(553+i*174./count,189,174./count-3,15))
	match stock:
		"baking":
			for i in 3:
				var x := 583+i*41
				p.halo(Vector2(x+1,178),Vector2(31,7),Color("251622c1"))
				Craft.part(p,Craft.LOAF,Rect2(x-21,154+i%2*3,43,25),light,i%2==0)
			_jar(701,177,21,28,JADE)
		"grain","supper":
			for i in 4:
				var x := 611+i*19
				p.oval(x,174,18,7,Color("6b4d30"),1.,INK)
				p.oval(x,171,18,6,BONE*light)
				p.oval(x,170,13,4,CLAY if stock=="supper" else BRASS)
		"music","atlas","ledger":
			_books(551,177,5)
			for i in 3:
				p.wash(Rect2(678+i%2*3,170-7*i,48,7),BONE*light,Color("a17a50"))
				p.draw_line(Vector2(677,176-7*i),Vector2(729,176-7*i),LEATHER[i],2)
		"tools":
			_jar(573,176,21,25,JADE)
			_jar(599,176,23,21,BONE)
			for i in 4:
				Craft.beam(p,Vector2(650,174-5*i),Vector2(717-i*6,174-5*i),5,BRIGHT*light)
		"linen":
			for i in 3:
				pillow(p,Vector2(640,173-i*9),53,8,LEATHER[i].lightened(.24)*light)


static func pillow(canvas: Paint,at: Vector2,w: float,h: float,dye: Color) -> void:
	canvas.halo(at+Vector2(2,h*.7),Vector2(w*1.52,h*.96),Color("23131ec9"))
	for i in 5:
		var k := i/4.
		var rect := Rect2(at-Vector2(w-k*4,h),Vector2(2*w-k*8,h*(2.-k*.71)))
		canvas.box(rect,dye.darkened(.45-.42*k),roundi(h*.72))
	canvas.halo(at-Vector2(w*.18,h*.65),Vector2(w*.79,h*.53),Color("ffefcf53"))
	canvas.draw_dashed_line(at+Vector2(-w+8,h*.33),at+Vector2(w-8,h*.33),Color("f6e2b282"),1.,3.2)


func _settle(dye: Color) -> void:
	_base()
	for x in [550,730]:
		Craft.beam(p,Vector2(x,189),Vector2(x,158),10,light)
		p.oval(x,159,7,5,BRASS*light,1.,INK)
	pillow(p,Vector2(640,176),82,9,dye*light)
