extends SceneTree
## 只在工具隔离环境运行。场景内仍通过后院原本的 Stage 驱动雪球与五位演员。
const Friend=preload("res://snow_street/snow_friend.gd")
const Stage=preload("res://snow_street/yard_stage.gd")
const Yard=preload("res://snow_street/snow_yard.gd")
var checks:=0
var errors:=0
var shots:=0
var folder:=""
var game
var stage
var model
var poses:=[]
var visible_max:=0

func _initialize()->void:
	folder=OS.get_environment("YARD_PROOF")
	if not folder.is_absolute_path() or DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder)!=OK \
			or AudioServer.get_driver_name()!="Dummy" or not OS.get_user_data_dir().contains("/builds/verify/workshop_yard/") \
			or not ("--free-life" in OS.get_cmdline_user_args()):
		printerr("FAIL isolated run required")
		quit(2)
		return
	main.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		errors+=1
		if errors<12:printerr("FAIL ",what)

func shot(label:String)->void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	check(pic!=null and not pic.is_empty() and pic.save_png(folder.path_join(label+".png"))==OK,label)
	shots+=1

func set_time(hour:float)->void:
	game.sim.minutes=60.*hour
	game.dusk=-1.
	game.flurries=-1.
	game._update_view()
	game.ui.hide()

func verify()->void:
	var other:=Friend.new()
	other.dress(3,2,1)
	root.add_child(other)
	check(model.get_meta("wardrobe_source","")=="blender","real model loading")
	check(other.get_meta("wardrobe_source","")=="blender","pre-ready outfit")
	check(other.get_node("Head/Face2").visible and other.get_node("Head/Hat1").visible and other.get_node("Belly/Scarf3").visible,"queued dress")
	var parts:Array=model.find_children("*","MeshInstance3D",true,false)
	check(parts.size()==23 and model.get_child_count()==2,"hierarchy")
	for ob:MeshInstance3D in parts:
		var peer:MeshInstance3D=other.get_node(model.get_path_to(ob))
		check(ob.mesh==peer.mesh and ob.material_override!=peer.material_override,"shared geometry, separate daylight")
		check(ob.mesh.get_faces().size()>0,"triangles")
	other.tint(.93)
	model.tint(.12)
	check(absf(other._snow_mat.get_shader_parameter("dusk")-.93)<.005 and absf(model._snow_mat.get_shader_parameter("dusk")-.12)<.005,"separate night")
	other.free()
	for count in 3:
		for i in 17:
			var u:=float(i)/16.
			stage.balls(u if count==0 else 1., -1. if count==0 else (u if count==1 else 1.),u if count==2 else 0.,[])
			check(model.head.visible==(count>0) and not model._body_trim.visible,"roll and stack")
			check(model.belly.transform.is_finite() and model.head.transform.is_finite(),"valid transforms")
			for p in model._hat_nodes+model._scarf_nodes+model._face_nodes:check(not p.visible,"no stray outfit")
	check(model.belly.position.is_equal_approx(Friend.BELLY_POS) and model.head.position.is_equal_approx(Friend.HEAD_POS),"stacking centres")
	for s in 4:
		for f in 3:
			for h in 4:
				stage.balls(1.,1.,1.,[s,f,h])
				var tris:=0
				for ob:MeshInstance3D in parts:
					var path:=str(model.get_path_to(ob))
					var expected:=path.get_slice_count("/")==2 or path.get_slice("/",1) in ["Scarf%d"%s,"Face%d"%f,"Hat%d"%h,"BodyTrim"]
					check(ob.is_visible_in_tree()==expected,path)
					check(ob.global_transform.is_finite(),"local frame")
					if expected:tris+=ob.mesh.surface_get_array_index_len(0)/3
				check(model.belly.position.is_equal_approx(Friend.BELLY_POS) and model.head.position.is_equal_approx(Friend.HEAD_POS),"outfit origin")
				visible_max=maxi(visible_max,tris)
				poses.append([s,f,h,tris])
	stage.ensure(game)
	check(model==stage.snowman,"one persistent actor")
	model.tint(game.dusk)

func main()->void:
	if DisplayServer.get_name()!="headless":root.msaa_3d=Viewport.MSAA_4X
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.user_save="user://isolated_yard.cfg"
	game.tick(0.)
	var sim=game.sim
	sim.select(0)
	sim.date=25
	sim.time=9.
	sim.tree_on=true
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=3
		a.p=Yard.LANDING[i]
		a.face=0.
		a.stair=-1.
		a.moving=false
	game.last_zone=-1
	game.tracked=Vector3.INF
	set_time(13.)
	stage=game.yard.stage
	stage.start(game)
	model=stage.snowman
	verify()
	stage.elapsed=0.
	stage.frame(game,0.,.33,-1.,0.,[],false)
	await shot("01_roll")
	stage.frame(game,0.,1.,1.,0.,[],false)
	await shot("02_two")
	stage.frame(game,0.,1.,1.,.36,[],false)
	await shot("03_stack")
	var i:=0
	for wear in [[0,0,0],[1,1,1],[2,2,2],[3,0,3]]:
		stage.frame(game,0.,1.,1.,1.,wear,true)
		await shot("04_outfit_%d"%i)
		game.camera.position=Stage.CENTER+Vector3(.44,1.145,3.04)
		game.camera.look_at(Stage.CENTER+Vector3(0,1.,0))
		game.camera.fov=40.
		await shot("05_detail_%d"%i)
		i+=1
	set_time(21.4)
	stage.start(game)
	stage.frame(game,0.,1.,1.,1.,[0,2,0],true)
	await shot("06_night")
	stage.frame(game,0.,1.,1.,1.,[1,1,1],true)
	await shot("07_night")
	var report:=FileAccess.open(folder.path_join("yard_checks.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify({"poses":poses,"checks":checks,"errors":errors,"shots":shots,"visible_max":visible_max},"\t")+"\n")
	report.close()
	print("YARD_PROOF ",checks," checks ",errors," failures ",poses.size()," outfits ",shots," captures max visible tris ",visible_max)
	game.queue_free()
	await process_frame
	await process_frame
	quit(0 if errors==0 else 1)
