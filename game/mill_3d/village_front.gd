extends "res://mill_3d/house.gd"

## 复用试样的木构、瓦排、门窗、花槽和灯具。南面留出一米多给台阶和铺面。
const Stock = preload("res://mill_3d/village_stock.gd")
const TownHouse = preload("res://mill_3d/town/landscape_house.gd")
const Life = preload("res://mill_3d/village_life.gd")
const Counter = preload("res://mill_3d/village_counter.gd")
var counter: Counter
var life := Life.new()
var kit_finish: ShaderMaterial
var chalk: Label3D
var _id: String
var _tiles: Color
var _home: bool
var _two: bool
var _style: int
var _wares := Stock.new()


func construct(site: Dictionary, size_m: Vector2, font: SystemFont) -> MeshInstance3D:
	_id = name
	_font = font
	_home = _id.begins_with("H")
	_style = int(_id.trim_prefix("H"))
	_two = site.levels == 2
	var mesh: MeshInstance3D
	if _id in ["01", "H02"]:
		build(_id == "01")
		for part in get_children():
			if part is MeshInstance3D: mesh = part
	else:
		rng.seed = 536 + _style * 97
		_wares.k = k
		if _id in ["14","15","16"]:
			_stall(size_m,site.title)
		else:
			_tiles = Color(TownHouse.ROOFS[_style-1] if _home else TownHouse.TILES[_id])
			w = size_m.x * .5 - .62
			d = size_m.y * .5 - 1.01
			h = 5.55 if _two else 3.28
			if _id in ["03","09","10"]: h = 3.72
			if _id == "02": h = 3.22
			_body()
			_roofline()
			_entry(site.title, [_tiles,TEAL,CUT,Color("984335")][_style % 4] if _home else _tiles)
			_front()
			if _id=="05": _bakery()
			elif _id in ["03","04","07","12","17","H01","H05","H08","H09","H11"]:
				_vine(-1. if _style%2==0 else 1.,1.5)
		mesh = k.bake(self)
		mesh.name = "屋身"
		if _wares.stage!=Vector3.ZERO:
			counter = Counter.new()
			add_child(counter)
			counter.position = _wares.stage
			counter.build(_id)
	# 檐尖、花槽、摊布和吊粮架都收进批准的占地。门轴留在开间中央。
	# 水轮随后在渠内另行安装，轴线与水面高度保持独立。
	var box := mesh.get_aabb()
	var fit := Vector3(
		minf(1.,(size_m.x*.5-.01)/maxf(absf(box.position.x),absf(box.end.x))),
		1.,minf(1.,(size_m.y-.02)/box.size.z))
	var delta := Vector3.FORWARD*box.get_center().z*fit.z
	for part: Node3D in get_children():
		part.scale *= fit
		part.position = part.position*fit + delta
	if chimney!=Vector3.ZERO: chimney = chimney*fit + delta
	life.shell = mesh
	kit_finish = mesh.material_override
	# 烘焙后只保留网格，释放各栋构建时的顶点数组。
	k = null
	_wares = null
	return mesh


func _entry(title:="",paint:=Color.TRANSPARENT) -> void:
	var p := Vector3(0,0,d+.202)
	var tint := paint if paint.a>0 else Color("a45527") if mill else Color("4c8171")
	if _id=="05": tint = Color("ae5928")
	life.door(self,k,p,tint,_id=="05")
	var center := p+Vector3(0,2.554,1.23) if _id=="H02" else p+Vector3(0,2.625,.32)
	_plaque(center,title if title!="" else ("水磨坊" if mill else "织工家"))
	_lamp(p+Vector3(1.36,1.878,.212))


func _balcony() -> void:
	# 织工家单独保留原试样的栏杆与花箱，新布料绕栏杆挂下。
	var at := Vector3(0,2.57,d+.64)
	k.box(at,Vector3(2*w+.22,.202,1.27),LOG)
	k.box(at+Vector3.UP*.098,Vector3(2*w+.22,.084,1.29),CUT)
	for i in 21:
		var x := (i-10)*w/10.
		var base := at+Vector3(x,0,.56)
		var width := .146 if i%5==0 else .077
		k.box(base+Vector3.UP*.543,Vector3(width,.843,width),OAK)
		if i%5==0:
			k.box(base+Vector3.UP*.98,Vector3(.19,.187,.19),CUT)
			if i!=10: k.beam(base-Vector3(.0,.087,.16),base-Vector3(0,.897,1.15),.176,.176,OAK)
	k.box(at+Vector3(0,.93,.56),Vector3(2*w+.17,.128,.19),CUT)
	for s: float in [-1.,1.]:
		k.box(at+Vector3(w*s,.93,-.039),Vector3(.148,.126,1.313),CUT)
		for j in 3:
			k.box(at+Vector3(w*s,.536,-.39+j*.339),Vector3(.075,.763,.075),OAK)
		_planter(at+Vector3(w*.743*s,.823,.783),1.84)
	life.hang(self,k,at+Vector3(0,.979,.664),3.89,5)


