extends Node3D

## 共用平面图的占地和河岸法线。每处有自己的局部原点，能单独处理遮挡。
const Kit=preload("res://mill_3d/kit.gd")
const Plan=preload("res://mill_3d/town/plan.gd")
const LOG:=Color("673a2c")
const OAK:=Color("995434")
const PINE:=Color("cf8a4b")
const GOLD:=Color("f5b544")
const HEMP:=Color("efc179")
const LINEN:=Color("fff1c7")
const IRON:=Color("405062")
const SEA:=Color("357d80")
const SKY:=Color("79c8bb")
const RUST:=Color("dc4938")
const MOSS:=Color("4e883f")
const LEAF:=Color("9fc750")
const STONE:=Color("a78f7b")
const BEADS:={"yellow":GOLD,"blue":Color("58b5e2"),"red":Color("ff665b")}
var _font:=SystemFont.new()
var _chimes:Array[MeshInstance3D]=[]
var _glass:Dictionary={}
var _lamp:MeshInstance3D
var _fruit:MeshInstance3D
var _gate:MeshInstance3D
var _paper:MeshInstance3D
var _portholes:MeshInstance3D
const ROD_TIP:=Vector3(3.58,-.985,0)
const BOB_AT:=Vector3(4.36,-.115,-.17)
const REST_GRIP:=Vector3(.188,1.,-.046)
var _rod:MeshInstance3D
var _reel:MeshInstance3D
var _line:MeshInstance3D
var _bob:MeshInstance3D
var _catch:MeshInstance3D
var _weed:MeshInstance3D
var _holding:=false
var _time:=0.
var _site:Node3D
var k:=Kit.new()


func build(plan:Plan) -> void:
	_font.font_names=["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"]
	_font.font_weight=700
	var sites:=["08","13","19","20","21","22","23","F1","F2","F3","F4","F5","F6","Y1","Y2","Y3","Y4","Y5"]
	for id:String in sites+Plan.EXTRA.keys():
		var point:Vector2
		if plan.places.has(id): point=plan.places[id].rect.get_center()
		elif id=="flowers": point=plan.stop(id)
		else: point=plan.waterside(id)
		_site=Node3D.new()
		_site.name=id
		_site.position=Vector3(point.x,0,point.y)/Plan.M
		add_child(_site)
		match id:
			"08": _skiff()
			"13","Y1","Y5": _bells(id,plan.title(id))
			"19": _picnic()
			"20": _spring()
			"21": _pier()
			"22": _sluice()
			"23": _willow()
			"F1": _orchard()
			"F2": _mailbox()
			"F3": _mint()
			"F4": _bottle()
			"F5": _guide()
			"F6": _stump()
			"Y2": _posters()
			"Y3":
				_basket(Vector3.ZERO,.63)
				for i in 8:
					k.box(Vector3(.21,.72-.075*i,.28+i*.048),Vector3(.4,.13,.13),RUST if i%3 else LINEN)
			"Y4": _bench()
			"boat": _paper_ship()
			"flowers": _flowers()
			_: _shoal(id)
		_bake("外景")
	sync({})


func _bake(title:String,at:=Vector3.ZERO) -> MeshInstance3D:
	var mesh:=k.bake(_site)
	mesh.name=title
	mesh.position=at
	k=Kit.new()
	return mesh


func sync(flags:Dictionary,dark:=0.) -> void:
	_lamp.visible=flags.get("lamp",false) or dark>.35
	_fruit.visible=not flags.get("apple",false)
	_gate.position.y=.68 if flags.get("gate",false) else 0.
	_portholes.visible=flags.get("returned",false)
	for id:String in _glass:
		_glass[id].visible=flags.get("searching",false) and not _portholes.visible and not flags.get(id,false)


func _process(dt:float) -> void:
	if not _paper: return
	_time+=dt
	for i in _chimes.size():
		_chimes[i].rotation.z=.08*sin(_time*2.4+i*.8)+.035*sin(_time*4.7+i)
	_paper.position.y=.039*sin(_time*2.)
	_paper.rotation.z=.055*sin(_time*2.)


func _sign(p:Vector3,title:String,width:float,tint:=LOG) -> void:
	k.box(p,Vector3(width,.54,.15),PINE)
	k.box(p+Vector3.BACK*.05,Vector3(width-.09,.46,.08),tint)
	var label:=Label3D.new()
	label.text=title
	label.font=_font
	label.font_size=68
	label.pixel_size=minf(.005,(width-.28)/(68.*title.length()))
	label.outline_size=3
	label.modulate=LINEN
	label.outline_modulate=LOG
	label.position=p+Vector3.BACK*.1
	_site.add_child(label)


func _arc(center:Vector3,u:Vector3,v:Vector3,r:float,tint:Color,angle:=TAU,steps:=20) -> void:
	var p:=center+u
	for i in steps:
		var t:=angle*(i+1)/steps
		var q:=center+u*cos(t)+v*sin(t)
		k.beam(p,q,r,r,tint)
		p=q


