extends "res://mill_hills/terrain.gd"
## 体量、立面和街道物件。以整栋为单位处理镜头遮挡。
const Boughs=preload("res://mill_hills/boughs.gd")
const HouseKit = preload("res://mill_hills/house_kit.gd")
const WindowGoods=preload("res://mill_hills/window_goods.gd")
const Frontage = preload("res://mill_hills/frontage.gd")
const WOOD := Frontage.WOOD
const TRIM := Frontage.TRIM
const STONE := Color("a2947b")
const GLASS := Color(.44,.62,.65,.28)
const Timber = preload("res://mill_hills/timber.gd")
const Design = preload("res://mill_hills/designs.gd")
const Roofs = preload("res://mill_hills/roofs.gd")
const MillWheel = preload("res://mill_3d/wheel.gd")
var belfry := preload("res://mill_hills/belfry.gd").new()
const RailClearance = preload("res://mill_hills/rail_clearance.gd")
var lamp_points:Array[Vector2]=[]
var gallery_posts:=PackedVector2Array()
var pendants:=PackedVector3Array()
var street_lamps:=preload("res://mill_hills/lanterns.gd").new()
var wheat_material:=ShaderMaterial.new()
var flock:=preload("res://mill_hills/flock.gd").new()
var canopy:=ShaderMaterial.new()
var house_finish := ShaderMaterial.new()
var occluders: Array[Dictionary]=[]
var construction: Node3D
var sign_choice := 0
var phase := 1
var basin:=preload("res://mill_hills/basin.gd").new()
var wheel := MillWheel.new()
const WALKWAY := [Vector2(113,49),Vector2(127,46),Vector2(141,47),Vector2(150,52)]
const PAVILION := Vector2(127,52)

func _piece(mesh: MeshInstance3D,caption: Label3D=null) -> void:
	occluders.append({"mesh":mesh,"box":mesh.global_transform*mesh.get_aabb(),"label":caption})

func _sign(parent: Node3D,text: String,at: Vector3,angle: float,size: float) -> Label3D:
	var label := Label3D.new()
	label.text=text
	label.font_size=58
	label.pixel_size=size/58.
	label.modulate=Color("ffedbb")
	label.outline_modulate=Color("413128")
	label.outline_size=7
	label.position=at
	label.rotation.y=angle
	parent.add_child(label)
	return label

func _wall(k,poly: PackedVector2Array,floor_y: float,h: float,tone: Color) -> void:
	var high := floor_y+h
	for j in poly.size():
		var a := poly[j-1]
		var b := poly[j]
		var u := Vector3(a.x,high,a.y)
		var v := Vector3(b.x,high,b.y)
		var base := minf(floor_y,minf(ground_y(a),ground_y(b)))-1.5
		k.quad(Vector3(a.x,base,a.y),u,v,Vector3(b.x,base,b.y),Color(tone,.65))
		k.beam(u,v,.17,.19,WOOD)
		k.beam(u-Vector3.UP*h,v-Vector3.UP*h,.27,.29,STONE)
		k.beam(Vector3(a.x,base,a.y),u,.16,.16,WOOD)

func _roof(k,at: Vector3,w: float,d: float,rise: float,color: Color,rot: Basis) -> void:
	var left := at-rot.x*w*.5
	var right := at+rot.x*w*.5
	var a := left+Vector3.UP*rise
	var b := right+Vector3.UP*rise
	for s in [-1.,1.]:
		var e: Vector3 = rot.z*d*.5*s
		# 顺坡错缝铺瓦，坡脚压暗。使用面片，瓦片不各占一个节点。
		var rows := ceili(a.distance_to(left+e)/.51)
		var count := ceili(w/.68)
		for row in rows:
			var t := float(row)/rows
			var u := float(row+1)/rows
			var top := a.lerp(left+e,t)
			var low := a.lerp(left+e,u)
			var offset := .5*(row%2)
			for j in count+row%2:
				var x0 := rot.x*w*maxf(0.,j-offset)/count
				var x1 := rot.x*w*minf(count,j+1.-offset)/count
				var tile := color.darkened(.115*u+.065*sin(j*97.2+row*17.81))
				Roofs.tile(k,top+x0,top+x1,low+x0,low+x1,tile)
		k.beam(left+e,right+e,.15,.17,WOOD)
		k.beam(left+e,a,.14,.14,WOOD)
		k.beam(right+e,b,.14,.14,WOOD)
	k.tri(left-rot.z*d*.5,a,left+rot.z*d*.5,TRIM)
	k.tri(right-rot.z*d*.5,b,right+rot.z*d*.5,TRIM)
	k.beam(a,b,.28,.28,WOOD)