func _body() -> void:
	var wooden := _id in ["09","10","12","18"]
	var plaster: Color = [Color("f5dfbc"),Color("ffe6c6"),Color("efcfaa"),Color("efdbbe")][_style%4]
	k.box(Vector3.UP*h*.5, Vector3(2*w,h,2*d), OAK if wooden else plaster)
	k.box(Vector3.UP*.22,Vector3(2*w+.19,.44,2*d+.19),MORTAR)
	for y: float in [h,3.11] if _two and _id!="02" else [h]:
		k.box(Vector3.UP*(y-.075),Vector3(w*2+.31,.22,d*2+.34),LOG)
		k.box(Vector3.UP*(y+.017),Vector3(w*2+.35,.061,d*2+.38),CUT)
	for s: float in [-1.,1.]:
		# 基脚收在屋身上，背面和侧墙同样有窗、拉梁、石脚。
		var n := ceili(2*w/.88)
		for i in n:
			var span := 2*w/n
			k.box(Vector3((i+.5)*span-w,.215,s*(d+.091)),Vector3(span-.018,.402,.107),_stone())
		for j in 2 if _two and _id!="02" else 1:
			var level := 1.69+j*2.48
			_glass(Vector3(s*w,level,0.),1.12,1.26,s*PI/2,false)
			_glass(Vector3(s*.57*w,level,-d),1.21,1.26,PI,false)
		for z: float in [-d,-d*.49,d*.49,d]:
			var p := Vector3(w*s,0,z)
			k.box(p+Vector3.UP*h*.5,Vector3(.203,h,.209),OAK)
			k.box(p+Vector3.UP*.26,Vector3(.33,.52,.33),_stone())
			if absf(z)>=d: continue
			for direction: float in [-1.,1.]:
				k.beam(p+Vector3.UP*(h-.91),p+Vector3(0,h-.13,direction*.7),.12,.125,OAK)
		for x: float in [-w,-1.66,1.66,w]:
			var p := Vector3(x,0,s*d)
			k.box(p+Vector3.UP*h*.5,Vector3(.224,h,.241),LOG if wooden else OAK)
			for j: float in [-1.,1.]:
				if absf(x+j*.8)>w: continue
				k.beam(p+Vector3.UP*(h-.86),p+Vector3(j*.72,h-.1,0),.123,.13,OAK)
		if wooden:
			for j in ceili(h/.24):
				k.box(Vector3(0,.11+j*.24,s*(d+.021)),Vector3(2*w,.231,.083),CUT.darkened(rng.randf_range(.0,.18)))
				k.box(Vector3(s*(w+.021),.11+j*.24,0),Vector3(.083,.231,2*d),CUT.darkened(rng.randf_range(.0,.18)))
	for j in 3:
		var depth := 1.29-j*.16
		k.box(Vector3(0,.06+j*.12,d+depth*.5),Vector3(2.89-j*.23,.115,depth),Color("d7bb95"))
		k.box(Vector3(0,.125+j*.12,d+depth-.066),Vector3(2.94-j*.23,.045,.168),IVORY)


