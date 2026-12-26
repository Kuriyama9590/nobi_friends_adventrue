extends RefCounted
## 抓取总数即收藏。陈列保存编号，不再另存一套背包计数。
const OBJECTS=["Flowers","Books","Lamp"]
const LABELS=["花盆","绘本","台灯"]
const FIRST=[0,2,4,6,8,10,15,18]
const TONES=["b75453","357666","8871aa","ca893b"]
const NAMES=["莓果","松针","紫藤","蜂蜜"]
var room:=0
var slot:=0
var last:Dictionary={}
var layers:=[]
const Bed=preload("res://snow_street/bed_frame.gd")
const Assets=preload("res://art/asset_loader.gd")
const PLUSH_GLB_FMT:="res://art/props/plush/plush_%02d.glb"
const PLUSH_CABINET_SCALE:=2.35
const PLUSH_SHELF_SCALE:=2.15
var shared:Node3D
var joined:=false
var block:=BoxMesh.new()

static func owned(a:Dictionary,id:int)->int:
	if id<0 or id>=13:return 0
	var value:Variant=a.get("plush_%d"%id,0)
	return clampi(int(value),0,99999999) if (value is int or value is float) and is_finite(value) else 0

static func read(a:Dictionary,key:String,index:int,limit:int,empty:int)->int:
	var arr:Variant=a.get(key)
	if arr is Array and index>=0 and index<arr.size():
		var n:Variant=arr[index]
		if (n is int or n is float) and n>=0 and n<limit and n==int(n):return int(n)
	return empty

static func layout(a:Dictionary)->Array:
	var spots:=[]
	for s in 18:
		var id:=read(a,"display",s,13,-1)
		spots.append(id if id>=0 and spots.count(id)<owned(a,id) else -1)
	return spots

static func at(a:Dictionary,s:int)->int:
	return layout(a)[s] if s>=0 and s<18 else -1

static func free_count(a:Dictionary,id:int)->int:
	return maxi(0,owned(a,id)-layout(a).count(id))

static func item(a:Dictionary,s:int)->int:
	if at(a,s)>=0:return -1
	return read(a,"ornaments",s,3,-1)

static func set_item(a:Dictionary,s:int,n:int)->void:
	if s<0 or s>=18 or n< -1 or n>=3:return
	var vals:=[]
	for j in 18:vals.append(n if j==s else read(a,"ornaments",j,3,-1))
	a.ornaments=vals
	if n>=0:
		var spots:=layout(a)
		spots[s]=-1
		a.display=spots

static func put(a:Dictionary,s:int,id:int)->bool:
	if s<0 or s>=18 or id< -1 or id>=13:return false
	if id>=0 and owned(a,id)==0:return false
	var spots:=layout(a)
	if item(a,s)>=0:set_item(a,s,-1)
	if spots[s]==id:return true
	if id>=0 and spots.count(id)>=owned(a,id):
		spots[spots.find(id)]=spots[s]
	spots[s]=id
	a.display=spots
	return true

static func style(a:Dictionary,r:int)->int:
	return read(a,"room_colors",r,4,0) if r>=0 and r<7 else 0

static func set_style(a:Dictionary,r:int,value:int)->void:
	if r<0 or r>=7 or value<0 or value>=4:return
	var colors:=[]
	for i in 7:colors.append(value if i==r else read(a,"room_colors",i,4,-1))
	a.room_colors=colors

static func center(r:int)->Vector3:
	if r==5:return Vector3(3.066,1.695,8.751)
	if r==6:return Vector3(13.277,5.636,1.45)
	return Vector3(2.8+1.6*r,5.217,1.501)

static func floor_id(r:int)->int:
	return 1 if r==5 else 2

func _upgrade_arcade_prizes(app)->void:
	if app==null or app.district==null or app.arcade==null:return
	for i in 13:
		var holder:Node3D=app.district.get_node_or_null("Hall/Prize%d"%i) as Node3D
		if holder==null or holder.get_node_or_null("PlushGLB")!=null:continue
		var inst:Node3D=Assets.instantiate(PLUSH_GLB_FMT%(i+1))
		if inst==null:continue
		inst.name="PlushGLB"
		var normal:Vector3=app.arcade.facing(i)
		var pivot:Vector3=app.arcade.cabinet(i)-.086*normal+.825*Vector3.UP
		var basis:=Basis(Vector3.UP,atan2(normal.x,normal.z)).scaled(Vector3.ONE*PLUSH_CABINET_SCALE)
		inst.transform=Transform3D(basis,pivot)
		for part in holder.find_children("*","MultiMeshInstance3D",true,false):
			(part as Node3D).visible=false
		holder.add_child(inst)