func _house(h:Dictionary,atlas:Image,index:int) -> void:
	var id: String=h.id
	var d: Vector2=h.door
	var angle: float=-deg_to_rad(h.angle)
	var rot := Basis(Vector3.UP,angle)
	var w: float=h.size.x
	var depth_m: float=h.size.y
	var level := ground_y(d)
	var front := Vector3(d.x,level,d.y)
	var mid := front-rot.z*depth_m*.5
	var k:=HouseKit.new(mid,rot,w,depth_m)
	var tall: float=3.52 if h.floors==1 else 6.24
	var tone: Color = [Color("efd8a3"),Color("f2c184"),Color("ece2c4"),Color("e8b789")][abs(id.hash())%4]
	var style:=Design.new(h) if Design.RECORDS.has(id) else null
	var roof:Color=style.paint if style else {"L01":Color("bf5037"),"L02":Color("416787"),"N02":Color("37747d"),"N03":Color("bd603e")}[id]
	if style and style.home:
		tone=[Color("fae4b4"),Color("d5e0ce"),Color("efbd91"),Color("f1d4c6"),Color("d8e1e6")][style.variant%5]
	if id=="03":tall=4.65
	if id=="02":tall=9.55
	_wall(k,h.outline,level,tall,tone)
	var peak:float=style.rise(h.size) if style else clampf(depth_m*.27,1.25,3.6)
	if id=="02":
		belfry.build(self,k,mid,rot)
	elif id in ["N02","N03"]:
		Timber.new().workshop(k,h,level,tall,peak,roof)
	else:
		var width_pad := .04 if id in ["L01","L02","03","04"] else .28
		if id=="L02":
			peak=3.23
			_roof(k,mid+Vector3.UP*tall,depth_m+.36,w+width_pad,peak,roof,rot*Basis(Vector3.UP,PI*.5))
		elif style:
			Roofs.new().build(self,k,mid+Vector3.UP*tall,rot,w+width_pad,depth_m+.36,peak,roof,style.form,style.cap)
		else:
			_roof(k,mid+Vector3.UP*tall,w+width_pad,depth_m+.36,peak,roof,rot)
		if id in ["L01","L02"]:
			var bay := front+rot*Vector3(2.78 if id=="L01" else -2.9,1.6,.82)
			k.box(bay,Vector3(1.72 if id=="L01" else 2.5,1.6,.14),GLASS)
			k.box(bay+Vector3.UP*.86,Vector3(2.65,.14,1.4),roof)
			k.box(Vector3(bay.x,level+tall,bay.z-.43),Vector3(2.65,.16,1.03),roof)
		if id=="01":
			_roof(k,front+Vector3.UP*tall-rot.z*1.8,4.72,4.32,2.26,roof,rot*Basis(Vector3.UP,PI*.5))
			# 一对朝街气窗，窗底嵌进主坡。
			for s:float in [-1.,1.]:
				var sill:=front+Vector3.UP*7.13+rot.x*s*4.36-rot.z*1.75
				k.box(sill+Vector3.UP*.42-rot.z*.91,Vector3(1.54,1.06,1.82),TRIM,rot)
				k.box(sill+Vector3.UP*.435+rot.z*.04,Vector3(1.12,.82,.11),WOOD,rot)
				for edge in [-1.,1.]:
					k.box(sill+Vector3.UP*.43+rot.z*.112+rot.x*edge*.242,Vector3(.405,.64,.052),Frontage.LIGHT,rot)
				_roof(k,sill+Vector3.UP*.94-rot.z*.92,2.38,1.95,.81,roof,rot*Basis(Vector3.UP,PI*.5))
		if id in ["03","05","C04","L05"]:
			var ridge := front+Vector3.UP*(tall+.05)
			_roof(k,ridge-rot.z*1.1,3.2,4.6,2.3,roof,rot*Basis(Vector3.UP,PI*.5))
			k.cylinder(ridge+Vector3.UP*.89+rot.z*.44,ridge+Vector3.UP*.89+rot.z*.57,.48,WOOD)
		if id in ["05","N07","N12"]:
			k.box(mid+rot.x*(w*.31)+Vector3.UP*(tall+peak*.67),Vector3(.85,peak+1.45,.85),STONE,rot)
			k.box(mid+rot.x*(w*.31)+Vector3.UP*(tall+peak*1.17+.68),Vector3(1.02,.21,1.02),WOOD,rot)
	if id not in ["N02","N03"]:Timber.new().build(k,h,front,rot,tall,peak,roof,style)
	# 门槛、招牌和窗户固定在真实的正立面。
	k.box(front+Vector3.UP*1.16+rot.z*.04,Vector3(1.8,2.35,.12),WOOD,rot)
	for s in [-1.,1.]:
		k.box(front+Vector3.UP*1.05+rot.z*.135+rot.x*.4*s,Vector3(.75,2.,.12),Frontage.LEAF if id=="05" else roof,rot)
	_shop(k,id,front,rot)
	var board := front+Vector3.UP*2.84+rot.z*.14
	var board_width := maxf(3.,h.name.length()*.49+.58)
	k.box(board,Vector3(board_width,.8,.22),Color("573d30"),rot)
	Frontage.new().decorate(k,h,front,rot,tall,roof,board_width,style)
	var mesh: MeshInstance3D=k.bake(self)
	mesh.material_override=house_finish
	k.stamp(atlas,index,mesh)
	mesh.set_instance_shader_parameter("levels",Vector2(level,level+tall))
	mesh.name="Lot_"+id
	_piece(mesh,_sign(self,h.name,board+rot.z*.14,angle,.435))
	# 斜向住宅的世界包围盒会包住门前空地。用房屋局部轴再判断一次。
	var lot:=occluders.back() as Dictionary
	lot["world_to_lot"]=Transform3D(rot,mid).affine_inverse()
	var shell:=AABB(Vector3(-w*.5,-2.,-depth_m*.5),Vector3(w,lot.box.end.y-level+2.,depth_m))
	if id in ["N02","N03","L01","L02"]:
		for p:Vector2 in h.outline:
			shell=shell.expand(lot.world_to_lot*Vector3(p.x,level,p.y))
	lot["shell"]=shell.grow(.2)