func _roofline() -> void:
	if _id=="02":
		_belfry()
		return
	var across := w>4.65 or _id in ["04","H01","H04","H06","H08","H11"]
	var rise := minf((d+.6 if across else w+.51)*.71,3.3)
	if _id in ["07","10","18"]: rise *= .71
	if across:
		_gable(Vector3.UP*h,d+.58,w+.52,rise,PI*.5,_tiles)
		if _id in ["03","05","06","17","H08"]:
			var depth := d*.47
			_gable(Vector3(0,h,d+.7-depth),minf(w*.42,2.67),depth,rise*.93,0.,_tiles)
			_round_window(Vector3(0,h+rise*.32,d+.35),rise*.16)
	else:
		_gable(Vector3.UP*h,w+.51,d+.57,rise,0.,_tiles)
		_round_window(Vector3(0,h+rise*.32,d+.229),rise*.164)
	if _home or _id in ["05","11"]:
		var side := 1. if _style%2==0 else -1.
		var x := w*.61*side
		var z := -d*.29
		var base := h+rise*(1.-(absf(z)/(d+.58) if across else absf(x)/(w+.51)))
		var chimney_height := 2.25 if _id=="05" else 1.56
		chimney = Vector3(x,base+chimney_height,z)
		var steps := ceili((chimney_height+.48)/.23)
		for i in steps:
			var p := chimney-Vector3.UP*(.12+i*.23)
			k.box(p,Vector3(.76,.229,.71),MORTAR)
			for s: float in [-1.,1.]:
				var tone := Color("ac583c").lerp(Color("d97f51"),rng.randf())
				k.box(p+Vector3(0,0,s*.344),Vector3(.76,.204,.044),tone)
				k.box(p+Vector3(s*.38,0,0),Vector3(.031,.212,.71),tone)
		k.box(chimney,Vector3(.95,.181,.902),IVORY)
		k.box(chimney+Vector3.UP*.098,Vector3(.66,.028,.603),DEEP)


func _belfry() -> void:
	# 两座钟亭各有一口铜钟，钟架开敞，拉绳穿过楼板。
	k.box(Vector3.UP*h,Vector3(w*2+.44,.24,d*2+.48),CUT)
	for s: float in [-1.,1.]:
		var foot := Vector3(s*w*.5,h,d*.42)
		var top := foot+Vector3.UP*2.91
		for a: float in [-1.,1.]:
			for b: float in [-1.,1.]:
				var p := foot+Vector3(1.73*a,0,1.54*b)
				k.box(p+Vector3.UP*1.44,Vector3(.244,2.91,.244),OAK)
				k.beam(p+Vector3.UP*1.91,p+Vector3(-a*.73,2.8,0),.173,.186,CUT)
		k.box(top,Vector3(w-.12,.239,4.25),LOG)
		k.box(top+Vector3.UP*.124,Vector3(w-.08,.12,4.29),GOLD)
		for i in 4:
			var axis := Basis(Vector3.UP,i*PI*.5)
			for j in 9:
				var a := 2.14-j*.227
				var b := a-.25
				var p := top+Vector3.UP*(.153+j*.38)
				var q := p+Vector3.UP*.427
				k.quad(p+axis*Vector3(-a,0,a),q+axis*Vector3(-b,0,b),
					q+axis*Vector3(b,0,b),p+axis*Vector3(a,0,a),_tiles.lightened((j%3)*.043))
			k.beam(top+axis*Vector3(2.108,.17,2.108),top+Vector3.UP*3.68,.091,.087,TEAL)
		k.cylinder(top+Vector3.UP*3.42,top+Vector3.UP*4.48,.064,GOLD)
		k.ball(top+Vector3.UP*3.75,Vector3.ONE*.169,GOLD)
		var bell := foot+Vector3.BACK*.47
		k.cylinder(bell+Vector3.UP*2.14,bell+Vector3.UP*2.91,.119,LOG)
		k.cylinder(bell+Vector3.UP*.94,bell+Vector3.UP*1.29,.972,GOLD,16,.69)
		k.cylinder(bell+Vector3.UP*1.29,bell+Vector3.UP*2.03,.69,Color("ce7d29"),16,.54)
		k.cylinder(bell+Vector3.UP*2.03,bell+Vector3.UP*2.28,.54,GOLD,16,.17)
		k.ball(bell+Vector3.UP*.894,Vector3.ONE*.232,CUT)
		k.cylinder(bell+Vector3.UP*.88,bell,.034,IVORY)
	# 连接背面与两座钟亭。后坡瓦顶低于钟檐。
	_gable(Vector3(0,h,-d*.59),d*.49,w+.21,1.52,PI*.5,_tiles)


