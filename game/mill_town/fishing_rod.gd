extends "res://old_boat/trail_props.gd"

## 一直画在原钓台上。转轴是木凳上的握把，鱼线两端锚定竿尖和浮子。
var tackle:=preload("res://mill_town/fishing_tackle.gd").new()
var action: Node
var detail:=0.0
var t:=0.0
var plank:=ColorRect.new()


func _init() -> void:
	super("rod")
	add_child(plank)
	add_child(tackle)


func _ready() -> void:
	var timber:=ShaderMaterial.new()
	timber.shader=preload("res://mill_town/pier_wood.gdshader")
	plank.material=timber
	plank.size=Vector2(238,184)
	plank.position=(Vector2(-98,-93)-position)/scale
	plank.scale=Vector2.ONE/scale
	plank.mouse_filter=Control.MOUSE_FILTER_IGNORE
	plank.show_behind_parent=true
	plank.hide()


func interact_local(state: Node,amount: float,time: float) -> void:
	action=state if amount>0 else null
	detail=amount
	plank.visible=detail>0
	plank.modulate.a=.94*detail
	t=time
	tackle.action=action
	tackle.t=t
	tackle.detail=detail
	queue_redraw()


func _draw() -> void:
	if detail>0:
		_grain()
		for j in 6:
			oval(-16,2,30-j*2,10-j,Color(WOOD,.065*detail))
			oval(24,2,24-j*2,8-j*.8,Color(DEEP,.083*detail))
	_stool()
	if detail>0: _enamel()


func _grain() -> void:
	# 三块踏板各有独立木纹和钉头；花丛仍由钓台自己绘制。
	draw_set_transform(-position/scale,0,Vector2.ONE/scale)
	for i in 3:
		var y: float=-91+i*56
		for x in [-78,117]:
			oval(x+1,y+33,4.3,3.1,Color(WOOD,detail*.27))
			oval(x,y+32,3.8,3.1,Color(BARK,detail*.8),.65,Color(LIGHT,detail*.8))
			oval(x,y+32,2.45,2.28,Color(Color("796556"),detail),.68,Color(WOOD,detail))
			line(Vector2(x-1,y+31),Vector2(x+.4,y+30.5),Color(PAPER,detail),.74)
			line(Vector2(x-1,y+33),Vector2(x+1,y+31),Color(DEEP,detail),.62)
		var k:=80-i*57
		arc_line([k-19,y+31,k-9,y+30,k-5,y+25,k+8,y+29,k+12,y+30,k+18,y+31,k+23,y+31],Color(BARK,.43*detail),.58)
		arc_line([k-12,y+35,k-3,y+38,k+2,y+35,k+17,y+33],Color(SNOW,.39*detail),.58)
	_flowers()
	draw_set_transform(Vector2.ZERO)


func _flowers() -> void:
	# 沿用远景花朵的根和茎长，近看才分出叶脉和每一瓣上的受光面。
	var base:=Vector2(-74,44)
	for i in 9:
		var v:=Vector2.from_angle(-PI*(i+1)/10.)*(14+int(abs(sin(i*23.+base.x))*20))
		var q:=base+v
		var n:=v.orthogonal().normalized()*6
		draw_polygon([base,base+v*.5+n,q,base+v*.5-n],[Color(Color("244c34"),detail),Color(MOSS,detail),Color(Color("ccda61"),detail),Color(SAGE,detail)])
		line(base,q,Color(LIGHT,.62*detail),.52)
		for j in [2,3,4]:
			line(base+v*j*.17,base+v*(j*.17+.11)+n*.46,Color(PAPER,.36*detail),.39)
		if i%3!=1: continue
		var c: Color=preload("res://mill_town/landscape_paint.gd").BLOSSOMS[i%4]
		for j in 5:
			var petal:=q+Vector2.from_angle(TAU*j/5.)*4.
			oval(petal.x,petal.y+.8,3.8,3.8,Color(c.darkened(.23),detail))
			oval(petal.x,petal.y-.34,3.5,3.3,Color(c,detail))
			oval(petal.x-1,petal.y-2,1.44,.72,Color(SNOW,.55*detail))
			line(q,petal,Color(RED,.44*detail),.61)
		oval(q.x,q.y,3,2.9,Color(GOLD,detail))
		for j in 7:
			var pollen:=q+Vector2.from_angle(TAU*j/7)*2
			oval(pollen.x,pollen.y,.61,.6,Color(PAPER,detail))


