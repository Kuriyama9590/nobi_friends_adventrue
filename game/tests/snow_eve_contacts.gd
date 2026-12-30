extends SceneTree
## 用角色原网格检查读书歪头、拍地毯、接人落座与午夜抱团。球形手脚没有连接身体的四肢。
## 每帧都要有躯干顶点在脚或手的局部椭球内。另由 snow_photo_seat 检查坐垫高度与相册成片。
var app
var vertices:={}
var worst:={}
var checks:=0
var failures:=0

func _initialize()->void:
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").simplify_path().to_lower()+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not user.begins_with(base) or "--isolated" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func points(mesh:Mesh)->PackedVector3Array:
	if not vertices.has(mesh):
		var arr:=PackedVector3Array()
		for s in mesh.get_surface_count():arr.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		vertices[mesh]=arr
	return vertices[mesh]

func measure(actor,side:String,kind:String,phase:String,u:float)->void:
	var torso:Node3D=actor.root_joint if actor.hero=="Yesbi" else actor.parts.body
	var body:MeshInstance3D=torso.get_child(0)
	var paw:MeshInstance3D=actor.parts[side+"_"+kind].get_child(0)
	var rel:=paw.global_transform.affine_inverse()*body.global_transform
	var box:=paw.mesh.get_aabb()
	var radius:=box.size*.5
	var center:=box.get_center()
	var best:=INF
	for v in points(body.mesh):
		best=minf(best,((rel*v-center)/radius).length_squared())
		if best<=.81:break
	var key:String=actor.hero+" "+phase+" "+kind
	if not worst.has(key) or worst[key][0]<best:worst[key]=[best,side,u]
	checks+=1

func sweep(key:String,branch:String,phases:Array,actors:Array)->void:
	var eve=app.eve
	if not eve.start(key):
		printerr("FAIL 无法进入 "+key)
		failures+=1
		return
	eve.photo_done=true
	var story=eve.story
	var clock:=0.
	for phase in story.TIMES[key]:
		var seconds:float=story.TIMES[key][phase]
		if phase in phases:
			story.change(phase)
			story.result=branch
			var frames:=ceili(seconds*30.)
			for i in frames+1:
				var u:=float(i)/frames
				story.elapsed=seconds*u
				story.clock=clock+story.elapsed
				eve.redraw()
				for id in actors:
					var model=app.art.models[id]
					for side in ["left","right"]:
						measure(model,side,"foot",key+"/"+phase,u)
						if key=="photo" and id==4 and phase=="turn":
							measure(model,side,"hand","photo/turn",u)
		clock+=seconds
	eve.leave()
	await process_frame

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.tale.begin_daily()
	if app.eve.start("midnight"):
		failures+=1
		printerr("FAIL 独立日常档误进零点")
		app.eve.leave()
	app.sim.days.tale.key="end"
	await sweep("photo","catch",["invite","turn","pick","rush","snap","after"],[3,4])
	for branch in ["center","sit"]:await sweep("photo",branch,["rush","snap","after"],[3,4])
	for branch in ["hug","cheek"]:await sweep("midnight",branch,["next","group","finish"],[0,1,2,3,4])
	await sweep("book","turn",["read","lift","hold","cover","turn","peek","settle"],[2,4])
	for name in worst:
		var w:Array=worst[name]
		if w[0]>1.:
			printerr("FAIL ",name," ",w[1]," u=",snappedf(w[2],.001)," 距离/半径=",snappedf(sqrt(w[0]),.001))
			failures+=1
	if checks<10000:
		printerr("FAIL 动作采样不足")
		failures+=1
	app.queue_free()
	await process_frame
	await process_frame
	print("EVE_CONTACTS checks=",checks," failures=",failures)
	quit(int(failures>0))