func _skiff() -> void:
	# 船尾在西。补丁、系缆和帆布小窗沿用旧船的颜色。
	k.box(Vector3(-1.46,1.49,1.013),Vector3(.74,.62,.04),Color("ffcf62"))
	_lamp=_bake("灯窗")
	var pane:=StandardMaterial3D.new()
	pane.albedo_color=GOLD
	pane.emission_enabled=true
	pane.emission=Color("ffad37")
	pane.emission_energy_multiplier=1.38
	_lamp.material_override=pane
	var lantern:=OmniLight3D.new()
	lantern.position=Vector3(-1.46,1.38,1.48)
	lantern.light_color=Color("ffb44d")
	lantern.light_energy=1.28
	lantern.omni_range=3.33
	_lamp.add_child(lantern)
	var stations:=[Vector2(-3.94,.73),Vector2(-3.36,1.26),Vector2(-2.24,1.56),Vector2(-.91,1.7),
		Vector2(1.13,1.63),Vector2(2.45,1.26),Vector2(3.43,.69),Vector2(3.94,0)]
	for i in range(1,stations.size()):
		var a:Vector2=stations[i-1]
		var b:Vector2=stations[i]
		for s:float in [-1.,1.]:
			for j in 4:
				var r:=.74+j*.065
				var y:=-.38+j*.212
				var u:=Vector3(a.x,y,a.y*s*r)
				var v:=Vector3(b.x,y,b.y*s*r)
				var t:=Vector3(a.x,y+.212,a.y*s*(r+.065))
				var w:=Vector3(b.x,y+.212,b.y*s*(r+.065))
				var c:Color=[LOG,SEA,OAK,PINE][j]
				if s>0: k.quad(u,t,w,v,c)
				else: k.quad(v,w,t,u,c)
			k.beam(Vector3(a.x,.49,a.y*s),Vector3(b.x,.49,b.y*s),.13,.14,HEMP)
			k.cylinder(Vector3(a.x,.47,a.y*s),Vector3(a.x,.57,a.y*s),.036,IRON,6)
		for j in 10:
			var f:=-1.+j*.2
			k.quad(Vector3(a.x,.41,a.y*f),Vector3(b.x,.41,b.y*f),
				Vector3(b.x,.41,b.y*(f+.2)),Vector3(a.x,.41,a.y*(f+.2)),PINE.lightened(.05*(j%3)))
	k.box(Vector3(-3.91,.02,0),Vector3(.13,.8,1.46),OAK)
	for x:float in [-1.94,.28]:
		var patch:=Vector3(x,.18,1.568+(x+1.94)*.025)
		var turn:=Basis(Vector3.UP,-.107 if x<0 else .034)*Basis(Vector3.BACK,.15)
		k.box(patch,Vector3(.68,.234,.089),HEMP,turn)
		for s:float in [-1.,1.]:
			k.ball(patch+turn*Vector3(.24*s,0,.053),Vector3.ONE*.039,IRON,6)
	for s:float in [-1.,1.]:
		k.beam(Vector3(-5.88,.035,s*.27),Vector3(-3.5,.465,s*.27),.097,.51,PINE)
		for x:float in [-2.45,.95]:
			k.beam(Vector3(x,.4,s*.93),Vector3(x,2.08,s*.93),.11,.11,OAK)
		k.box(Vector3(-.75,1.21,s*.93),Vector3(3.39,1.59,.085),Color("e4c18a"))
		_canvas(s)
		for x:float in [-2.45,.95]:
			k.tri(Vector3(x,1.98,.94*s),Vector3(x,2.8,0),Vector3(x,1.98,0),HEMP)
	k.box(Vector3(.94,1.2,0),Vector3(.08,1.59,1.86),HEMP)
	k.box(Vector3(-2.44,1.2,0),Vector3(.08,1.59,1.85),LOG)
	for i in 6:
		k.box(Vector3(-2.5-.025*(i%2),1.26,-.84+i*.29),Vector3(.069,1.48,.275),LINEN if i%2 else HEMP)
	k.box(Vector3(-1.46,1.49,.974),Vector3(.91,.8,.055),LOG)
	k.box(Vector3(-1.46,1.49,1.001),Vector3(.74,.62,.03),SEA)
	k.box(Vector3(-1.46,1.49,1.032),Vector3(.053,.74,.039),PINE)
	k.box(Vector3(-1.46,1.49,1.033),Vector3(.83,.05,.039),PINE)
	# 舱门是垂下的旧帆。沿门缝缝上粗线，右边悬着孩子剪的小鱼。
	k.box(Vector3(-.126,1.092,.989),Vector3(1.03,1.36,.04),LOG)
	for j in 6:
		var x:=-.551+j*.17
		var z:=1.02+.022*sin(j*1.5)
		k.box(Vector3(x,1.125,z),Vector3(.175,1.323,.076),SEA.lightened(.064*(j%3)))
		k.box(Vector3(x,.527,z+.039),Vector3(.171,.043,.011),HEMP)
	for j in 10:
		k.box(Vector3(-.126,.6+j*.122,1.086),Vector3(.09,.026,.021),LINEN)
	var fish_at:=Vector3(.61,1.17,1.082)
	k.cylinder(Vector3(.61,1.95,1.06),fish_at,.019,LOG,6)
	k.ball(fish_at,Vector3(.128,.17,.048),RUST)
	k.tri(fish_at+Vector3.UP*.109,fish_at+Vector3(.113,.271,0),fish_at+Vector3(-.106,.284,0),RUST)
	k.ball(fish_at+Vector3(-.042,-.061,.048),Vector3.ONE*.026,LOG,6)
	k.cylinder(Vector3(-5.28,-.36,-.79),Vector3(-5.28,.66,-.79),.12,OAK)
	for j in 3:
		k.cylinder(Vector3(-5.28,.32+j*.08,-.79),Vector3(-5.28,.39+j*.08,-.79),.148,HEMP)
	k.cylinder(Vector3(-5.28,.4,-.79),Vector3(-4.52,.18,-.98),.036,HEMP,6)
	k.cylinder(Vector3(-4.52,.18,-.98),Vector3(-3.36,.49,-1.26),.036,HEMP,6)
	for j in 3:
		_arc(Vector3(1.79,.44+j*.044,.56),Vector3.RIGHT*.4,Vector3.BACK*.26,.042,HEMP)
	k.cylinder(Vector3(.64,.56,-1.42),Vector3(3.23,.56,-.49),.06,OAK,8)
	k.beam(Vector3(2.53,.56,-.74),Vector3(3.52,.56,-.39),.087,.28,PINE)