func _garden() -> void:
	_trees()
	_backdrop()
	basin.name="Fountain"
	basin.position=xyz(Vector2(142,76),.57)
	add_child(basin)
	basin.build()
	var k=Kit.new()
	var pole := xyz(Vector2(128,113))
	old_roots.append(pole)
	k.cylinder(pole,pole+Vector3.UP*5,.76,WOOD,9,.42)
	# 老树的根脚收在图纸轮廓里，枝头由深到浅分层。
	for j in 9:
		var axis:=Vector3.RIGHT.rotated(Vector3.UP,TAU*j/9.)
		k.cylinder(pole+axis*.68-Vector3.UP*.06,pole+axis*.47+Vector3.UP*(1.1+.27*(j%4)),.187,Color("68402e"),7,.072)
	for i in 5:
		var branch := pole+Vector3.UP*5+Vector3.FORWARD.rotated(Vector3.UP,TAU*i/5)*1.86
		k.beam(pole+Vector3.UP*2.4,branch,.4,.4,WOOD)
		var outward:Vector3=(branch-pole).slide(Vector3.UP).normalized()
		Boughs.crown(k,branch+Vector3.UP*.6,Vector3(2.56,2.08,2.51),1,i,outward)
		for j in 7:
			var axis:=Vector3.RIGHT.rotated(Vector3.UP,TAU*j/7.+i)
			var tip:=branch+axis*2.+Vector3.UP*(.56+.49*(j%3))
			var joint:=branch+axis*.91+Vector3.UP*.18
			k.cylinder(branch,joint,.19,WOOD,7,.135)
			k.cylinder(joint,tip,.137,WOOD,7,.059)
			Boughs.crown(k,tip,Vector3(1.45,1.3+.26*sin(i+j),1.36),1 if j%3==0 else 2,i*55+j,axis)
	# 树脚的小菌群收在广场原有树穴内。
	for i in 7:
		var dir:=Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
		var root:=pole+dir*.727
		var tip:=root+Vector3.UP*(.098+.036*sin(i))
		k.cylinder(root-Vector3.UP*.028,tip,.034,TRIM,6,.021)
		k.cylinder(tip,tip+Vector3.UP*.077,.108,Color("be6340"),8,.027)
	var oak:MeshInstance3D=k.bake(self)
	oak.material_override=canopy
	_piece(oak)
	_colonnade()
	preload("res://mill_hills/outdoors.gd").new().build(self)