func _enamel() -> void:
	# 桶身用竖向金属反光带。内外两圈卷边夹住水线，水纹独立于桶沿。
	var bands:=[Color("39666b"),Color("73b2ae"),Color("b5d6bc"),Color("5e9998"),Color("467677"),Color("284d57"),Color("6c9892")]
	var steps:=[0.,.14,.23,.35,.62,.84,1.]
	for i in 6:
		var u: float=steps[i]
		var v: float=steps[i+1]
		var a:=Color(bands[i],detail)
		var b:=Color(bands[i+1],detail)
		draw_polygon([Vector2(3+38*u,-30),Vector2(3+38*v,-30),Vector2(7+30*v,-5+3*sin(PI*v)),Vector2(7+30*u,-5+3*sin(PI*u))],[a.darkened(.24),b.darkened(.24),b,a])
	oval(22,-31,21.8,8.7,Color(PAPER,detail),1.25,Color(DEEP,detail))
	oval(22,-31,19.2,6.85,Color(DEEP,detail))
	oval(22,-30,17.9,5.5,Color(Color("62a8a2"),detail))
	oval(22,-29.3,16.6,4.5,Color(Color("8ad0bf"),detail))
	arc_line([3,-29,7,-19,35,-18,42,-29],Color(DEEP,detail),1.1)
	arc_line([4,-29,8,-21,34,-20,41,-29],Color(SNOW,detail),1.14)
	arc_line([2,-30,-1,-62,46,-62,43,-31],Color(GOLD,detail),1.16)
	arc_line([14,-52,19,-54,26,-54,31,-52],Color(WOOD,detail),3.7)
	arc_line([14,-52,19,-54,26,-54,31,-52],Color(BARK,detail),2.2)
	line(Vector2(17,-53.4),Vector2(24,-53.8),Color(LIGHT,detail),.78)
	oval(22,-13,5.3,4.5,Color(PAPER,.74*detail),.62,Color(DEEP,detail))
	poly([18,-13,24,-15,26,-13,24,-11],Color(DEEP,detail),0)
	poly([18,-15,21,-13,18,-11],Color(DEEP,detail),0)
	oval(23.6,-13.3,.54,.54,Color(SNOW,detail))
	for x in [-35,4]:
		line(Vector2(x,-20),Vector2(x-1,-4),Color(BARK,detail*.67),1.)
		line(Vector2(x-2,-7),Vector2(x+2,-7),Color(WOOD,detail),1.5)
		line(Vector2(x-2,-8),Vector2(x+2,-8),Color(LIGHT,detail),.85)
	arc_line([29,-23,32,-18,30,-9,28,-3],Color(DEEP,.31*detail),4.1)
	arc_line([8,-9,13,-3,34,-5,37,-9],Color(PAPER,.65*detail),.84)
	arc_line([10,-29,16,-33,31,-32,35,-29],Color(SNOW,.62*detail),.74)
	line(Vector2(13,-29),Vector2(20+sin(t*3),-30),Color(SNOW,.95*detail),1.12)
	oval(28+sin(t*2)*3,-29,1.6,.7,Color(SNOW,.86*detail))
	for x in [3,41]: oval(x,-26,1.7,1.7,Color(GOLD,detail),.8,Color(DEEP,detail))
	for i in 4:
		arc_line([-39,-42+i*2,-27,-46+i*2,-14,-45+i*3,3,-42+i*2],Color(BARK,.45*detail),.6)
