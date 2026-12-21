extends Node3D
## 只读任务与角色骨架。物品消耗、分餐和洗碗由生活账本独立结算。
const Motion=preload("res://snow_street/bath_motion.gd")
const PALETTE=["b83a43","196955","266693","90426a","337359"]
const CREAM="fff1cc"
const HONEY="efc268"
const POT=Vector3(14,1.692,4.93)
var kit
var cooker:=Node3D.new()
var booster:=Node3D.new()
var ladle:=Node3D.new()
var steam:=Node3D.new()
var broth:=Node3D.new()
var cups:=[]
var bowls:=[]

var spoon_tip:=Vector3.ZERO

# 用旋转截面做厚口、碗足和收腰，烘入侧光，内壁与釉面分别上色。
func glazed(parent:Node3D,curve:Array,hex:String):
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in curve.size()-1:
		var a:Vector2=curve[j]
		var b:Vector2=curve[j+1]
		var tilt:=(b-a).normalized()
		for k in 40:
			for corner in [0,1,2,2,1,3]:
				var phi:float=(k+(corner%2))*TAU/40.
				var p:=a if corner<2 else b
				var norm:=Vector3(sin(phi)*tilt.y,-tilt.x,cos(phi)*tilt.y)
				var key:=maxf(norm.dot(Vector3(-.48,.62,.61)),0.)
				var tint:=Color(CREAM if tilt.y<-.1 else hex).srgb_to_linear()
				var color:=tint*(.54+.64*key)+Color(.24,.19,.115)*pow(key,23.)
				color.a=1.
				surface.set_color(color)
				surface.add_vertex(Vector3(p.x*sin(phi),p.y,p.x*cos(phi)))
	surface.index()
	var part:=MeshInstance3D.new()
	part.mesh=surface.commit()
	var mat:=StandardMaterial3D.new()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	part.material_override=mat
	parent.add_child(part)

func vapor(parent:Node3D)->Node3D:
	var mist:=Node3D.new()
	parent.add_child(mist)
	for j in 15:kit.bead(mist,Vector3.ZERO,.02,"fff5df48")
	return mist

func puff(mist:Node3D,t:float,width:float):
	for j in 15:
		var v:=fposmod(t*.98+j*.193,1.)
		var b:Node3D=mist.get_child(j)
		b.position=Vector3((j%3-1)*width+.035*v*sin(6.*v+t*3.+j%3),v*.304,.022*cos(t*3.+j))
		b.scale=Vector3(.045,.095,.041)*(.02+sin(v*PI))

func vessel(i:int,bowl:bool)->Node3D:
	var n:=Node3D.new()
	add_child(n)
	var r:=.163 if bowl else .132
	var h:=.071 if bowl else .092
	glazed(n,[Vector2(0,-h),Vector2(.078,-h),Vector2(.078,-h+.015),Vector2(r*.78,-h*.45),Vector2(r*.96,.01),Vector2(r,h),Vector2(r-.013,h+.002),Vector2(r-.02,0),Vector2(.05,-h*.7)],PALETTE[i])
	kit.hoop(n,Vector3.UP*h,r-.004,.008,HONEY)
	kit.hoop(n,Vector3.DOWN*(h-.006),.079,.005,CREAM)
	kit.disk(n,Vector3.UP*(h-.014),r-.013,.006,"f39a42" if bowl else "692f22").name="Liquid"
	if not bowl:kit.disk(n,Vector3.UP*(h-.014),r-.013,.006,"ef98a6").name="Milk"
	for j in 3:
		var p:=Vector3(.035*(j-1),h-.004,.026*cos(3.*j))
		kit.part(n,kit.sphere,p,Vector3(.032,.017,.044) if bowl else Vector3(.043,.034,.043),"66954b" if bowl else CREAM)
	if not bowl:
		kit.hoop(n,Vector3(r,.004,0),.057,.014,PALETTE[i]).rotation.x=PI*.5
	for j in 6:
		var arm:=Vector3(sin(j*PI/3.),cos(j*PI/3.),0.)
		kit.branch(n,Vector3(0,.009,r),Vector3(0,.009,r)+arm*.041,.0045,CREAM)
		kit.bead(n,Vector3(0,.009,r)+arm*.046,.012,HONEY)
	var mist:=vapor(n)
	mist.position.y=h
	mist.name="Steam"
	return n