func _sail(u:float,v:float,s:float) -> Vector3:
	var ridge:=2.79-.163*sin(PI*u)
	var edge:=1.918-.04*cos(20.*u)
	var height:=lerpf(ridge,edge,v)-sin(v*PI)*(.096+.032*sin(22.*u))
	return Vector3(-2.86+u*4.06,height,s*v*1.25)


func _canvas(s:float) -> void:
	# 沿横杆与篷檐之间的弧线搭帆，补丁和针脚使用相同的曲面坐标。
	for i in 20:
		var u:=i/20.
		var u2:=u+.05
		var edge:=_sail(u,1.,s)
		var other:=_sail(u2,1.,s)
		k.beam(edge,other,.078,.063,PINE)
		for j in 6:
			var v:=j/6.
			var v2:=(j+1)/6.
			var a:=_sail(u,v,s)
			var b:=_sail(u2,v,s)
			var c:=_sail(u2,v2,s)
			var d:=_sail(u,v2,s)
			var color:=Color("f7dda8").darkened(.025*sin(u*21.)+.025*j/6.)
			if s>0: k.quad(a,b,c,d,color)
			else: k.quad(b,a,d,c,color)
			if i in [3,16]: k.beam(a,d,.024,.024,OAK)
	for row in [[.415,.62,.293,.58,SEA],[.714,.84,.61,.839,RUST]]:
		var u0:float=row[0]
		var u1:float=row[1]
		var v0:float=row[2]
		var v1:float=row[3]
		var hem:=Vector3(0,.026,s*.018)
		var a:=_sail(u0,v0,s)+hem
		var b:=_sail(u1,v0,s)+hem
		var c:=_sail(u1,v1,s)+hem
		var d:=_sail(u0,v1,s)+hem
		if s>0: k.quad(a,b,c,d,row[4])
		else: k.quad(b,a,d,c,row[4])
		for i in 4:
			var t:=(i+.5)/4.
			var stitch:=Vector3(0,.029,-s*.042)
			for p:Vector3 in [a.lerp(b,t),d.lerp(c,t)]:
				k.beam(p-stitch,p+stitch,.024,.022,LINEN)


func _bells(id:String,title:String) -> void:
	var triple:=id=="13"
	var dx:=2.52 if triple else 1.
	for i in (3 if triple else 1):
		var c:Color=[RUST,GOLD,Color("63acd1")][i] if triple else GOLD
		var p:=Vector3.DOWN*(.93 if i==1 else .62)
		k.cylinder(Vector3.ZERO,p,.027,LOG,7)
		k.ball(p,Vector3(.27,.24,.27),c,12)
		k.cylinder(p,p+Vector3.DOWN*.33,.27,c,14,.39)
		k.cylinder(p-Vector3.UP*.32,p-Vector3.UP*.4,.42,HEMP,14)
		k.cylinder(p-Vector3.UP*.4,p-Vector3.UP*.413,.34,LOG)
		k.ball(p-Vector3.UP*.415,Vector3.ONE*.092,GOLD)
		_arc(p-Vector3.UP*.24,Vector3.RIGHT*.368,Vector3.BACK*.368,.024,GOLD)
		for j in 8:
			var angle:=TAU*j/8.
			k.ball(p+Vector3(.323*cos(angle),-.159,.323*sin(angle)),Vector3.ONE*.036,LINEN,6)
		if triple:
			k.box(p+Vector3(.04,-.84,0),Vector3(.23,.68,.038),LINEN,Basis(Vector3.BACK,.12))
			k.box(p+Vector3(.04,-.84,.024),Vector3(.119,.119,.018),c,Basis(Vector3.BACK,.785))
		_chimes.append(_bake("铃%d"%i,Vector3((i-1)*1.55 if triple else 0.,2.48,0)))
	for s:float in [-1.,1.]:
		var foot:=Vector3(s*dx,0,0)
		k.box(foot+Vector3.UP*.14,Vector3(.55,.28,.61),STONE)
		k.box(foot+Vector3.UP*.302,Vector3(.61,.102,.667),STONE.lightened(.18))
		k.box(foot+Vector3.UP*1.41,Vector3(.26,2.54,.26),OAK)
		k.box(foot+Vector3.UP*.427,Vector3(.294,.147,.29),IRON)
		k.beam(foot+Vector3.UP*1.84,foot+Vector3(-s*.51,2.45,0),.14,.14,PINE)
		k.box(foot+Vector3.UP*2.52,Vector3(.29,.31,.38),IRON)
		k.ball(foot+Vector3(0,2.52,.19),Vector3.ONE*.054,GOLD)
	k.box(Vector3.UP*2.52,Vector3(dx*2+.55,.28,.32),OAK)
	if not triple: _sign(Vector3(0,2.87,.06),title,2.,SEA if id=="Y1" else IRON)


func _basket(p:Vector3,r:float) -> void:
	k.cylinder(p,p+Vector3.UP*r,.8*r,PINE,14,r)
	for i in 4:
		var h:=p+Vector3.UP*r*(.15+i*.28)
		k.cylinder(h,h+Vector3.UP*.047,(.87+i*.06)*r,HEMP,14)
	for i in 14:
		var a:=TAU*i/14.
		var dir:=Vector3(cos(a),0,sin(a))
		k.beam(p+dir*r*.799,p+(dir+Vector3.UP)*r,.031,.029,HEMP)
	k.cylinder(p+Vector3.UP*r,p+Vector3.UP*(r+.059),.891*r,LOG,14)
	_arc(p+Vector3.UP*r,Vector3.RIGHT*r,Vector3.UP*r*.9,.065,HEMP,PI,12)