func _trees() -> void:
	# 分区合批，避免远处树林共用一个覆盖全镇的遮挡盒。顶点相对树根，风力按树高计算。
	canopy.shader=preload("res://mill_hills/canopy.gdshader")
	var groups:={}
	for i in layout.trees.size():
		var t:Array=layout.trees[i]
		var p:=xyz(point(t))
		var tile:=Vector2i(floori(p.x/18.),floori(p.z/18.))
		if not groups.has(tile):groups[tile]={"builder":Kit.new(),"foot":p}
		var k=groups[tile].builder
		p-=Vector3(groups[tile].foot)
		var h:float=t[2]
		Boughs.grow(k,p,h,int(t[3]),i)
	for batch in groups.values():
		var grove:MeshInstance3D=batch.builder.bake(self)
		grove.position=batch.foot
		grove.material_override=canopy
		_piece(grove)

func _backdrop() -> void:
	# 巡览边缘住宅时延续可走范围之外的山坡。分边烘焙，避免遮挡盒跨过全镇。
	for edge in [0,width]:
		var verge=Kit.new()
		var sign_x:=1. if edge==width else -1.
		for z in depth:
			var a:=Vector3(edge,_height(edge,z),z)
			var b:=Vector3(edge,_height(edge,z+1),z+1)
			var off:=Vector3(42.*sign_x,3.,0)
			verge.quad(a,b,b+off,a+off,Color("87a556"))
			if z%3==0:
				var p:=a+Vector3(sign_x*(2.7+4.3*absf(sin(z*1.48))),-.163,0)
				var h:=3.69+1.48*cos(z*.27)
				Boughs.far_pine(verge,p,h,Color("42714c"),z*.86)
		_piece(verge.bake(self))
	var k=Kit.new()
	for layer in 3:
		var shade:Color=[Color("709456"),Color("669480"),Color("729a9d")][layer]
		var z:float=-layer*17.
		for i in range(-50,width+50,2):
			var a:=_ridge(i,z)
			var b:=_ridge(i+2,z)
			var c:=_ridge(i+2,z-17.)
			var d:=_ridge(i,z-17.)
			k.tri(a,b,c,shade)
			k.tri(c,d,a,shade)
			for n in 3:
				var f:=sin(i*32.7+z*2.5+n*7.47)
				if f<-.49 or (layer==0 and absf(i-58.)<3.7):continue
				var p:=a.lerp(d,.18+n*.302+.133*f)-Vector3.UP*.64+Vector3.RIGHT*f*.91
				var h:=2.67+sin(i*.7+z+3.1*n)*1.03
				Boughs.far_pine(k,p,h,shade.darkened(.43+f*.074),f*4.3)
	# 水渠在画面北缘从石拱下流出，全部拱石和草坡在可走区外。
	var mouth:=Vector3(58.48,_height(58,0),-.22)
	for s:float in [-1.,1.]:
		for j in 6:
			var foot:=mouth+Vector3(s*(2.38+j*.875),-.2,-1.31-absf(sin(j*2.17)))
			k.ball(foot,Vector3(1.36,1.61+.56*cos(j),1.32),Color("77796c").lightened(.035*j),8)
			k.ball(foot+Vector3.UP*1.165,Vector3(1.46,.82+.42*cos(j),1.41),Color("608043"),8)
	k.cylinder(mouth-Vector3.BACK*.24,mouth-Vector3.BACK*.09,1.84,Color("1f3333"),30)
	for i in 15:
		var angle:=(i+.5)*PI/15.
		var stone:=mouth+Vector3(cos(angle),sin(angle),0)*2.015
		k.box(stone,Vector3(.49,.431,.41),STONE.lightened(.055*(i%3)),Basis(Vector3.BACK,angle))
	k.box(mouth+Vector3(0,.014,.096),Vector3(3.45,.028,.264),Color("57b4b7"))
	var hills:MeshInstance3D=k.bake(self)
	hills.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_piece(hills)

