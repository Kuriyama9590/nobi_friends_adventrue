extends Node3D
## 两天里拿在爪子上的东西。复用同一只道具，动作结束时收起。
const List=preload("res://snow_street/errand_note.scn")
const Bottle=preload("res://snow_street/dairy_bottle.gd")
const Tote=preload("res://snow_street/market_tote.gd")
const Flyer=preload("res://snow_street/drum_flyer.gd")
const Yam=preload("res://snow_street/roast_yam.gd")
const Taiyaki=preload("res://snow_street/taiyaki.gd")
const Toffee=preload("res://snow_street/toffee_apple.gd")
const Handmade=preload("res://snow_street/handmade.gd")
const Gifts=preload("res://snow_street/christmas_gifts.gd")
const Library=preload("res://snow_street/winter_library.gd")
const Food=preload("res://snow_street/library/fair_food.res")
var _inks:={}
var kit
var cached:={}

func clear()->void:
	for node in cached.values():node.hide()

func item(art,key:String,handle:String)->Node3D:
	kit=art
	if not cached.has(handle):cached[handle]=make(key)
	var prop:Node3D=cached[handle]
	prop.show()
	prop.global_transform=Transform3D.IDENTITY
	return prop

# 夜市小吃和手作物件共用屋内色板。玻璃和糖衣的细节来自 Blender 顶点色。
func stock(root:Node3D,label:String)->void:
	if _inks.is_empty():
		for role in ["Glass","Sugar"]:
			var mat:=StandardMaterial3D.new()
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.vertex_color_use_as_albedo=true
			if role=="Glass":
				mat.roughness=.22
			else:
				mat.vertex_color_is_srgb=true
				mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			_inks[role]=mat
	Library.mount(root,Food,label,kit.mats,_inks)

func make(key:String)->Node3D:
	var root:Node3D=List.instantiate() if key=="list" else Node3D.new()
	add_child(root)
	match key:
		"bundle","handle_red","handle_blue","mitt","bear_clip":
			Handmade.add_prop(kit,root,key)
		"handkerchief":
			stock(root,"蓝边手绢")
		"toast_pov":
			Gifts.add_prop(kit,root,"toast")
			stock(root,"看吐司的小爪子")
		"toast","toast_star","parcel","album","stocking","soup":
			Gifts.add_prop(kit,root,key)
		"bag":
			Tote.build(self,root)
		"flyer":
			Flyer.build(self,root)
		"bottle":
			Bottle.build(self,root)
		"milk":
			stock(root,"纸盒牛奶")
		"note":
			stock(root,"胡萝卜便签")
		"photo":
			stock(root,"小相纸")
		"octopus":
			stock(root,"六颗章鱼小丸子")
		"sweet","paper":
			Yam.build(self,root)
			Yam.empty(root,key=="paper")
		"fish":
			Taiyaki.build(self,root)
		"candy":
			Toffee.build(self,root)
		"stick":
			stock(root,"糖果签")
		"camera","book","carrot":
			var id:String={"camera":"Camera","book":"Storybook","carrot":"Carrot"}[key]
			var n:Node3D=kit.rooms.get_node("Tableware/"+id).duplicate()
			root.add_child(n)
			for batch in n.find_children("*","MultiMeshInstance3D",true,false):
				batch.material_override=kit.get_parent().surface
			n.scale=Vector3.ONE*(.56 if key!="carrot" else .42)
			n.position=Vector3(.0,-.045 if key=="camera" else -.065,.054)
			if key=="book":n.rotation.x=-.4
			if key=="carrot":n.rotation.z=-1.1
	return root

func hold(art,i:int,key:String,tilt:=0.,side:=0)->Node3D:
	kit=art
	var id:=key+str(i)+"_"+str(side)
	if not cached.has(id):cached[id]=make(key)
	var n:Node3D=cached[id]
	var m:Node3D=art.models[i]
	var l:Vector3=m.parts.left_hand.global_position
	var r:Vector3=m.parts.right_hand.global_position
	var facing:=m.global_basis.orthonormalized()
	var center:=l if side<0 else r if side>0 else (l+r)*.5
	var push:=Vector3(0,.004,.012 if key=="stick" else .05)
	if key in ["candy","toast","toast_star","stocking","album","photo","parcel"]:push.z=.1
	if key in ["soup","bag","milk"]:push.z=.13
	var f:float=art.RATIO[i]
	n.global_transform=Transform3D(facing*Basis(Vector3.RIGHT,tilt),center+facing*push*f)
	n.scale=Vector3.ONE*f
	if key=="paper":n.scale.y*=.72
	n.show()
	return n

static func grasp(i:int,kind:String)->Dictionary:
	var pose:={}
	for q in [-1.,1.]:
		var forward:=91. if i==4 else 41.
		var push:=40. if kind in ["octopus","camera","book","fish"] else 49.
		if kind=="candy":push=55.
		if kind in ["toast","toast_star","parcel","album","stocking","soup","bag","milk","photo"]:
			push=42. if kind in ["parcel","album","soup","bag","photo"] else 58.
		var h:float=-14. if i==4 else 1.
		if kind=="stick":
			push=8.
			h=22. if q>0 else 12.
		var offset:=Vector3(-q*push,h,forward)
		if i==4:offset.x*=1.51
		pose["left_hand" if q<0 else "right_hand"]=Transform3D(Basis(Vector3.BACK,q*.27),offset)
	return pose