func _picnic() -> void:
	_fir(Vector3(-178,0,116)/Plan.M,1.4,"TreeLeft")
	_fir(Vector3(203,0,133)/Plan.M,1.23,"TreeRight")
	var p:=Vector3(-17,0,34)/Plan.M
	k.box(p+Vector3.UP*.02,Vector3(4.24,.046,2.06),RUST)
	for i in 16:
		for j in 8:
			var c:Color=[LINEN,Color("ed9a76"),Color("dc5945")][i%2+j%2]
			var at:=p+Vector3((i-8)*.26,.047,(j-4)*.25)
			k.quad(at,at+Vector3.RIGHT*.26,at+Vector3(.26,0,.25),at+Vector3.BACK*.25,c)
	_basket(p+Vector3(-1.59,.05,-.48),.376)
	for s:float in [-1.,1.]:
		var cup:=p+Vector3(s*.48,.05,.56)
		k.cylinder(cup,cup+Vector3.UP*.248,.108,LINEN,12,.157)
		k.cylinder(cup+Vector3.UP*.245,cup+Vector3.UP*.254,.136,OAK)
		_arc(cup+Vector3(s*.13,.128,0),Vector3.UP*.076,Vector3.RIGHT*.106*s,.034,LINEN,PI,8)
	k.cylinder(p+Vector3.UP*.05,p+Vector3.UP*.11,.48,SEA,20,.56)
	k.cylinder(p+Vector3.UP*.11,p+Vector3.UP*.12,.504,LINEN,20)
	for i in 4:
		k.cylinder(p+Vector3.UP*(.12+i*.059),p+Vector3.UP*(.176+i*.059),.38-.013*i,GOLD.lightened(.06*i),18)
	for i in 3: _apple(p+Vector3(1.18+i*.21,.2,-.4+i%2*.25),.144)


func _spring() -> void:
	k.ball(Vector3(0,.02,0),Vector3(2.73,.11,1.71),SKY,32)
	k.ball(Vector3(0,.07,0),Vector3(2.26,.075,1.34),SEA,28)
	for i in 30:
		var p:=Vector3(cos(i*TAU/30.)*2.56,.105,sin(i*TAU/30.)*1.64)
		k.ball(p,Vector3(.39+i%2*.063,.22+.08*(i%3),.34),STONE.lightened(.08*(i%4)))
		var pebble:=p*Vector3(.81,.981,.83)
		k.ball(pebble,Vector3(.105+.033*(i%3),.043,.096),SKY.darkened(.073*(i%6)),6)
		if i%4>0: continue
		for j in 5:
			var blade:=Vector3(.16*sin(j*5.),.29+.04*j,.14*cos(j*5.))
			_leaf(p+Vector3.UP*.14,p+Vector3.UP*.14+blade,.056,MOSS.lerp(LEAF,j*.17))
	for i in 3:
		var p:=Vector3(-1.32+i*1.32,.12,-1.04)
		k.ball(p,Vector3(.86,1.17-.47*absf(i-1),.79),STONE.darkened(.09*i),10)
		for j in 5:
			var spot:=p+Vector3(.34*cos(j*2.4),.96-.43*absf(i-1)+.086*sin(j*4.),.32*sin(j*2.4))
			k.ball(spot,Vector3(.4,.256,.339),MOSS.lightened(j*.049))
		var angle:=i*1.51
		var u:=Vector3(cos(angle),0,sin(angle))*(.37+i*.31)
		_arc(Vector3(0,.153,.07),u,u.rotated(Vector3.UP,PI*.5)*.72,.014,Color("bbf4df"),3.42)
	for j in 6:
		var p:=Vector3(.067*sin(j*2.4),.81-j*.112,-.47+j*.103)
		k.ball(p,Vector3(.067,.119,.084),SKY.lightened(.19*(j%3)))
		k.ball(Vector3(.27*cos(j*2.4),.16,.21*sin(j*2.4)),Vector3(.056,.03,.044),LINEN)


func _pier() -> void:
	_tackle()
	for i in 6:
		var z:=(i-2.5)*.61
		k.box(Vector3(.37,.012,z),Vector3(4.65-.05*(i%2),.114,.592),PINE.darkened(.07*(i%3)))
		for x:float in [-1.6,2.28]:
			k.cylinder(Vector3(x,.065,z),Vector3(x,.085,z),.052,IRON,8)
	for s:float in [-1.,1.]:
		k.cylinder(Vector3(2.47,-.35,s*1.65),Vector3(2.47,.43,s*1.65),.23,OAK)
		k.cylinder(Vector3(2.47,.428,s*1.65),Vector3(2.47,.46,s*1.65),.19,HEMP)
		for t:float in [-1.,1.]:
			k.beam(Vector3(.45+s*.43,.06,t*.29),Vector3(.45+s*.32,.72,t*.23),.12,.12,OAK)
	k.cylinder(Vector3(.45,.69,0),Vector3(.45,.82,0),.57,PINE,18)
	# 搪瓷桶与绕线轮。线末落在钓台东面的水上。
	var base:=Vector3(1.44,.079,.22)
	k.cylinder(base,base+Vector3.UP*.59,.299,SEA,16,.426)
	k.cylinder(base+Vector3.UP*.588,base+Vector3.UP*.64,.447,LINEN,16)
	k.cylinder(base+Vector3.UP*.632,base+Vector3.UP*.646,.382,SKY,16)
	_arc(base+Vector3.UP*.58,Vector3.RIGHT*.44,Vector3.UP*.48,.042,IRON,PI,12)
	k.cylinder(Vector3(1.91,.06,0),Vector3(1.91,1.71,0),.047,OAK,7)
	for side:float in [-1.,1.]:
		k.cylinder(Vector3(1.91,1.71,0),Vector3(1.91,1.96,.16*side),.032,IRON,7)


