extends "res://old_boat/story_trim.gd"

## 河岸的纸船、浅滩与花坡。花蝶跟着实际头骨，不夺走控制权。
const Plan = preload("res://mill_town/plan.gd")
const Party = preload("res://old_boat/party.gd")
var plan: Plan
var flags := {}
var party: Party
var pollen := Node2D.new()
var _bloom := PackedVector2Array()
var _swarm := PackedVector2Array()
var _velocity := PackedVector2Array()
var t := 0.0
var on_leaf := false
var _rest := false
var _wing := Node2D.new()
var _local: Node
var _detail:=0.
var _anchors: Dictionary={}
static var _glow: GradientTexture2D
const BEADS := [GOLD,Color("58b5e2"),CORAL]


func interact_local(action: Node,amount: float,time: float) -> void:
	_local=action if amount>0 else null
	_detail=amount
	t=time
	queue_redraw()


func setup(data: Plan,progress: Dictionary,team: Party) -> void:
	plan=data
	flags=progress
	party=team
	for key in ["boat","yellow","blue","red"]: _anchors[key]=plan.waterside(key)
	var rng:=RandomNumberGenerator.new()
	rng.seed=185
	for i in 260:
		var p:=plan.stop("flowers")+Vector2.from_angle(rng.randf_range(0,TAU))*Vector2(305,137)*sqrt(rng.randf())
		_bloom.append(p)
	add_child(pollen)
	pollen.draw.connect(_flowers)
	for i in 14:
		_swarm.append(_bloom[i*17]-Vector2(0,35))
		_velocity.append(Vector2.ZERO)
	add_child(_wing)
	_wing.z_index=1000
	_wing.draw.connect(_flutter)


func _flowers() -> void:
	for i in _bloom.size():
		var at:=_bloom[i]
		var wave:=sin(t*2.1-at.x*.024-at.y*.045)
		var head:=at+Vector2(6*sin(i*7)+4*wave,-14-i%11+wave)
		for friend in party.actors:
			var d:=at-friend.position
			if d.length_squared()<2304:
				head+=Vector2(d.x*.68,9)*(1.-smoothstep(0,48,d.length()))
		pollen.draw_line(at,head,Color("58753a"),1.6)
		var color: Color = [Color("fffbec"),Color("ffd979"),Color("fff3ec"),Color("eac7da")][i%4]
		for j in 5:
			pollen.draw_circle(head+Vector2.from_angle(j*TAU/5+i)*Vector2(3.4,2.6),2.8,color)
		pollen.draw_circle(head,1.8,Color("ee953c"))


func advance(delta: float,time: float) -> void:
	t=time
	var dist: Vector2=(party.leader.position-plan.stop("flowers"))/Vector2(300,173)
	_rest=dist.length()<=1 and party.still>1.25
	on_leaf=false
	queue_redraw()
	if dist.length()>8: return
	if dist.length()<4: pollen.queue_redraw()
	for i in _swarm.size():
		var p:=_swarm[i]
		var target:=_bloom[(17*i+int(t*.26)*21)%_bloom.size()]+Vector2(sin(t+i)*22,-28+cos(t*2+i)*12)
		var perch:=_rest and i==0
		if perch: target=to_local(party.actors[4].head.to_global(Vector2(0,-111)))
		var force:=(target-p).limit_length(114)*11.0
		if not perch:
			for actor in party.actors:
				var offset:=p-actor.position+Vector2(0,35)
				if offset.length()<114: force+=(offset.normalized()+Vector2.UP)*1500*(1-smoothstep(7,114,offset.length()))
		_velocity[i]=(_velocity[i]+force*delta)*exp(-delta*4.6)
		_swarm[i]+=_velocity[i]*delta
		if perch and p.distance_to(target)<6: on_leaf=true
	_wing.queue_redraw()


func _flutter() -> void:
	for i in _swarm.size():
		var p:=_swarm[i]
		var size_x:=0.25+0.75*absf(cos(t*(3.0 if on_leaf and i==0 else 14.0)+i))
		var color: Color=[Color("ff9a9d"),Color("ffe997"),Color("effffc")][i%3]
		for side in [-1,1]:
			_wing.draw_set_transform(p,clampf(_velocity[i].x*.002,-.45,.45),Vector2(size_x*side,1))
			_wing.draw_colored_polygon([Vector2(0,1),Vector2(5,-7),Vector2(11,-8),Vector2(10,-2),Vector2(5,1),Vector2(7,5),Vector2(4,6)],color)
		_wing.draw_set_transform(p)
		_wing.draw_line(Vector2(0,-3),Vector2(0,4),COCOA,1.8)


