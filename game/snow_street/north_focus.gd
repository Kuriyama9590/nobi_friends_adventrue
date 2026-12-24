extends RefCounted
## 临街窗口的近景。机位不改动角色的寻路位置、朝向和玩家原镜头。
const STALLS=preload("res://snow_street/shop_catalog.gd").CART_ITEMS
const Plan=preload("res://snow_street/home_plan.gd")
const SHOPS=["栗子炉房","糖画铺","松风茶屋","花纸屋","玻璃花房"]
const SPOTS=["抱鼓熊","大灯笼","雪灯夜市","高架电车","桥北看台"]
var active:=""
var anchor:=Vector2.ZERO

static func available(place:String)->bool:
	return place in STALLS or place in SHOPS or place in SPOTS

static func stall(p:Vector2,positions:Array)->String:
	for i in STALLS.size():
		var z:=-49.4 if i in [4,5,6] else -45.
		if absf(p.y-z)<1.17 and absf(p.x-positions[i])<1.261:return STALLS[i]
	return ""

func toggle(sim,place:String)->void:
	if active!="":
		active=""
		return
	var a:Dictionary=sim.actor()
	if not a.tasks.is_empty():
		sim.say("先停下脚步，再靠近看看吧")
		return
	anchor=a.p
	active=place

func camera_shot(camera:Camera3D,positions:Array)->void:
	var eye:Vector3
	var target:Vector3
	if active in STALLS:
		var index:=STALLS.find(active)
		target=Vector3(positions[index],1.52,-51.09 if index in [4,5,6] else -46.97)
		eye=target+Vector3(.362,.752,2.94)
		camera.fov=57.
	else:
		var place:Array=Plan.PLACES[active]
		var x:float=place[1]
		if active=="栗子炉房":
			target=Vector3(-24.638,1.776,-46.576)
			eye=target+Vector3(.216,.459,2.992)
			camera.fov=45.5
		elif active in SHOPS:
			var front:=Vector3.LEFT if active=="玻璃花房" else Vector3.RIGHT if active=="花纸屋" else Vector3.BACK
			target=Vector3(x,1.94,place[2])-front*(2.18 if front.z==0. else 1.71)
			eye=target+front*4.635+Vector3.UP*1.013
			camera.fov=59.
		elif active in ["抱鼓熊","大灯笼"]:
			target=Vector3(x,2.04,-37.95)
			eye=Vector3(x,2.079,-46.63)
			camera.fov=52.
		elif active=="雪灯夜市":
			eye=Vector3(4.78,1.84,-44.15)
			target=Vector3(6.168,1.2,-47.25)
			camera.fov=53.
		elif active=="高架电车":
			eye=Vector3(43.4,14.21,-49.01)
			target=Vector3(28.,10.5,-62.)
			camera.fov=54.
		else:
			eye=Vector3(38.45,1.75,-66.52)
			target=Vector3(32,1.5,-61.5)
			camera.fov=65.
	camera.position=eye
	camera.look_at(target)
	camera.h_offset=0.