func _tackle() -> void:
	# 第一只手为竿的局部原点。轮轴、导环和竿梢跟随同一根竿，不按帧重新烘网格。
	k.cylinder(Vector3(-.142,0,0),Vector3(.645,0,0),.057,LOG,10)
	for i in 4:
		var x:=.49+i*.044
		k.cylinder(Vector3(x,0,0),Vector3(x+.022,0,0),.064,HEMP,8)
	var a:=Vector3(.62,0,0)
	var prev:=a
	for i in 13:
		var next:=a.bezier_interpolate(Vector3(1.8,0,0),Vector3(3.09,-.36,0),ROD_TIP,(i+1)/13.)
		k.cylinder(prev,next,.046-i*.002,GOLD,6)
		if i%3==0: _arc(next-Vector3.UP*.047,Vector3.UP*.049,Vector3.BACK*.05,.014,IRON,TAU,7)
		prev=next
	k.beam(Vector3(.694,0,0),Vector3(.694,-.21,0),.06,.06,IRON)
	_rod=_bake("竹竿")
	k.cylinder(Vector3.FORWARD*.084,Vector3.BACK*.084,.153,IRON)
	k.cylinder(Vector3.BACK*.08,Vector3.BACK*.1,.133,GOLD)
	for i in 6:
		k.ball(Vector3(cos(i*PI/3.)*.084,sin(i*PI/3.)*.084,.1),Vector3.ONE*.027,LOG,6)
	_reel=_bake("绕线轮",Vector3(.694,-.208,0))
	_reel.reparent(_rod,false)
	k.cylinder(Vector3.ZERO,Vector3.UP,.009,LINEN,5)
	_line=_bake("钓线")
	k.ball(Vector3.ZERO,Vector3(.098,.141,.098),RUST)
	k.cylinder(Vector3.DOWN*.047,Vector3.UP*.04,.102,LINEN,10)
	k.cylinder(Vector3.UP*.125,Vector3.UP*.27,.018,RUST,6)
	_bob=_bake("红浮子")
	k.ball(Vector3.ZERO,Vector3(.289,.137,.093),Color("c2e9ee"),12)
	k.cylinder(Vector3(-.211,0,0),Vector3(-.385,.012,0),.036,SKY,5,.122)
	for s:float in [-1.,1.]:
		k.ball(Vector3(.165,.035,.074*s),Vector3.ONE*.025,IRON,6)
		k.tri(Vector3(.073,.008,.084*s),Vector3(-.049,.075,.116*s),Vector3(-.09,-.078,.177*s),SEA)
	_catch=_bake("小银鱼")
	for i in 5:
		_leaf(Vector3.ZERO,Vector3(-.18+i*.09,-.29-.04*i,.16*sin(i)),.046,MOSS)
	_weed=_bake("水草")
	_holding=true
	fish(false,null,null,null,0.)


func _paw(actor:Node2D,card:Sprite3D,side:int) -> Vector3:
	var hand:Node2D=actor.body.get_node("LeftHand" if side<0 else "RightHand")
	var pixels:=hand.to_global(Vector2(side*7,1))-actor.position
	var p:=card.to_global(Vector3(pixels.x,-pixels.y,0)*card.pixel_size)
	# 握把沿观察方向退半径，让两只豆豆手压住竿柄。
	return _rod.get_parent().to_local(p-get_viewport().get_camera_3d().global_basis.z*.063)


func fish(active:bool,actor,card:Sprite3D,state,lift:float) -> void:
	if not active and not _holding: return
	_holding=active
	var base:=REST_GRIP
	var pitch:=.56
	var bob:=BOB_AT
	_catch.hide()
	_weed.hide()
	_reel.rotation.z=0.
	if active and state and lift>0.:
		base=_paw(actor,card,-1)
		var tangent:=_paw(actor,card,1)-base
		pitch=atan2(tangent.y,tangent.x)
		var age:float=state.age
		var pull:=0.
		if state.mode in ["fish","weed"]:
			pull=smoothstep(0,.62,age)*(1.-smoothstep(1.46,2.24,age))
		bob.y+=lift*(sin(_time*3.)*.036+pull*.91)
		if state.mode=="bite": bob.y-=smoothstep(0.,.14,age)*.21+sin(_time*19.)*.06
		if state.mode=="reel":
			_reel.rotation.z=state.progress*TAU*4.
			bob.x+=.091*state.force*sin(_time*8.)
		if state.mode=="fish" and age<2.35:
			var release:=smoothstep(1.34,2.32,age)
			_catch.position=bob+Vector3(.71*release,-.27+.34*sin(release*PI),0)
			_catch.rotation.z=.8*sin(age*6.)-release
			_catch.show()
		if state.mode=="weed" and pull>0.:
			_weed.position=bob
			_weed.show()
	_rod.position=base
	_rod.rotation.z=pitch
	_bob.position=bob
	var tip:=_rod.transform*ROD_TIP
	var span:=bob-tip
	var right:=Vector3.BACK.cross(span).normalized()
	_line.transform=Transform3D(Basis(right,span,right.cross(span).normalized()),tip)


