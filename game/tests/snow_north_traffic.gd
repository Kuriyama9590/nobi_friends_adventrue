extends SceneTree
## 以场景中实际可见车辆和车厢核对轨迹。按等时步长取样，故意跨越 72 秒循环点。
var errors:=0
func check(ok:bool,msg:String)->void:
	if ok:return
	errors+=1
	if errors<5:push_error(msg)
func _initialize()->void:run.call_deferred()
func run()->void:
	var app=load("res://snow_street/street.tscn").instantiate()
	app.camera_file="user://north_traffic.cfg"
	root.add_child(app)
	app.choose("北巷")
	app.paused=true
	app.set_process(false)
	var last:={}
	var samples:=0
	var crossings:=[0,0]
	var arrivals:=[0,0]
	for frame in 1801:
		app.clock=frame*.05
		app.tick(0.)
		var phase:=fposmod(app.clock,24.)
		var aspect:="Cross" if phase>=1. and phase<8. else "Stop" if phase<9. or phase>=23. else "Go" if phase<21. else "Amber"
		check(app.north_signal.visible and app.north_signal.name=="LampNorth"+aspect,"信号 "+str(phase))
		var poses:=[]
		for id in 14:
			var train:=id>=6
			var node:Node3D=app.trains[id-6] if train else app.north_cars[id]
			if not node.visible:
				last.erase(id)
				continue
			var pos:=Vector2(node.position.x,node.position.z)
			var east:=id<10 if train else id%2==0
			var lane:=0 if east else 1
			var curve:=pos-Vector2(21,-122)
			var offset:=2.13 if train else 1.5
			var lateral:=curve.length()-60. if pos.x<21. else pos.y+62.
			check(absf(lateral+(offset if east else -offset))<.003,"偏离轨道 "+str(pos))
			var axis:=Vector2.RIGHT if pos.x>=21. else Vector2(curve.y,-curve.x).normalized()
			check(Vector2.RIGHT.rotated(-node.rotation.y).dot(axis if east else -axis)>.99999,"方向 "+str(id))
			if last.has(id):
				var diff:Vector2=pos-last[id]
				check(diff.length()<.537,"可见跳跃 "+str(id))
			last[id]=pos
			if train:
				if absf(pos.x-38.5)<.3:arrivals[lane]+=1
			else:
				if absf(pos.x-38.5)<4.1:
					crossings[lane]+=1
					check(aspect=="Go","侵占斑马线")
				for other in poses:check(pos.distance_to(other)>2.92,"车辆重叠")
				poses.append(pos)
				check(node.get_node("Brake").visible!=node.get_node("Tail").visible,"尾灯")
			samples+=1
	check(crossings.min()>0 and arrivals.min()>0,"两向都要取到车流及电车样本")
	print("Traffic scene frames 1801 visible ",samples," crossing ",crossings," train ",arrivals," errors ",errors)
	quit(int(errors>0))