func _draw() -> void:
	if not plan: return
	var close: bool=_local!=null and _local.id=="boat"
	var p: Vector2=_anchors.boat+Vector2(0,6*sin(t*2))
	draw_set_transform(_anchors.boat)
	for i in 9:
		var base:=Vector2(67+i*4,29+i*3)
		_reed(base,base+Vector2(-8+4*i+6*sin(t+i*.28),-57-i*5),i,close)
	draw_set_transform(p,sin(t*2)*0.055)
	if close:
		_rings(Vector2(0,16),61)
		_light(Vector2(2,18),Vector2(63,16),Color("184461ab"))
		for j in 7:
			var x:=-28+j*8+1.9*sin(t*3.2+j)
			var y:=19+j%3*2.2
			line(Vector2(x,y),Vector2(x+8+sin(j+t)*3,y),Color(GOLD,.35*_detail),1.6)
	oval(0,13,48,8,Color("355c6344"))
	poly([-28,1,-6,-32,18,-4,45,-11,24,11,-32,11,-45,-14],Color("fff3c5"),1.6)
	if close: _fold()
	poly([-45,-14,-3,-1,45,-11,25,17,-28,17],Color("d69057"),2)
	if close:
		_hull()
	for i in 3:
		var at:=Vector2(-14+i*14,6)
		if close:
			oval(at.x,6.4,5.2,5.2,Color(GILT,_detail),.52,Color(BRASS,_detail))
		oval(at.x,6,4,4,WOOD,1)
		if close:
			oval(at.x+.2,6.7,3.45,3,Color("2c5e65",_detail))
			oval(at.x+.3,8.3,2.6,.7,Color(JADE,.68*_detail))
		if not flags.get("returned",false): continue
		if close and _local.mode=="fill":
			var slide:=smoothstep(0,.57,_local.age-i*.59)
			if slide<=0: continue
			at+=Vector2(-52*(1-slide),23*(1-slide)-41*sin(slide*PI))*_detail
		_glass(i,at,3.65)
		if close and _local.mode=="fill":
			var pulse:=sin(PI*clampf((_local.age-.57-i*.59)/.68,0,1))
			if pulse>0.02: sparkle(at.x+2.1,at.y-3,4*pulse,IVORY)
	var ids:=["yellow","blue","red"]
	for i in 3:
		var id: String=ids[i]
		draw_set_transform(_anchors[id])
		var here: bool=_local!=null and _local.id==id
		var lift:=smoothstep(.06,.88,_local.age)*_detail if here and _local.mode=="picked" else 0.
		if here:
			_light(Vector2(7,6),Vector2(53,19),Color("1a506ba4"))
			_rings(Vector2(0,5),48)
		for j in 5:
			if i==2:
				var tip:=Vector2(j*9-17+lift*27+3.7*sin(t*1.8+j*.58),-32-5*j)
				_reed(Vector2(j*7,5),tip,j,here)
			else:
				var x:=j*13-22+(16*lift if i==0 and j>=2 else 0.)
				var y:=sin(j*2)*8
				_stone(x,y,j,i==0,here)
		if here:
			_riffles(i)
			if i==1 and lift>0 and lift<1:
				for j in 8:
					var q:=Vector2((j-4)*lift*9,3+lift*8-sin(PI*lift)*(14+j*7%19))
					oval(q.x,q.y,1.3,1.8,Color("86d9dd"),.53,IVORY)
		if flags.get("searching",false) and (not flags.get(id,false) or (here and _local.mode=="picked")):
			var at:=Vector2(-22*lift,-8-17*lift-12*sin(PI*lift))
			if here: _light(Vector2(-22*lift,1),Vector2(16,5),Color(BEADS[i],.55))
			_glass(i,at,9+lift*2.)
			sparkle(at.x-5,at.y-7,(5 if here else 8)+2*sin(4*t),IVORY)
	draw_set_transform(Vector2.ZERO)


func _rings(at: Vector2,radius: float) -> void:
	for i in 3:
		var wave:=fposmod(t*.42+i/3.,1.)
		var w:=radius*(.62+.55*wave)
		var y:=at.y+wave*3
		var c:=Color(IVORY,_detail*(1-wave)*.85)
		var l:=at.x-w
		var r:=at.x+w
		arc_line([l,y,l+2,y+w*.28,at.x+w*.12,y+w*.31,at.x+w*.61,y+w*.19],c,.64)
		arc_line([at.x+w*.69,y+w*.16,r+4,y+w*.07,r+3,y-w*.03,r-w*.11,y-w*.14],c,.53)
		arc_line([l+1,y-2,l+3,y-w*.24,at.x,y-w*.24,at.x+w*.5,y-w*.19],c,.48)