func _ridge(x:float,z:float) -> Vector3:
	var edge:=_height(clampi(int(x),0,width),0)
	if z==0.:return Vector3(x,edge,0)
	var roll:=sin(x*.116+z*.17)*2.45+cos(x*.29-z*.08)*.88
	return Vector3(x,edge-z*.251+roll,z)

func _colonnade() -> void:
	var k=preload("res://mill_hills/weathered_kit.gd").new()
	var pts := WALKWAY
	for j in 3:
		var a: Vector2=pts[j]
		var b: Vector2=pts[j+1]
		var d := a.direction_to(b)
		var ortho := Vector2(-d.y,d.x)
		var rot := Basis(Vector3.UP,-d.angle())
		var roof_y:float=ground_y((a+b)/2.)+3.3
		_roof(k,xyz((a+b)/2.,3.3),a.distance_to(b)+.45,3.94,.85,Color("a74b39"),rot)
		if j>0:
			k.cylinder(Vector3(a.x,roof_y-.05,a.y),Vector3(a.x,roof_y+1.14,a.y),2.51,Color("a74b39"),8,.15)
		for side in [-1.,1.]:
			var beam_offset:Vector2=ortho*1.76*side
			k.beam(Vector3(a.x+beam_offset.x,roof_y-.15,a.y+beam_offset.y),Vector3(b.x+beam_offset.x,roof_y-.15,b.y+beam_offset.y),.17,.27,WOOD)
		for i in range(1,5):
			for sign_z in [-1.,1.]:
				var foot := xyz(a.lerp(b,i*.2)+ortho*1.76*sign_z)
				gallery_posts.append(Vector2(foot.x,foot.z))
				k.beam(foot-Vector3.UP*.34,Vector3(foot.x,roof_y+.08,foot.z),.17,.17,WOOD)
				var cap:=Vector3(foot.x,roof_y-.27,foot.z)
				k.box(cap,Vector3(.44,.16,.37),Color("bc6a40"),rot)
				k.box(foot+Vector3.UP*.18,Vector3(.32,.43,.32),STONE,rot)
				for side in [-1.,1.]:
					k.beam(cap-Vector3.UP*.52,cap+rot.x*.64*side,.1,.12,WOOD)
				if i%2==1:
					var lamp:=cap+rot.x*.94
					pendants.append(lamp-Vector3.UP*.28)
					k.cylinder(lamp-Vector3.UP*.55,lamp,.16,Color(Frontage.LIGHT,.06),8,.13)
					k.cylinder(lamp-Vector3.UP*.08,lamp,.183,WOOD,8)
					for rib in 4:
						var v:=Vector3.RIGHT.rotated(Vector3.UP,rib*PI*.5)
						k.beam(lamp+v*.13,lamp-Vector3.UP*.55+v*.158,.022,.022,WOOD)
					k.ball(lamp-Vector3.UP*.64,Vector3.ONE*.07,Color("dda451"),7)
					k.cylinder(lamp-Vector3.UP*.61,lamp-Vector3.UP*.54,.165,WOOD,8)
	var hut := xyz(PAVILION)
	k.cylinder(hut+Vector3.UP*3.24,hut+Vector3.UP*5.,3.55,Color("a74b39"),8,0.)
	for i in 8:
		var p:=hut+Vector3.FORWARD.rotated(Vector3.UP,(i+.5)*TAU/8)*3.
		gallery_posts.append(Vector2(p.x,p.z))
		k.beam(p-Vector3.UP*.28,p+Vector3.UP*3.37,.18,.18,WOOD)
		var edge:=hut+Vector3.RIGHT.rotated(Vector3.UP,i*TAU/8)*3.55+Vector3.UP*3.24
		k.beam(edge,hut+Vector3.UP*5.06,.1,.1,WOOD)
	k.ball(hut+Vector3.UP*5.17,Vector3(.2,.31,.2),Color("edac44"))
	# 游廊和湖亭保持实体，由相机降到檐下。
	var gallery:MeshInstance3D=k.bake(self)
	gallery.name="LakesideGallery"
	gallery.material_override=house_finish
	gallery.set_instance_shader_parameter("levels",Vector2(hut.y,hut.y+3.3))