func _sluice() -> void:
	for i in 5:
		k.box(Vector3(0,.37+i*.36,-.36),Vector3(3.22,.34,.15),OAK.lightened(.055*(i%2)))
	for s:float in [-1.,1.]:
		k.box(Vector3(1.31*s,1.08,-.25),Vector3(.155,1.8,.1),IRON)
		for i in 3: k.ball(Vector3(1.31*s,.39+.68*i,-.19),Vector3.ONE*.064,HEMP)
	var hub:=Vector3(0,1.1,.17)
	k.cylinder(hub-Vector3.BACK*.55,hub+Vector3.BACK*.19,.145,IRON)
	_arc(hub,Vector3.RIGHT*.68,Vector3.UP*.68,.122,PINE)
	for i in 8:
		k.beam(hub,hub+Vector3(cos(i*PI/4.),sin(i*PI/4.),0)*.68,.085,.1,PINE)
	k.cylinder(hub,hub+Vector3(.74,.49,.23),.073,IRON,8)
	k.ball(hub+Vector3(.74,.49,.23),Vector3.ONE*.17,RUST,10)
	_gate=_bake("闸板与绞轮")
	for i in 7:
		k.box(Vector3(-1.998+i*.666,.027,-.32),Vector3(.632,.09,3.314),PINE.darkened(i%3*.064))
	k.box(Vector3(0,.086,-.69),Vector3(2.97,.045,2.58),SEA)
	for i in 17:
		k.box(Vector3(1.12*sin(i*4.),.119,-1.62+i*.12),Vector3(.312+.075*(i%3),.017,.022),SKY)
	for s:float in [-1.,1.]:
		k.box(Vector3(1.75*s,1.53,-.32),Vector3(.39,3.07,.49),OAK)
		for i in 3:
			k.box(Vector3(1.75*s,.144+i*.296,-.32),Vector3(.95-i*.075,.28,1.26),STONE.lightened(.08*i))
	k.box(Vector3(0,2.92,-.32),Vector3(4.4,.34,.44),PINE)
	_sign(Vector3(0,2.93,.018),"旧渠小闸",1.85,SEA)


func _fir(p:Vector3,size:float,title:String) -> void:
	k.cylinder(Vector3.ZERO,Vector3.UP*4.,.31,LOG,9,.12)
	for i in 4:
		var base:=Vector3.UP*(1.54+.85*i)
		k.cylinder(base,base+Vector3.UP*2.31,1.65-.29*i,Color("286451").lightened(.061*i),11,.044)
		for j in 9:
			var a:=j*TAU/9.+i
			var branch:=base+Vector3(cos(a),.18,sin(a))*(1.25-i*.23)
			k.ball(branch,Vector3(.43,.43,.43),Color("337558").lightened(.048*i),6)
	var fir:=_bake(title,p)
	fir.scale=Vector3.ONE*size


func _leaf(a:Vector3,b:Vector3,width:float,tint:Color) -> void:
	var u:=(b-a).cross(Vector3.BACK).normalized()*width
	var m:=a.lerp(b,.44)
	var ridge:=m+Vector3.BACK*width*.61
	k.tri(a,m+u,ridge,tint)
	k.tri(a,ridge,m-u,tint.darkened(.1))
	k.tri(m+u,b,ridge,tint.lightened(.08))
	k.tri(m-u,ridge,b,tint)


func _willow() -> void:
	# 树洞朝向北面的停靠点，枝条向两侧绕开洞口。
	k.cylinder(Vector3.DOWN*.16,Vector3(-.36,2.37,0),.805,OAK,13,.57)
	k.cylinder(Vector3(-.36,2.27,0),Vector3(.19,4.43,.03),.58,OAK,12,.44)
	for i in 11:
		var dir:=Vector3(cos(i*2.4),0,sin(i*2.4))
		k.cylinder(Vector3.UP*.84,dir*1.56,.38,OAK,6,.059)
		var tip:=Vector3(0,4.56+.42*sin(i*1.57),0)+dir*2.14
		k.cylinder(Vector3(-.23,2.53,0),tip,.246,OAK,7,.085)
		k.ball(tip,Vector3(1.08,1.12,1.09),MOSS.lightened(.058*(i%4)))
	k.ball(Vector3.UP*5.18,Vector3(2.18,1.51,2.),Color("84b04c"),10)
	for i in 43:
		var a:=i*TAU/43.
		var p:=Vector3(cos(a)*(2.63+.31*sin(7*a)),4.77+.21*sin(i*1.57),sin(a)*2.73)
		var length:=2.19+1.55*absf(cos(a))+.39*cos(a*8.)
		for j in 9:
			var q:=p+Vector3(.047*sin(j*.77+i),-length/9.,.06*sin(j+i))
			k.beam(p,q,.037,.037,MOSS)
			_leaf(p,q+Vector3(.18*(-1 if j%2 else 1),-.28,.04),.088,MOSS.lerp(LEAF,.26+.65*j/9.))
			p=q
	k.ball(Vector3(-.18,1.19,-.6),Vector3(.426,.53,.16),LOG)
	k.ball(Vector3(-.18,1.19,-.641),Vector3(.331,.39,.151),Color("372629"))
	k.box(Vector3(-.14,1.13,-.79),Vector3(.42,.241,.028),LINEN,Basis(Vector3.BACK,.17))
	k.ball(Vector3(-.14,1.154,-.827),Vector3.ONE*.049,RUST)


func _apple(p:Vector3,r:float) -> void:
	k.ball(p,Vector3.ONE*r,RUST)
	k.cylinder(p+Vector3.UP*.85*r,p+Vector3(.23,1.39,0)*r,r*.068,LOG,5)
	_leaf(p+Vector3(.1,1.,0)*r,p+Vector3(1.04,1.49,.08)*r,r*.27,MOSS)
	k.ball(p+Vector3(-.41,.4,.79)*r,Vector3.ONE*.14*r,LINEN,6)