func _front() -> void:
	for s: float in [-1.,1.]:
		var center := (w+1.66)*.5*s
		var bay := w-1.93
		var base := Vector3(center,0,d+.12)
		if _two and _id!="02":
			_glass(base+Vector3.UP*4.28,minf(bay-.31,1.59),1.25,0.,false)
		if s<0 and _id in ["04","07"]:
			life.hang(self,k,base+Vector3(0,2.13,.17),minf(bay,3.47),1 if _id=="04" else 4)
			continue
		if _wares.shop(_id,base,bay,s): continue
		var width := minf(bay-.39,1.79)
		_glass(base+Vector3.UP*1.62,width,1.31,0.,false)
		if s<0 or _id in ["03","12","17","H09","H08","H05"]:
			_flower_box(base+Vector3(0,.91,.29),width+.24)
		if bay>2.59:
			for side: float in [-1.,1.]:
				var at := base+Vector3((width*.5+.31)*side,1.62,.072)
				k.box(at,Vector3(.39,1.51,.13),_tiles)
				k.beam(at+Vector3(-.15,-.59,.08),at+Vector3(.15,.59,.08),.091,.06,_tiles.darkened(.27))
	if _two and _id!="02":
		_glass(Vector3(0,4.28,d+.03),1.46,1.25,0.,false)
		if _home:
			k.box(Vector3(0,3.097,d+.61),Vector3(2*w+.29,.177,1.24),LOG)
			k.box(Vector3(0,4.01,d+1.104),Vector3(2*w+.26,.112,.165),CUT)
			for i in 19:
				var x := (i-9)*w/9.
				var width := .141 if i%3==0 else .07
				k.box(Vector3(x,3.54,d+1.1),Vector3(width,.94,width),OAK)
				if i%3==0 and i!=9:
					k.beam(Vector3(x,3.,d+1.09),Vector3(x,2.4,d+.11),.124,.12,LOG)
			if _id in ["H05","H09"]:
				life.hang(self,k,Vector3(0,4.08,d+1.174),3.32,4)
			else:
				_flower_box(Vector3(0,3.85,d+1.17),1.74)
	if _id=="03":
		_wares.banner(Vector3(-w+.31,h-.25,d+.36),_tiles)


func _flower_box(p: Vector3,width: float) -> void:
	k.box(p,Vector3(width,.243,.35),OAK)
	k.box(p+Vector3.UP*.094,Vector3(width+.055,.079,.389),CUT)
	for i in ceili(width/.119):
		var q := p+Vector3(-width*.44+i*.109,rng.randf_range(.176,.295),rng.randf_range(-.11,.1))
		k.ball(q,Vector3(.136,.127,.143),Color("447c41").lerp(Color("99b640"),rng.randf()),5)
		q += Vector3(0,.106,.078)
		var c: Color = [Color("f55638"),Color("ffd04e"),Color("fff9cc"),Color("ff9366")][(_style+i)%4]
		k.ball(q,Vector3(.087,.069,.053),c,5)
		k.ball(q+Vector3.BACK*.051,Vector3.ONE*.034,GOLD,4)


func _vine(side: float, length: float) -> void:
	# 藤蔓从檐柱沿横梁爬上去。叶片聚在木架上，留空窗面与铺名。
	var root := Vector3(side*(w-.044),h-.19,d+.25)
	for i in 4:
		var origin := root-Vector3.RIGHT*side*i*.281
		var tip := origin
		var n := ceili(length*(1.-i*.194)/.141)
		for j in range(-2,n):
			var p := origin+Vector3(.071*sin(i+j*.86),-.145*j,.072*cos(1.63*i+.7*j))
			k.beam(tip,p,.021,.026,Color("687030"))
			var leaf := Color("357344").lerp(Color("b7c542"),rng.randf_range(.11,.84))
			for sign_x: float in [-1.,1.]:
				var leaf_tip := p+Vector3(sign_x*.191,-.166,.096)
				var fold := p.lerp(leaf_tip,.5)+Vector3.BACK*.064
				var vein := Vector3(.081,sign_x*.092,.021)
				k.tri(p,fold-vein,leaf_tip,leaf)
				k.tri(p,leaf_tip,fold+vein,leaf.lightened(.136))
			if (i*7+j)%4==2:
				k.ball(p+Vector3.BACK*.109,Vector3(.086,.083,.076),Color("f89c72") if j%3 else IVORY,5)
			tip = p