func _street_props() -> void:
	# 拱门下不放任何落地支柱，墙距保持图纸的 2.6 米。
	var k=Kit.new()
	var base := ground_y(Vector2(48.6,95.2))
	for i in 18:
		var a := PI*i/18.
		var b := PI*(i+1)/18.
		var u := Vector3(48.6+1.3*cos(a),base+2.65+.75*sin(a),95.2)
		var v := Vector3(48.6+1.3*cos(b),base+2.65+.75*sin(b),95.2)
		k.beam(u,v,.19,.65,TRIM if i%2==0 else STONE)
		for z in [-.28,.28]:
			var c:Vector3=u+Vector3.BACK*z
			var d:Vector3=v+Vector3.BACK*z
			k.quad(c,d,Vector3(d.x,base+3.7,d.z),Vector3(c.x,base+3.7,c.z),STONE)
	k.box(Vector3(48.6,base+3.75,95.2),Vector3(2.68,.19,.87),WOOD)
	_piece(k.bake(self))
	for key in outlines:
		if key in ["接待处工地","喷泉","树"]:continue
		k=Kit.new()
		var poly: PackedVector2Array=outlines[key]
		var p:=Rect2(poly[0],Vector2.ZERO)
		for v in poly:p=p.expand(v)
		var foot:=xyz(p.get_center())
		if key in ["14","15","16"]:
			WindowGoods.market(k,foot,p.size,key)
			k.box(foot+Vector3.UP*.38,Vector3(p.size.x,.88,p.size.y),WOOD)
			for v in poly:k.beam(xyz(v,-.12),xyz(v,2.04),.12,.12,WOOD)
		elif key.ends_with("墙"):
			_wall(k,poly,foot.y-.35,1.8,STONE)
			k.beam(xyz((poly[0]+poly[1])*.5,1.52),xyz((poly[2]+poly[3])*.5,1.52),.41,.38,Color("71954d"))
		elif key=="秋千":
			for side in [-1.,1.]:
				var top:=foot+Vector3(side*1.85,2.76,0)
				for end in [-1.,1.]:k.beam(foot+Vector3(side*2.06,-.15,end*1.1),top,.155,.155,WOOD)
				k.beam(foot+Vector3(side*1.32,.63,0),foot+Vector3(side*1.32,2.72,0),.05,.05,STONE)
			k.box(foot+Vector3.UP*2.73,Vector3(4.35,.22,.23),WOOD)
			k.box(foot+Vector3.UP*.62,Vector3(2.89,.16,.68),WOOD)
			k.box(foot+Vector3(0,1.,-.29),Vector3(2.89,.55,.13),Color("af713c"))
		elif key.ends_with("凳"):
			for side in [-1.,1.]:
				k.box(foot+Vector3(side*1.12,.19,0),Vector3(.14,.51,.53),WOOD)
			for j in 4:
				k.box(foot+Vector3(0,.49,-.31+.2*j),Vector3(2.82,.1,.17),Color("ab7147"))
			k.box(foot+Vector3(0,.82,-.33),Vector3(2.82,.54,.12),WOOD)
		elif key=="果酱筐":
			k.box(foot+Vector3.UP*.31,Vector3(p.size.x,.588,p.size.y),WOOD)
			for row in 3:
				k.box(foot+Vector3(0,.112+.193*row,p.size.y*.5),Vector3(p.size.x,.157,.031),Color("ae7443"))
			for s:float in [-1.,1.]:
				k.box(foot+Vector3(.674*s,.344,p.size.y*.5+.027),Vector3(.113,.664,.054),WOOD)
				k.box(foot+Vector3(.674*s,.651,0),Vector3(.093,.118,p.size.y),Color("b57f4d"))
			for i in 3:
				for j in 2:
					WindowGoods.preserve(k,foot+Vector3((i-1)*.444,.606,.47*j-.221),i+j)
		_piece(k.bake(self))
	for span in layout.bridges:
		var a:=point(span[1])
		var b:=point(span[2])
		var side: Vector2=a.direction_to(b).orthogonal()*(span[3]*.5+.07)
		var dir:=a.direction_to(b)
		for s:float in [-1.,1.]:
			var start:=a+side*s
			for run in RailClearance.spans(start,b+side*s,span[0],layout.roads):
				_rail(start+dir*run.x,start+dir*run.y)
	# 轮架、转子、尾流和水滴共用同一份局部坐标，内轴承贴东墙。
	var east:float=sites["01"].door.x+sites["01"].size.x*.5
	var axle:=Vector2(east+MillWheel.HUB.x-6.91,55.)
	wheel.position=xyz(axle,MillWheel.HUB.y-MillWheel.SURFACE)-MillWheel.HUB
	add_child(wheel)
	wheel.build()