func _glass(i: int,at: Vector2,r: float) -> void:
	var c: Color=BEADS[i]
	oval(at.x,at.y,r,r,c,r*.125)
	if _detail<=0: return
	var x:=at.x
	var y:=at.y
	var bright:=c.lerp(IVORY,.71)
	oval(x,y,r*.94,r*.94,Color(c.darkened(.47),_detail))
	oval(x+r*.055,y+r*.11,r*.84,r*.8,Color(c,_detail))
	_light(at+Vector2(.1,.46)*r,Vector2(1,.55)*r,bright)
	oval(x-r*.07,y-r*.18,r*.73,r*.59,Color(c.darkened(.29),.85*_detail))
	_light(at+Vector2(-.25,-.43)*r,Vector2(.83,.52)*r,Color("eff7ffb5"))
	arc_line([x-r*.36,y+r*.69,x+r*.05,y+r*.92,x+r*.7,y+r*.48,x+r*.67,y+r*.24],Color(bright,.89*_detail),r*.11)
	oval(x-r*.36,y-r*.46,r*.22,r*.14,Color(IVORY,_detail))
	oval(x-r*.11,y-r*.63,r*.08,r*.07,Color(Color.WHITE,_detail))
	oval(x+r*.46,y+r*.32,r*.1,r*.1,Color(IVORY,_detail))


func _light(at: Vector2,radii: Vector2,c: Color) -> void:
	if not _glow:
		var gradient:=Gradient.new()
		gradient.offsets=[0,.25,.7,1.]
		gradient.colors=[Color.WHITE,Color("ffffffaa"),Color("ffffff27"),Color("ffffff00")]
		_glow=GradientTexture2D.new()
		_glow.gradient=gradient
		_glow.width=96
		_glow.height=96
		_glow.fill=GradientTexture2D.FILL_RADIAL
		_glow.fill_from=Vector2(.5,.5)
		_glow.fill_to=Vector2(1,.5)
	draw_texture_rect(_glow,Rect2(at-radii,2*radii),false,Color(c,c.a*_detail))


func _fold() -> void:
	# 帆的中缝透光，背光面折进船舷。
	var ink:=Color("774737",_detail)
	draw_polygon([Vector2(-25,-5),Vector2(-6,-30),Vector2(-2,0)],
		[Color("d89458",_detail),Color(IVORY,_detail),Color("dfae74",_detail)])
	poly([-25,-4,-15,-17,-2,-1],Color(BRASS,.24*_detail),0)
	line(Vector2(-6,-29),Vector2(-2,-1),Color(CORAL,_detail),.82)
	line(Vector2(-6,-27),Vector2(-3,-2),Color(IVORY,_detail),.61)
	line(Vector2(-23,-6),Vector2(-10,-24),Color(IVORY,_detail),.68)
	for i in 3:
		var y:=-17+i*4
		line(Vector2(-2+i*.6,y),Vector2(1+i*2,y-1),ink,.7)
		line(Vector2(2+i*2,y-1),Vector2(3.4+i*2,y-.95),ink,.65)
	poly([-16,-10,-14,-13,-11,-12,-10,-15,-8,-14,-10,-8],Color(CORAL,.8*_detail),0)
	line(Vector2(-15,-9),Vector2(-11,-7),Color(IVORY,_detail),.6)


func _hull() -> void:
	var pale:=Color(IVORY,.75*_detail)
	var shade:=Color(BRASS,.78*_detail)
	draw_polygon([Vector2(-42,-12),Vector2(-3,0),Vector2(42,-9),Vector2(24,16),Vector2(-27,16)],
		[pale,Color("ffbd72",_detail),Color("f8c785",_detail),shade,Color("da8354",_detail)])
	poly([-42,-12,-27,15.8,-9,15.8],Color(IVORY,.55*_detail),0)
	poly([41,-9,24,15.8,10,15.8],Color(IVORY,.47*_detail),0)
	line(Vector2(-42,-12),Vector2(-9,15.4),shade,.59)
	line(Vector2(40,-8),Vector2(10,15.3),shade,.6)
	line(Vector2(-41,-11.4),Vector2(-3,.3),pale,.78)
	line(Vector2(-3,.3),Vector2(40,-8.8),pale,.78)
	line(Vector2(-27,13),Vector2(24,13),Color(CORAL,.87*_detail),1.1)
	line(Vector2(-27,14.1),Vector2(24,14.1),pale,.59)
	for i in 7:
		var x:=-24+8*i
		line(Vector2(x,11.5),Vector2(x+2.2,11.5),pale,.47)
	for i in 3:
		var x:=-31+i*21+3*sin(t*2+i)
		var y:=17+sin(t*3+i*.6)
		arc_line([x,y,x+6,y+1,x+11,y+.65,x+16,y-.2],Color(IVORY,.85*_detail),.75)