func setup(app)->void:
	_upgrade_arcade_prizes(app)
	shared=Bed.build(app.art.rooms.get_node("Upper"))
	for r in 7:
		var layer:=Node3D.new()
		layer.name="Display%d"%r
		app.art.rooms.get_node("Lounge" if r==5 else "Upper").add_child(layer)
		layer.position=center(r)
		if r==5:layer.rotation.y=PI
		layers.append(layer)
	sync(app)

func sync(app)->void:
	var together:=Bed.joined(app.sim)
	if is_same(last,app.sim.arcade) and together==joined:return
	joined=together
	shared.visible=joined
	last=app.sim.arcade
	for r in 7:decorate(app,r)

func decorate(app,r:int)->void:
	var a:Dictionary=app.sim.arcade
	if r<5:
		var shades:=PackedVector4Array()
		for i in 5:
			var dye:=Color(TONES[style(a,i)])
			shades.append(Vector4(dye.r,dye.g,dye.b,1. if read(a,"room_colors",i,4,-1)>=0 else 0.))
		for state in ["Quilts","Folded"]:
			var mat:ShaderMaterial=app.art.rooms.get_node(state+"/Linen").material_override
			mat.set_shader_parameter("bed_tones",shades)
	var root:Node3D=layers[r]
	for old in root.get_children():
		root.remove_child(old)
		old.queue_free()
	var length:float=1.44 if r<5 else (2.46 if r==5 else 1.99)
	var hue:String=TONES[style(a,r)]
	var step:float=.673 if r<5 else (.476 if r==5 else .644)
	var k:float=.71 if r<5 else (.656 if r==5 else .8)
	var art=app.art
	var count:int=FIRST[r+1]-FIRST[r]
	if r<5 and joined:
		# 每一对陈列钉仍标示各自的颜色，背板和床架则连成一体。
		for s in [-1.,1.]:
			art.mesh_at(root,art.unit,Vector3(s*.592,-.041,.303),Vector3(.042,.043,.024),hue)
	else:
		art.mesh_at(root,block,Vector3(0,-.048,0),Vector3(length,.09,.543),"8c4e34")
		art.mesh_at(root,block,Vector3(0,-.04,.277),Vector3(length,.073,.024),hue)
		art.mesh_at(root,block,Vector3(0,-.018,0),Vector3(length-.087,.033,.51),hue)
		if r<5:
			art.mesh_at(root,block,Vector3(0,-.438,-.103),Vector3(length-.08,.704,.122),"734433")
			art.mesh_at(root,block,Vector3(0,-.426,-.022),Vector3(length-.168,.584,.055),hue)
			for j in 3:
				art.mesh_at(root,art.unit,Vector3((j-1)*.365,-.42,.017),Vector3(.066,.066,.045),"f7d790")
	for i in count:
		var s:int=FIRST[r]+i
		var x:float=step*(i-(count-1)*.5)
		var id:=at(a,s)
		art.mesh_at(root,art.unit,Vector3(x,-.042,.294),Vector3(.036,.036,.024),"ffe0a4")
		var turn:float=read(a,"turns",s,8,0)*PI/4.
		if id<0:
			var n:=item(a,s)
			if n>=0:
				var obj:Node3D=app.art.rooms.get_node("Tableware/"+OBJECTS[n]).duplicate()
				obj.position.x=x
				obj.rotation.y=turn
				obj.scale=Vector3.ONE*(.81 if r==5 else 1.)
				root.add_child(obj)
			continue
		var glb_plush:Node3D=Assets.instantiate(PLUSH_GLB_FMT%(id+1))
		if glb_plush!=null:
			glb_plush.name="PlushShelf_%d"%id
			glb_plush.position=Vector3(x,0.,0.)
			glb_plush.rotation.y=turn
			glb_plush.scale=Vector3.ONE*(k*PLUSH_SHELF_SCALE)
			root.add_child(glb_plush)
			continue
		var plush:Node3D=app.district.get_node("Hall/Prize%d"%id).duplicate()
		var normal:Vector3=app.arcade.facing(id)
		var pivot:Vector3=app.arcade.cabinet(id)-.086*normal+.825*Vector3.UP
		var basis:=Basis(Vector3.UP,turn-atan2(normal.x,normal.z)).scaled(Vector3.ONE*k)
		plush.transform=Transform3D(basis,Vector3(x,0,0)-basis*pivot)
		for part in plush.find_children("*","MultiMeshInstance3D",true,false):part.material_override=app.interior
		root.add_child(plush)