func _orchard() -> void:
	_apple(Vector3(.93,1.62,1.19),.228)
	_fruit=_bake("低枝红果")
	# 同一批树根沿用平面版的 5 × 3 阵列，普通果树只烘一次。
	var model:MeshInstance3D
	for row in 3:
		for col in 5:
			var special:=row==0 and col==1
			var p:=Vector3.ZERO if special else Vector3(128+col*5.85+row*.5,0,120.8+row*5.5+col%2)-_site.position
			var tree:MeshInstance3D
			if special or not model:
				k.cylinder(Vector3.ZERO,Vector3(.14,2.76,.11),.322,OAK,9,.15)
				for i in 7:
					var dir:=Vector3(cos(i*TAU/7.),0,sin(i*TAU/7.))
					var tip:=dir*1.12+Vector3.UP*(2.63+.26*sin(i*2.))
					k.cylinder(Vector3.UP*1.16,tip,.15,LOG,7,.077)
					k.ball(tip,Vector3(.83,.86,.83),MOSS.lightened(.06*(i%3)))
					if special or i%2==0: _apple(tip+dir*.69-Vector3.UP*.33,.196)
				k.ball(Vector3.UP*3.47,Vector3(1.31,1.02,1.36),Color("8bb941"),10)
				tree=_bake("Tree%d%d"%[row,col],p)
				if not special: model=tree
			else:
				tree=MeshInstance3D.new()
				tree.mesh=model.mesh
				tree.material_override=model.material_override
				tree.name="Tree%d%d"%[row,col]
				tree.position=p
				_site.add_child(tree)
			tree.rotation.y=0. if special else col+row*1.6
			tree.scale=Vector3.ONE*(1.15 if special else .83+sin(col*6.3+row)*.11)
	k.cylinder(Vector3(.457,2.73,.532),Vector3(.93,1.908,1.19),.074,OAK,7,.024)
	_leaf(Vector3(.824,2.088,1.07),Vector3(1.288,2.147,1.154),.119,LEAF)
	_basket(Vector3(.87,.01,.61),.56)


func _mailbox() -> void:
	k.box(Vector3.UP*.57,Vector3(.24,1.14,.26),OAK)
	k.box(Vector3.UP*1.2,Vector3(1.02,.58,.74),RUST)
	k.cylinder(Vector3(0,1.48,-.37),Vector3(0,1.48,.37),.51,RUST,20)
	k.box(Vector3(0,1.55,.38),Vector3(.81,.21,.04),GOLD)
	k.box(Vector3(0,1.55,.402),Vector3(.74,.127,.016),LOG)
	k.box(Vector3(0,1.208,.39),Vector3(.45,.267,.027),LINEN)
	k.tri(Vector3(-.223,1.34,.408),Vector3(.223,1.34,.408),Vector3(0,1.173,.408),HEMP)
	k.ball(Vector3(0,1.185,.412),Vector3.ONE*.058,RUST)
	k.box(Vector3(.522,1.64,0),Vector3(.063,.782,.075),IRON)
	k.box(Vector3(.522,1.97,.127),Vector3(.067,.18,.286),GOLD)


func _mint() -> void:
	for i in 8:
		var p:=Vector3(.697*cos(i*2.4),0,.38*sin(i*2.4))
		var h:=1.08-.076*i
		k.cylinder(p,p+Vector3.UP*h,.022,MOSS,6)
		for j in 4:
			var a:=p+Vector3.UP*(h-.22*j)
			for s:float in [-1.,1.]:
				var b:=a+Vector3(.32*s,.241,.19*cos(i+j))
				_leaf(a,b,.138,SEA if s<0 else Color("66b873"))
				k.beam(a,b,.015,.016,LEAF)


func _bottle() -> void:
	var dir:=Vector3(.61,.77,.09).normalized()
	var p:=Vector3(-.28,.125,0)
	k.cylinder(p,p+dir*.52,.156,SKY,14)
	k.cylinder(p+dir*.52,p+dir*.61,.15,SEA,14,.075)
	k.cylinder(p+dir*.61,p+dir*.78,.079,SKY,12)
	k.cylinder(p+dir*.69,p+dir*.74,.11,LINEN,12)
	k.cylinder(p+dir*.765,p+dir*.855,.064,PINE,9,.083)
	k.beam(p+dir*.08+Vector3.BACK*.12,p+dir*.43+Vector3.BACK*.12,.141,.08,LINEN)
	k.beam(p+dir*.12+Vector3.BACK*.17,p+dir*.34+Vector3.BACK*.17,.025,.014,OAK)
	for i in 6:
		_leaf(Vector3(.25,0,-.19),Vector3(.34*cos(i*2.4),.37+.088*i,-.18),.048,MOSS)


func _guide() -> void:
	k.box(Vector3.UP*.94,Vector3(.247,1.89,.23),OAK)
	for s:float in [-1.,1.]:
		var p:=Vector3(0,1.33+.29*s,.154)
		k.box(p,Vector3(1.46,.476,.159),PINE)
		k.tri(p+Vector3(.72*s,.23,.074),p+Vector3(.979*s,0,.074),p+Vector3(.72*s,-.23,.074),PINE)
		k.beam(p+Vector3(.067*s,0,.107),p+Vector3(.54*s,0,.107),.057,.031,LINEN)
		for t:float in [-1.,1.]:
			k.beam(p+Vector3(.56*s,0,.107),p+Vector3(.389*s,.141*t,.107),.062,.032,LINEN)
		k.ball(p+Vector3(-.56*s,0,.083),Vector3.ONE*.061,IRON,6)