func _bakery() -> void:
	var bay := (w+1.66)*.5
	for s: float in [-1.,1.]:
		_vine(s,2.89)
		var window := Vector3(bay*s,4.28,d+.244)
		_planter(window+Vector3(0,-.696,.225),2.01)
		for side: float in [-1.,1.]:
			var hinge := window+Vector3(side*1.232,0,-.104)
			k.box(hinge,Vector3(.612,1.479,.134),Color("315968"))
			for j in 6:
				var slat := hinge+Vector3(0,.154*(j-2.5),.086)
				k.box(slat,Vector3(.483,.103,.149),Color("448889"),Basis(Vector3.RIGHT,.26))
			for y: float in [-.577,.577]:
				k.box(hinge+Vector3(0,y,.075),Vector3(.627,.104,.079),TEAL)
				k.ball(hinge+Vector3(side*.198,y,.133),Vector3.ONE*.039,GOLD,6)
		var eave := Vector3(1.057*s,2.966,d+.409)
		k.beam(eave-Vector3.UP*.17,eave+Vector3.UP*.191,.072,.11,FLASH)
		k.ball(eave+Vector3(.0,.122,.057),Vector3.ONE*.043,GOLD,6)
	for y: float in [2.401,2.848]:
		k.box(Vector3(0,y,d+.664),Vector3(2.341,.026,.018),Color("e8b355"))
	# 面包篮下方的黑板跟店内起名同步，字刻在柜台上，不随镜头转向。
	var board := Vector3(bay,.443,d+1.207)
	k.box(board,Vector3(3.272,.608,.092),Color("dea052"))
	k.box(board+Vector3.BACK*.051,Vector3(3.174,.513,.022),Color("284343"))
	chalk = Label3D.new()
	chalk.name = "今日面包"
	chalk.position = board+Vector3.BACK*.074
	chalk.text = "今日试吃"
	chalk.font = _font
	chalk.font_size = 80
	chalk.pixel_size = .0037
	chalk.modulate = Color("fff5cd")
	chalk.outline_size = 0
	add_child(chalk)
	var pot := Vector3(-1.873,0,d+.796)
	k.cylinder(pot,pot+Vector3.UP*.513,.224,Color("b35c39"),12,.328)
	k.cylinder(pot+Vector3.UP*.478,pot+Vector3.UP*.579,.364,Color("ce8248"))
	for j in 15:
		var dir := Vector3(cos(j*2.4),0,sin(j*2.4))
		var at := pot+dir*.091*sqrt(j)+Vector3.UP*(.946-j*.02)
		k.ball(at-Vector3.UP*.095,Vector3(.158,.177,.127),Color("609431"),6)
		for i in 5:
			var q := at+Vector3(cos(i*TAU/5.),sin(i*TAU/5.),0)*.062
			k.ball(q,Vector3(.058,.055,.035),[Color("ff9374"),IVORY,Color("ffaac5")][j%3],5)
		k.ball(at+Vector3.BACK*.025,Vector3.ONE*.044,GOLD,6)
	_planter(Vector3(0,3.609,d+.319),1.79)


func _stall(size_m: Vector2,title: String) -> void:
	var color: Color = {"14":TEAL,"15":Color("c95436"),"16":Color("5c699f")}[_id]
	w = size_m.x*.5-.12
	d = size_m.y*.5-.17
	for x: float in [-w+.22,w-.22]:
		for z: float in [-d+.33,d-.38]:
			k.box(Vector3(x,1.45,z),Vector3(.164,2.9,.164),LOG)
			k.beam(Vector3(x,2.14,z),Vector3(x-signf(x)*.67,2.82,z),.105,.14,CUT)
		k.box(Vector3(x,2.82,0),Vector3(.17,.182,2*d-.56),OAK)
	for s: float in [-1.,1.]:
		k.box(Vector3(0,2.794,s*(d-.345)),Vector3(2*w-.2,.151,.161),OAK)
		for i in 11:
			var strip := w*2/11
			var x := (i-5)*strip
			var dye := color if i%2==0 else IVORY
			k.box(Vector3(x,3.239,s*d*.5),Vector3(strip+.002,.068,sqrt(d*d+.625)),
				dye,Basis(Vector3.RIGHT,s*atan(.79/d)))
			k.box(Vector3(x,2.751,s*d),Vector3(strip,.243,.068),dye)
			k.ball(Vector3(x,2.64,s*d),Vector3(strip*.501,.143,.038),dye)
	_plaque(Vector3(0,2.721,d+.146),title)
	_lamp(Vector3(w-.33,1.977,d-.214))
	_wares.market(_id,w,d)