func _reed(base: Vector2,tip: Vector2,i: int,near: bool) -> void:
	var side:=1. if i%2 else -1.
	var axis:=(tip-base).normalized()
	var sun:=Color("abb34f") if i%3 else Color("c9ba51")
	line(base,tip,Color("697d37"),2.5)
	if not near: return
	line(base-Vector2(.4,0),tip-Vector2(.4,0),Color(sun,_detail),1.1)
	for k in 2:
		var s:=side if k==0 else -side
		var foot:=base.lerp(tip,.07+.2*k)
		var a:=foot+Vector2(s*(8+2*k),-11)
		var b:=foot+Vector2(s*(15+4*sin(t*1.8+i)+k*5),-18-i%3*3)
		var blade:=Art._curve([foot.x,foot.y,a.x-s*6,a.y+2,a.x,a.y-6,b.x,b.y,
			a.x+s*2,a.y-1,a.x+s*1.4,a.y+3,foot.x,foot.y])
		shape(blade,Color(Color("648742").lerp(sun,.29*k+.26*absf(cos(i))),_detail),0)
		arc_line([foot.x,foot.y,a.x-s*4,a.y+2,a.x-s*1.7,a.y-3,b.x,b.y],Color(sun,.85*_detail),.68)
	if i%3!=0:
		var end:=tip+axis*(9+i%3*2)
		line(tip,end,Color(COCOA,_detail),4.4)
		line(tip,end,Color("a35735",_detail),3.1)
		line(tip-Vector2(1,0),end-Vector2(1,0),Color(GOLD,.83*_detail),.72)
		line(end+axis*2,end+axis*5,Color(GILT,_detail),.64)
	oval(base.x,base.y,3.9,1.2,Color("214447",.54*_detail))
	arc_line([base.x-4,base.y,base.x-1,base.y+2,base.x+3,base.y+1.7,base.x+5,base.y],Color(IVORY,.78*_detail),.62)


func _stone(x: float,y: float,i: int,warm: bool,near: bool) -> void:
	var c:=Color("9e8972") if warm else Color("72838b")
	c=c.lightened(.17*absf(cos(i*3.87)))
	oval(x,y,13,9,c,1,Color("485354"))
	if not near: return
	oval(x,y+2,12.7,7.7,Color(c.darkened(.31),_detail))
	oval(x-.5,y-1,12.3,7.2,Color(c,_detail))
	oval(x-1,y-2,10.9,5.8,Color(c.lightened(.29),_detail))
	arc_line([x-9,y-3,x-6,y-8,x+1,y-8,x+5,y-5],Color(IVORY,.68*_detail),1.07)
	arc_line([x+5,y+3,x+7,y+2,x+10,y+2,x+11,y-1],Color(IVORY,.43*_detail),.62)
	for j in 6:
		var a:=x+sin(j*2.16+i*4.3)*8
		var b:=y+cos(j+i*3.8)*3
		oval(a,b,.54+.39*(j%2),.48,Color(c.darkened(.2),.71*_detail))
	if i%2:
		for j in 4:
			var a:=x-9+2.4*j
			var b:=y+3.5+sin(i+j)
			oval(a,b,2.7,1.8,Color("506337",_detail))
			oval(a-.5,b-.7,2,1.1,Color("99b653",_detail))


func _riffles(index: int) -> void:
	for j in 6:
		var x:=-34+j*12+sin(t*2+j)*4
		var y:=12+j%3*2+cos(t*3+j)
		if index==2: y-=6
		var c:=Color(IVORY,(.54+sin(t*3+j)*.3)*_detail)
		arc_line([x,y,x+4,y+1,x+7,y+2,x+10,y+.3],c,.75)
		oval(x+11.5,y,.7,.5,c)
