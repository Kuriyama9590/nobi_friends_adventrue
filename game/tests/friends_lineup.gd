extends SceneTree
## 使用三个正式场景已经装配好的角色。仅对照时统一机位、表情、呼吸时相与光色。
## 实拍须使用隔离桌面并关闭音频。输出同排原图，保留角色之间的真实身高差。
const OUT:="res://builds/verify/friends-lineup/"
const ROUTES:={"studio":"res://nobi_study/friends.tscn","rehearsal":"res://nobi_study/rehearsal.tscn","life":"res://snow_street/life.tscn"}
const ANGLES:={"front":0.,"quarter":-PI*.25,"side":-PI*.5,"back":PI}
const SCALE:=1.06/211.
const RATIO:=[1.,1.,1.,.75,.58]
var stage:=SubViewport.new()
var cam:=Camera3D.new()
var issues:=0
var first:={}
var first_frames:={}

func _initialize()->void:
	run.call_deferred()

func view(route:String,tag:String)->void:
	var id:=route+"-"+tag
	for _f in 3:await RenderingServer.frame_post_draw
	var photo:=stage.get_texture().get_image()
	if photo==null or photo.is_empty() or photo.save_png(OUT+id+".png")!=OK:
		issues+=1
		push_error("未能保存 "+id)
		return
	var data:=photo.get_data()
	if not first.has(tag):
		first[tag]=data
		first_frames[tag]=route
	elif first[tag]!=data:
		var other:PackedByteArray=first[tag]
		var count:=0
		var largest:=0
		for idx in mini(data.size(),other.size()):
			var diff:=absi(data[idx]-other[idx])
			if diff>2:count+=1
			largest=maxi(largest,diff)
		print("COMPARE ",first_frames[tag]," ",id," channels>2=",count," largest=",largest)
		if count>data.size()*.001:
			issues+=1
			push_error("同机位色差超过阈值 "+id)
	else:print("IDENTICAL ",id)

func run()->void:
	if DisplayServer.get_name()=="headless" or "--isolated" not in OS.get_cmdline_user_args():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	stage.own_world_3d=true
	stage.size=Vector2i(1440,380)
	stage.msaa_3d=Viewport.MSAA_4X
	stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	stage.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=1.40
	cam.position=Vector3(0,.61,3.2)
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color("f6f2e8")
	for route in ROUTES:
		var scene=load(ROUTES[route]).instantiate()
		root.add_child(scene)
		scene.set_process(false)
		var life:bool=route=="life"
		var models:Array=scene.art.models if life else scene.models
		if life:
			scene.art.fill_light(Vector3.ONE)
		else:
			if route=="rehearsal":scene.choose(2)
			else:scene.select_hero(-1)
			scene.dress(0,6)
		for i in 5:
			var m=models[i]
			m.reparent(stage,false)
			m.show()
			m.position=Vector3([-2.01,-.92,.17,1.14,1.97][i],0,0)
			m.scale=Vector3.ONE*SCALE*RATIO[i]
			m.rotation=Vector3.ZERO
			m.animate({},"smile",0.,false)
			print("CAST ",route," ",i," ",m.hero," ",m.get_script().resource_path)
		await view(route,"holiday")
		for i in 5:
			if life:scene.art.wear(i,0)
			else:scene._wear(i,[0,0,0,0,0])
			models[i].animate({},"smile",0.,false)
		for key in ANGLES:
			for m in models:m.rotation.y=ANGLES[key]
			await view(route,key)
		for m in models:m.queue_free()
		scene.queue_free()
		await process_frame
		await process_frame
	stage.queue_free()
	await process_frame
	print("Five lineup ",first.size()," views, ",issues," errors")
	quit(1 if issues else 0)