func _rail(a:Vector2,b:Vector2) -> void:
	var k=Kit.new()
	var prev:=xyz(a,.74)
	var count:=ceili(a.distance_to(b)/2.2)
	for j in count+1:
		var foot:=xyz(a.lerp(b,float(j)/count))
		k.beam(foot,foot+Vector3.UP*.86,.14,.14,WOOD)
		var brass:=Color("d59b52")
		k.box(foot+Vector3.UP*.83,Vector3(.192,.07,.192),brass)
		k.box(foot+Vector3.UP*.896,Vector3(.217,.073,.217),Color("425956"))
		k.box(foot+Vector3.UP*.11,Vector3(.19,.29,.19),Color("644233"))
		if j>0:
			var top:=foot+Vector3.UP*.74
			k.beam(prev,top,.116,.13,WOOD)
			k.beam(prev-Vector3.UP*.53,top-Vector3.UP*.53,.12,.12,WOOD)
			var center:=(prev+top)*.5-Vector3.UP*.26
			for end:Vector3 in [prev,top]:
				k.beam(end-Vector3.UP*.49,center,.067,.068,Color("a0663b"))
				k.beam(end,center,.067,.068,Color("a0663b"))
			k.ball(center,Vector3.ONE*.098,brass,6)
		prev=foot+Vector3.UP*.74
	_piece(k.bake(self))

func build_site(stage: int,choice: int) -> void:
	phase=clampi(stage,0,3)
	sign_choice=clampi(choice,0,2)
	if construction:
		construction.free()
	construction=Node3D.new()
	construction.name="StoreRoom"
	add_child(construction)
	var k=Kit.new()
	var y:=ground_y(Vector2(53.9,86.4))
	k.box(Vector3(54,y-.16,86.45),Vector3(7.18,.37,4.28),STONE)
	if phase<=1:
		for i in 5:k.box(Vector3(52.45,y+.18+.17*i,86),Vector3(2.92,.155,.32),WOOD)
		for x in [50.6,57.4]:
			k.beam(Vector3(x,y+.65,84.44),Vector3(x,y+.65,88.47),.13,.15,WOOD)
		for x in [50.6,52.3,54.,55.7,57.4]:
			var top:=Vector3(x,y+3.22,84.5)
			k.beam(Vector3(x,y-.45,84.5),Vector3(x,y+(.96 if phase==0 else 3.22),84.5),.16,.16,WOOD)
			if phase==1:k.beam(top,Vector3(x,y+4.2,88.37),.17,.16,WOOD)
		k.beam(Vector3(50.5,y+.72,84.5),Vector3(57.5,y+.72,84.5),.11,.1,WOOD)
		if phase==1:
			k.beam(Vector3(50.6,y+3.2,84.5),Vector3(57.4,y+3.2,84.5),.16,.16,WOOD)
			k.beam(Vector3(50.6,y+.23,84.5),Vector3(52.3,y+3.2,84.5),.17,.16,WOOD)
			k.box(Vector3(55.93,y+3.82,86.47),Vector3(3.22,.15,4.18),Color("b16642"),Basis(Vector3.RIGHT,-.243))
	else:
		_wall(k,outlines["接待处工地"],y,3.16,Color("efd491"))
		_roof(k,Vector3(54,y+3.16,86.46),7.24,4.5,1.1,Color("b25c3b"),Basis.IDENTITY)
		k.box(Vector3(50.35,y+1.32,86.16),Vector3(.1,1.38,1.68),GLASS)
	if phase==3:
		k.box(Vector3(50.34,y+2.52,86.16),Vector3(.16,.72,2.58),WOOD)
		_sign(construction,["失物库","麦穗 · 认领","小花 · 认领"][sign_choice],Vector3(50.21,y+2.53,86.16),-PI/2,.37)
	k.bake(construction)