func camera_view(cam:Camera3D,zone:int)->void:
	if zone!=floor_id(room):return
	var sign_z:float=-1. if room==5 else 1.
	var reach:float=2.69 if room<5 else (3.46 if room==5 else 3.24)
	var target:=center(room)+Vector3.UP*(.24 if room>=5 else -.074)
	cam.position=target+Vector3(0,reach*.19,sign_z*reach)
	cam.look_at(target)
	cam.h_offset=reach*.244*cam.get_viewport().get_visible_rect().size.aspect()*2.*tan(deg_to_rad(cam.fov*.5))

func choose(ui,r:int)->void:
	room=posmod(r,7)
	slot=FIRST[room]
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

func act(ui,what:String,value:int)->void:
	var a:Dictionary=ui.sim.arcade
	match what:
		"color":set_style(a,room,value)
		"slot":slot=value
		"ornament":set_item(a,slot,value)
		"turn":
			var turns:=[]
			for s in 18:turns.append((read(a,"turns",s,8,0)+int(s==slot))%8)
			a.turns=turns
		"put":put(a,slot,value)
	if what=="put":
		for r in 7:decorate(ui.game,r)
	elif what!="slot":
		decorate(ui.game,room)

	ui.rebuild()

func build(ui)->void:
	var a:Dictionary=ui.sim.arcade
	var toys:Array=ui.game.arcade.TOYS
	var title:String=ui.Sim.HEROES[room]+" 的床头" if room<5 else ("客厅矮柜" if room==5 else "游戏室书架")
	ui.dress_page("24564c")
	ui.badge.text=title
	var bar=ui.bar(ui.content)
	ui.button(bar,"‹ 上一处",choose.bind(ui,room-1))
	ui.button(bar,"我的床头",choose.bind(ui,ui.sim.selected),true)
	ui.button(bar,"下一处 ›",choose.bind(ui,room+1))
	if ui.sim.actor().zone!=floor_id(room):
		var dest:String="卧室" if room<5 else ("沙发" if room==5 else "游戏室")
		ui.button(ui.content,"去%s看实景"%("客厅" if room==5 else dest),ui.travel.bind(dest),true)
	ui.header("床头与被套配色" if room<5 else "陈列布配色")
	bar=ui.bar(ui.content)
	for i in 4:
		var b:=ui.button(bar,NAMES[i],act.bind(ui,"color",i),style(a,room)==i) as Button
		if style(a,room)==i:b.add_theme_stylebox_override("normal",ui.style(TONES[i]))
	ui.header("选位置，再挑选摆件或玩偶")
	bar=ui.bar(ui.content)
	for s in range(FIRST[room],FIRST[room+1]):
		ui.button(bar,str(s-FIRST[room]+1),act.bind(ui,"slot",s),s==slot)
	var current:=at(a,slot)
	var decor:=item(a,slot)
	if current>=0 or decor>=0:
		bar=ui.bar(ui.content)
		ui.button(bar,"转向",act.bind(ui,"turn",0))
		ui.button(bar,"收回 "+(toys[current] if current>=0 else LABELS[decor]),act.bind(ui,"put",-1))
	bar=ui.bar(ui.content)
	for i in 3:ui.button(bar,LABELS[i],act.bind(ui,"ornament",i),decor==i)
	var n:=0
	for i in 13:
		if owned(a,i)==0:continue
		if n%2==0:bar=ui.bar(ui.content)
		var free:=free_count(a,i)
		var label:String=toys[i]+("  × %d"%free if free>0 else ("  已摆" if i==current else ("  换位" if current>=0 else "  移来")))
		ui.button(bar,label,act.bind(ui,"put",i),current==i)
		n+=1
	if n==0:
		ui.header("抓到的娃娃会自动带回家，和伙伴共享。")
		ui.button(ui.content,"去电玩城抓娃娃",ui.travel.bind("电玩城"))
	ui.button(ui.content,"查看客厅纪念架",ui.open_mail.bind("布置"))
