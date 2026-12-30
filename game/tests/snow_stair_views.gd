extends SceneTree
## 只在隔离图形副本比对住宅折返梯。前后两次诊断仅切换现有楼层可见性。
const Life=preload("res://snow_street/life.tscn")
var app
var sim
var rooms
var failed:=0
var checks:=0
var frames:=0
var folder:=""

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	folder=OS.get_environment("APPDATA").replace("\\","/").trim_suffix("/")
	if DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" \
			or "--isolated" not in args or "--free-life" not in args \
			or not folder.to_lower().begins_with(ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,title:String)->void:
	checks+=1
	if not ok:
		print("FAIL ",title)
		failed+=1

func save(key:String)->void:
	for i in 2:await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	check(img.save_png(folder.path_join(key+".png"))==OK,key)
	print("STAIR_VIEW ",key," eye=",app.camera.position," avatar=",sim.at(sim.selected)," floor=",sim.actor().zone," layers=",rooms.get_node("Lounge").visible,",",rooms.get_node("Upper").visible)
	frames+=1

func inspect_at(key:String,eye:Vector3,aim:Vector3)->void:
	app.camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	app.camera.fov=64.
	app.camera.position=eye
	app.camera.look_at(aim)
	await save(key)

func walk(to:String,tag:String,area:int)->void:
	check(sim.visit(to),"出发 "+to)
	var on_steps:={}
	var snap:=0
	for n in 3200:
		sim.update(.05,Vector2.ZERO,true)
		for i in 5:
			if sim.people[i].stair>=0.:on_steps[i]=true
		if snap<3 and sim.actor().stair>=[.05,1.34,2.72][snap]:
			app._update_view(.05)
			check(rooms.get_node("Lounge").visible and rooms.get_node("Upper").visible,"楼梯两层齐全")
			await save(tag+str(snap))
			snap+=1
		if sim.people.all(func(p):return p.tasks.is_empty()):break
	app._update_view()
	check(snap==3 and on_steps.size()==5,"五只均走过折返梯 "+to)
	for i in 5:
		var a:Dictionary=sim.people[i]
		check(a.zone==area and a.stair<0. and a.tasks.is_empty() and sim.nav.allows(area,a.p),"落地 "+str(i))

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.tale.begin_daily()
	app.ui.hide()
	sim=app.sim
	rooms=app.art.rooms
	for a in sim.people:a.auto=false
	await process_frame
	await walk("浴室","up",2)
	await save("bath")
	var upper:Node3D=rooms.get_node("Upper")
	var lounge:Node3D=rooms.get_node("Lounge")
	check(upper.visible and lounge.visible,"浴室外上层下层均显")
	check(rooms.get_node("Wall1E").visible and rooms.get_node("Wall1S").visible,"梯井下层的东墙和南墙可见")
	check(not rooms.get_node("Wall1N").visible and not rooms.get_node("Wall1W").visible,"其他一楼墙体仍收起")
	var end:=Vector3(17.9,4.2,9.4)
	await inspect_at("bath-edge",Vector3(17.96,6.5,5.95),end)
	await inspect_at("side",Vector3(14.7,6.8,10.25),end)
	app.art.paint(Vector3(20.7,6.6,15.2),2)
	check(not rooms.get_node("Wall1E").visible and not rooms.get_node("Wall1S").visible,"镜头越过外墙仍让开")
	app.art.paint(app.camera.position,2)
	lounge.hide()
	await save("upper-only")
	lounge.show()
	upper.hide()
	await save("lounge-only")
	upper.show()
	sim.select(3)
	await walk("楼梯","down",1)
	app._update_view()
	await inspect_at("lower",Vector3(17.3,1.92,6.86),Vector3(17.56,2.07,11.65))
	check(frames==12,"上下各三帧和六张现场对照")
	print("STAIR_VIEWS ",checks," checks, ",failed," failures, ",frames," frames")
	app.queue_free()
	await process_frame
	quit(int(failed>0))
