extends "res://tests/snow_daily_access.gd"
## 针对餐桌侧身、被窝挪脚、北口暖脚做近景动作采样。沿用正式镜头和模型。
const Presents=preload("res://snow_street/tale_presents.gd")
var tale
var vertices:={}
var samples:=0

func move_to(key:String,line:int,low:bool)->bool:
	tale.reset()
	ui.motion_off=low
	for i in 5:
		sim.clear(i)
		sim.people[i].look=11 if key in ["morning","street"] else 12
	sim.meeting=false
	sim.story=0.
	sim.done.erase("tale_cue")
	sim.done.tale_served=true
	sim.done.tale_soup_shared=true
	game.art.leave_table()
	game.last_zone=-1
	tale.st.key=key
	tale.st.line=line
	tale.st.away=false
	tale.go_to(true)
	tale.st.auto_read=false
	pose(0.)
	return check(tale.stage.current==key and tale.stage.line==line,"定位 "+key+str(line),[tale.stage.current,tale.stage.line,tale.wait_for])

func pose(age:float)->void:
	tale.age=age
	game._update_view()

func contact(who,side:String)->float:
	var body:MeshInstance3D=who.parts.body.get_child(0)
	var paw:MeshInstance3D=who.parts[side+"_foot"].get_child(0)
	var rel:=paw.global_transform.affine_inverse()*body.global_transform
	var box:=paw.mesh.get_aabb()
	var radius:=box.size*.5
	var center:=box.get_center()
	var best:=INF
	if not vertices.has(body.mesh):
		var points:=PackedVector3Array()
		for surface in body.mesh.get_surface_count():points.append_array(body.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
		vertices[body.mesh]=points
	for v:Vector3 in vertices[body.mesh]:
		best=minf(best,((rel*v-center)/radius).length_squared())
		if best<=.81:break
	samples+=1
	return sqrt(best)

func run_case(key:String,line:int,id:int,low:bool)->void:
	if not move_to(key,line,low):return
	var who=game.art.models[id]
	var label:="%s-%d-%s"%[key,line,"still" if low else "move"]
	var distances:=[]
	var worst:=[0.,0.]
	var last:=Vector3.INF
	var jump:=0.
	for i in 61:
		var at:=i/30.
		pose(at)
		for j in 2:
			var side:="right" if j else "left"
			worst[j]=maxf(worst[j],contact(who,side))
		var point:Vector3=who.parts.right_foot.global_position if key in ["street","morning"] else who.parts.left_foot.global_position
		if last!=Vector3.INF:jump=maxf(jump,last.distance_to(point))
		last=point
		if key=="street":distances.append(game.art.models[3].parts.left_hand.global_position.distance_to(point))
		if key=="morning":distances.append(Presents._ear_l(game.art.models[2]).distance_to(point))
		if i in [0,24,45]:
			if key=="morning":
				var gaps:=[]
				for paw in [who.parts.left_foot,who.parts.right_foot]:
					var p:Vector3=paw.global_position
					gaps.append(snappedf(p.y-Presents.Bed.top(p.x,p.z)-.038,.001))
				print("BED ",label," ",i," gaps=",gaps," distance=",Presents._ellip_with_shift(tale.stage,3,who,0),",",Presents._ellip_with_shift(tale.stage,3,who,2))
			print("FOOT ",label," ",i," left=",who.parts.left_foot.position," right=",who.parts.right_foot.position," body=",who.parts.body.position," foot=",point," actor=",who.position)
			if rendered and (not low or i==45):await shot(label+"-"+str(i))
	print("POSE ",label," worst=",worst," step=",jump," contact=",[] if distances.is_empty() else [distances[0],distances[-1]])
	check(worst[0]<=1. and worst[1]<=1.,label+" 双脚始终连着身体",worst)
	if key=="street":check(distances[-1]<.15 and (low or distances[-1]<distances[0]),"Banban 捂到 Bibi 的脚",distances[-1])

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	game.music.enabled=false
	game.chatter.enabled=false
	ui=game.ui
	sim=game.sim
	tale=game.tale
	tale.begin()
	game.tick(0.)
	await settle(3)
	for low in [false,true]:
		for c in [["meal",1,2],["bowl",2,2],["morning",7,3],["morning",8,3],["street",8,2]]:
			await run_case(c[0],c[1],c[2],low)
	check(samples==1220,"逐帧覆盖两种动效",samples)
	game.free()
	await settle()
	print("TALE_FEET ",checks," checks, ",failed," failures, ",samples," samples")
	quit(int(failed>0))