func build_town() -> void:
	load_ground()
	wheat_material.shader=preload("res://mill_hills/wheat.gdshader")
	house_finish.shader=preload("res://mill_hills/paint.gdshader")
	var atlas:=HouseKit.new_atlas(houses.size())
	for i in houses.size():_house(houses[i],atlas,i)
	atlas.generate_mipmaps()
	house_finish.set_shader_parameter("relief",ImageTexture.create_from_image(atlas))
	_street_props()
	_garden()
	_steps()
	build_site(1,0)
	lamp_points=preload("res://mill_hills/lamp_sites.gd").choose(self)
	add_child(street_lamps)
	street_lamps.build(self)
	shade_bases(lamp_points)

func _flower_box(k,at:Vector3,rot:Basis,span:float) -> void:
	k.box(at,Vector3(span,.26,.34),WOOD,rot)
	for q in 8:
		var bud:=at+rot.x*(span*(q-3.5)/8.)+Vector3.UP*.22
		Frontage.bloom(k,bud,rot,q,[TRIM,Color("f57269"),Color("ffbc48")][q%3])

func _shop(k,id:String,front:Vector3,rot:Basis) -> void:
	# 重点建筑的试样识别物，固定在相应窗框和立面内。
	if id=="05":
		for s in [-1.,1.]:
			_flower_box(k,front+rot.x*s*4.88+rot.z*.3+Vector3.UP*3.47,rot,2.82)
			var base:Vector3=front+rot.x*s*1.55+rot.z*.16
			k.cylinder(base,base+Vector3.UP*.56,.18,Color("af6242"),10,.235)
			for i in range(4):
				var p:=base+Vector3(.13*cos(i*1.57),.78,.09*sin(i*1.57))
				Frontage.bloom(k,p,rot,i,Color("ffd584"))
		for i in 4:WindowGoods.loaf(k,front+Vector3(-5.88+i*.67,.784,.294),i)
		k.box(front+Vector3(-2.52,.65,.19),Vector3(.88,1.19,.15),WOOD)
		k.box(front+Vector3(-2.52,.65,.29),Vector3(.73,1.01,.07),Color("315450"))
		for i in 4:k.box(front+Vector3(-2.55,.9-.15*i,.34),Vector3(.48-i*.05,.035,.02),TRIM)
		# 三角楣下的麦穗
		var stem:=front+Vector3(0,6.85,.63)
		k.beam(stem,stem+Vector3.UP*.58,.045,.04,TRIM)
		for j in 3:
			for s in [-1.,1.]:
				var p:=stem+Vector3(0,j*.12+.085,0)
				k.beam(p,p+Vector3(s*.15,.15,0),.085,.09,Color("ffdf83"))
	if id=="03":
		var p:=front+Vector3(0,5.51,.64)
		for i in 4:
			k.beam(p,p+Vector3.UP.rotated(Vector3.BACK,PI*.5*i)*.39,.075,.07,TRIM)
	if id=="L02":WindowGoods.railway(k,front+rot*Vector3(-2.9,0.,1.03))
	if id=="L01":WindowGoods.patisserie(k,front+rot*Vector3(2.78,0.,1.035))

func _steps() -> void:
	# 石阶按坡面共同的地形网格切出踏面。窄巷不设横向扶手。
	var k=Kit.new()
	for strip in STAIRS:
		var x:float=strip[0]
		var d:float=(strip[2]-strip[1])/strip[4]
		for j in strip[4]:
			var z:float=strip[1]+d*j
			var top:=_bed(Vector2(x,z))+.018
			k.box(Vector3(x,top-.105,z+d*.5),Vector3(strip[3],.21,d-.009),Color("d1be99") if j%3 else Color("c2ae8d"))
	# 踏面属于地面，三处石阶的合并包围盒不能参与房屋开窗。
	k.bake(self).name="StoneSteps"