func setup(decor):
	kit=decor
	for i in 5:
		cups.append(vessel(i,false))
		bowls.append(vessel(i,true))
	add_child(booster)
	booster.position=Vector3(14.18,1.433,4.19)
	for i in 3:
		kit.part(booster,BoxMesh.new(),Vector3(0,.425,-.21+i*.21),Vector3(.81,.09,.202),"bc7a47" if i!=1 else "cc8a50")
	for x in [-.32,.32]:
		for z in [-.22,.22]:
			kit.part(booster,BoxMesh.new(),Vector3(x,.19,z),Vector3(.083,.38,.08),"79432c")
			kit.bead(booster,Vector3(x,.47,z),.022,HONEY)
	add_child(cooker)
	cooker.position=POT
	glazed(cooker,[Vector2(0,0),Vector2(.244,0),Vector2(.299,.052),Vector2(.323,.236),Vector2(.32,.304),Vector2(.298,.304),Vector2(.29,.085)],"206a65")
	for sign_x in [-1,1]:
		kit.hoop(cooker,Vector3(.348*sign_x,.216,0),.078,.017,HONEY)
	kit.hoop(cooker,Vector3.UP*.302,.312,.014,CREAM)
	kit.hoop(cooker,Vector3.UP*.256,.325,.006,HONEY)
	cooker.add_child(broth)
	broth.position.y=.273
	kit.disk(broth,Vector3.ZERO,.297,.022,"f6a63a")
	for j in 21:
		var a:=j*2.4
		var r:=.061+.191*(j%8)/7.
		kit.part(broth,kit.sphere,Vector3(r*sin(a),.014,r*cos(a)),Vector3(.064,.026,.046),["689943","ff7528","ffdc83"][j%3]).rotation.y=a
	steam=vapor(cooker)
	steam.position.y=.29
	cooker.add_child(ladle)
	kit.branch(ladle,Vector3(0,0,-.057),Vector3(0,0,.51),.018,"a45932")
	kit.branch(ladle,Vector3(0,0,-.067),Vector3(0,0,.09),.026,"296f62")
	kit.branch(ladle,Vector3(0,0,.09),Vector3(0,0,.108),.027,HONEY)
	kit.part(ladle,kit.sphere,Vector3(0,-.011,.54),Vector3(.173,.076,.18),"a45a2b")
	kit.hoop(ladle,Vector3(0,.012,.54),.078,.01,"e89d54")
	kit.disk(ladle,Vector3(0,.014,.54),.071,.012,"ffac3e")
	kit.bead(ladle,Vector3(.02,.027,.55),.029,"65a74b")

func reset():
	cooker.hide()
	booster.hide()
	for i in 5:
		cups[i].hide()
		bowls[i].hide()

static func phase(a:Dictionary)->float:
	return clampf(1.-a.remaining/maxf(.01,a.tasks.front().duration),0.,1.)

static func pour_pose(pose:Dictionary,u:float,fruit:bool):
	var strength:=Motion.band(u,0.,.16,.91,1.)
	var drink:=Motion.band(u,.24,.36,.43,.54)+Motion.band(u,.6,.7,.77,.87)
	var blow:=Motion.band(u,.13,.19,.215,.28)
	pose.head=Transform3D(Basis(Vector3.RIGHT,.109*blow-.089*drink),Vector3(0,drink*3.,-2.*drink))
	for sign_x in [-1,1]:
		var hand:="left_hand" if sign_x<0 else "right_hand"
		var move:=Vector3(-sign_x*44.,-8.+8.*drink,123.) if fruit else Vector3(-sign_x*34.,3.+13.*drink,40.)
		pose[hand]=Transform3D(Basis.IDENTITY,move*strength)
	return drink

func sip(m:Node3D,i:int,u:float,drink:float,dish:String,t:float):
	var bowl:=dish=="胡萝卜浓汤"
	var n:Node3D=bowls[i] if bowl else cups[i]
	var f:=Motion.band(u,.01,.159,.91,1.)
	if f<.01:return
	n.show()
	var grip:Vector3=(m.parts.left_hand.global_position+m.parts.right_hand.global_position)*.5
	var size:=m.scale.x*211./1.06
	var basis_world:=m.global_basis.orthonormalized()
	n.global_position=grip+basis_world*Vector3(0,-.089+.014*drink if i==4 else -.068+.062*drink,.117 if bowl else .114)*size
	n.global_basis=basis_world*Basis(Vector3.RIGHT,-.41*drink).scaled_local(Vector3.ONE*size*f)
	var mist:=n.get_node("Steam")
	mist.visible=dish!="草莓牛奶"
	n.get_node("Liquid").visible=mist.visible
	if not bowl:n.get_node("Milk").visible=not mist.visible
	puff(mist,t,.048)

func stir(m:Node3D,u:float,t:float):
	var f:=Motion.band(u,0.,.14,.87,1.)
	if f<.01:return
	cooker.show()
	booster.show()
	booster.scale=Vector3(1.,1.+.254*(1.-m.scale.x*211./1.06)/.47,1.)
	cooker.scale=Vector3.ONE
	ladle.visible=u>.17 and u<.865
	broth.rotation.y=-u*10.
	puff(steam,t,.133)
	var lift:=Motion.band(u,.59,.73,.8,.912)
	var turn:=u*20.
	var grip:Vector3=m.parts.left_hand.global_position
	# 根据当前握点反求勺柄倾角。Yesbi 的手挂在头身共同关节，不能套用兔子的高度。
	var dy:=clampf(1.944+.019*sin(turn)+.185*lift-grip.y,-.5,.5)
	var dir:=Vector3(-.09+.193*cos(turn)*(1.-lift),0,1.).normalized()
	var a:=dir*sqrt(.54*.54-dy*dy)+Vector3.UP*dy
	a=a.normalized()
	ladle.global_transform=Transform3D(Basis(Quaternion(Vector3.BACK,a)),grip)
	spoon_tip=ladle.to_global(Vector3(0,.014,.54))