func _stump() -> void:
	k.cylinder(Vector3.ZERO,Vector3.UP*.76,.82,OAK,15,.67)
	k.cylinder(Vector3.UP*.759,Vector3.UP*.781,.616,HEMP,15)
	for i in 5:
		var r:=.106*(i+1)
		_arc(Vector3(-.028,.784,.02),Vector3.RIGHT*r,Vector3.BACK*r,.023,PINE)
	for i in 9:
		var v:=Vector3(cos(i*TAU/9.),0,sin(i*TAU/9.))
		k.cylinder(v*.58+Vector3.UP*.48,v*.919,.13,LOG,5,.054)


func _posters() -> void:
	for s:float in [-1.,1.]:
		k.box(Vector3(s*1.34,1.16,0),Vector3(.21,2.33,.19),OAK)
	k.box(Vector3(0,1.53,.07),Vector3(3.4,1.87,.16),PINE)
	k.box(Vector3(0,1.52,.123),Vector3(3.14,1.66,.077),LOG)
	for s:float in [-1.,1.]:
		k.box(Vector3(0,2.49,s*.19),Vector3(3.56,.115,.54),SEA,Basis(Vector3.RIGHT,s*.38))
	for i in 5:
		var p:=Vector3(-1.189+i*.59,1.46+.12*cos(i*2.7),.18)
		var b:=Basis(Vector3.BACK,sin(i*9.)*.15)
		k.box(p,Vector3(.531,.93,.023),LINEN if i%3 else HEMP,b)
		k.ball(p+b*Vector3(0,.364,.038),Vector3.ONE*.045,RUST,6)
		for j in 4:
			k.box(p+b*Vector3(0,.195-.14*j,.018),Vector3(.39-.061*(j%3),.028,.016),OAK,b)


func _bench() -> void:
	_fir(Vector3(-38,0,-12)/Plan.M,1.22,"TreeBench")
	for s:float in [-1.,1.]:
		k.box(Vector3(s*1.59,.613,-.148),Vector3(.172,1.23,.16),OAK)
		k.box(Vector3(s*1.59,.249,.42),Vector3(.172,.49,.16),OAK)
	for i in 3:
		k.box(Vector3(0,.486,.019+.213*i),Vector3(3.93,.11,.198),PINE)
	for i in 2:
		k.box(Vector3(0,.912+.251*i,-.058),Vector3(3.92,.223,.089),PINE)
		for s:float in [-1.,1.]:
			k.ball(Vector3(s*1.59,.912+.251*i,-.007),Vector3.ONE*.041,IRON,6)


func _rushes(p:Vector3) -> void:
	for i in 9:
		var a:=p+Vector3(i*.078,-.35,.12*sin(i))
		var b:=a+Vector3(-.29+.072*i,.87+.084*i,.13)
		_leaf(a,b,.07,MOSS.lerp(LEAF,.083*i))
		if i%3==0:
			k.cylinder(a,b,.018,MOSS,5)
			k.cylinder(b,b+Vector3.UP*.23,.052,OAK,6)


func _paper_ship() -> void:
	for i in 3:
		k.ball(Vector3((i-1)*.27,.086,.277),Vector3.ONE*.073,BEADS.values()[i])
	_portholes=_bake("亮窗")
	for s:float in [-1.,1.]:
		var nose:=Vector3(s*.96,.41,0)
		k.tri(nose,Vector3(0,.18,.32),Vector3(0,.18,-.32),HEMP)
		k.tri(Vector3(s*.64,.16,0),Vector3(0,.68,0),Vector3(0,.15,.284),LINEN)
		k.tri(Vector3(s*.64,.16,0),Vector3(0,.68,0),Vector3(0,.15,-.284),LINEN)
		for t:float in [-1.,1.]:
			k.quad(nose,Vector3(s*.53,-.21,.16*t),Vector3(0,-.21,.194*t),Vector3(0,.19,.32*t),PINE)
	for i in 3:
		k.cylinder(Vector3((i-1)*.27,.086,.18),Vector3((i-1)*.27,.086,.305),.091,LOG,12)
	_paper=_bake("折纸船")
	_portholes.reparent(_paper,false)
	_rushes(Vector3(1.22,0,.58))


func _shoal(id:String) -> void:
	k.ball(Vector3(0,.08,0),Vector3.ONE*.197,BEADS[id],12)
	k.ball(Vector3(-.078,.18,.142),Vector3.ONE*.044,LINEN)
	_glass[id]=_bake("玻璃珠")
	if id=="red": _rushes(Vector3(-.29,0,-.26))
	else:
		for i in 5:
			var p:=Vector3((i-2)*.267,-.161,.143*sin(i*2.))
			k.ball(p,Vector3(.211,.192,.26),PINE.lerp(STONE,.63) if id=="yellow" else IRON.lightened(.2))


func _flowers() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=185
	for i in 260:
		var v:=Vector2.from_angle(rng.randf_range(0,TAU))*Vector2(305,137)*sqrt(rng.randf())/Plan.M
		var p:=Vector3(v.x,0,v.y)
		var head:=p+Vector3(.149*sin(i*7),.29+.019*(i%11),.08*cos(i*2))
		var c:Color=[LINEN,GOLD,Color("fff3ec"),Color("f7aec4")][i%4]
		k.beam(p,head,.023,.023,MOSS)
		_leaf(p.lerp(head,.4),head+Vector3(.11,0,.06),.04,LEAF)
		for j in 5:
			var a:=TAU*j/5.+i
			var u:=Vector3(cos(a),-.47*sin(a),sin(a))
			var n:=Vector3(-sin(a),-.47*cos(a),cos(a))
			k.quad(head,head+(u+n)*.061,head+u*.132,head+(u-n)*.061,c)
		k.ball(head,Vector3.ONE*.041,Color("ed9034"),4)
