extends Node3D
## 展品源在房间资源中。只借用网格，按需创建镜头中真正出现的那几件。
const Library=preload("res://snow_street/winter_library.gd")
const HomeProps=preload("res://snow_street/library/home_props.res")
const SCALE:={"Slice":.49,"Strawberry":.494,"Cake":.455,"Cocoa":.51,"Tea":.43,"Berry":.43,
	"Camera":.56,"Souvenir":.55,"Train":.52,"Carrot":.48,"Bouquet":.54,"Storybook":.58}
var pieces:={}
var used:=[]
var frosting:Node3D
var glow:Node3D
var powder:Node3D

func clear()->void:
	for node in used:node.hide()
	used.clear()

func reveal(node:Node3D)->void:
	node.show()
	used.append(node)

func take(art,key:String,i:int)->Node3D:
	var cache:=key+str(i)
	if not pieces.has(cache):
		var model:Node3D=art.rooms.get_node("Tableware/"+key).duplicate()
		add_child(model)
		pieces[cache]=model
		for batch in model.find_children("*","MultiMeshInstance3D",true,false):
			batch.material_override=art.get_parent().surface
	var piece:Node3D=pieces[cache]
	reveal(piece)
	return piece

func detail(art,i:int,m:Node3D,pose:Dictionary,t:float)->void:
	var scale_by:float=art.RATIO[i]
	if pose.cream:
		if not frosting:
			frosting=Node3D.new()
			add_child(frosting)
			Library.mount(frosting,HomeProps,"嘴边的奶油",art.mats)
		frosting.global_transform=m.parts.head.global_transform*Transform3D(Basis.IDENTITY,Vector3(24,-20,73))
		frosting.scale=Vector3.ONE
		reveal(frosting)
	if pose.powder:
		if not powder:
			powder=Node3D.new()
			add_child(powder)
			var crystal:=Library.single(HomeProps,"挥手的雪沫",art.mats)
			powder.add_child(crystal)
			for n in 7:powder.add_child(crystal.duplicate())
		var origin:=m.global_position+Vector3.UP*scale_by
		for n in 8:
			var age:=clampf((t-1.68-n*.023)*1.34,0.,1.)
			var flake:Node3D=powder.get_child(n)
			flake.global_position=origin+m.global_basis.orthonormalized()*Vector3((.13+.42*age)*(-1. if n%2 else 1.),.22*age-age*age,.075*n)*scale_by
			flake.scale=Vector3.ONE*(.03-.002*n)*(1.-age)
		reveal(powder)
	if pose.prop=="" or pose.reveal<.005:return
	var prop:Node3D=take(art,pose.prop,i)
	var rot:=m.global_basis.orthonormalized()
	var left:Vector3=m.parts.left_hand.global_position
	var right:Vector3=m.parts.right_hand.global_position
	var palm:Vector3=(left+right)*.5
	var lift:float=pose.bite
	var height:=.025+.015*lift
	var reach:=.105+.011*lift+.018*float(pose.point)
	var spin:=.0
	var raise:=.0
	var lateral:=.0
	var bank:=.0
	match pose.prop:
		"Camera":
			height=-.058+.111*lift
			reach=.147+.017*lift
			bank=pose.tilt
			raise=-.14*lift
		"Strawberry","Cake":
			height=-.005+.015*lift
			reach=.192+.036*float(pose.point)
		"Souvenir":
			height=-.061
			reach=.091
			raise=-.18
			bank=pose.tilt*.6
		"Train":
			palm=right
			lateral=.083+.016*sin(t*3.74)
			spin=-.38+.24*cos(t*3.74)
			bank=.055*sin(t*7.5)
			height=-.181
			reach=.083
		"Carrot":
			height=-.099
			reach=.163
			lateral=.073
			bank=-.28+.104*sin(t*3.09)
		"Bouquet":
			height=-.094
			lateral=-.067
			reach=.18
			bank=.37+.08*sin(t*3.6)
		"Storybook":
			reach=.122
			raise=-.31
		"Cocoa","Tea","Berry":
			height=.011+.007*lift
			reach=.149+.011*lift
			raise=-.1*lift
		_:raise=-.08*lift
	# 出包与收回经过身体侧面，不从脚底长出来。
	var show_amount:float=pose.reveal
	if i==4 and pose.prop!="Train":
		height-=.025
		reach-=.019
	var held:=Vector3(lateral,height,reach)
	var local:=Vector3(.187,-.054,.017).lerp(held,show_amount)
	var anchor:=palm+rot*local*scale_by
	var basis:=rot*Basis.from_euler(Vector3(raise,spin,bank))
	var k:float=SCALE[pose.prop]*scale_by*smoothstep(0.,.79,show_amount)
	prop.global_transform=Transform3D(basis.scaled(Vector3.ONE*k),anchor)
	if pose.flash:
		if not glow:
			glow=Node3D.new()
			add_child(glow)
			Library.mount(glow,HomeProps,"伙伴相机闪光",art.mats)
		glow.global_transform=Transform3D(basis,prop.global_transform*Vector3(.025,.17,.273))
		reveal(glow)
