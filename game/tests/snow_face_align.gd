extends SceneTree
## 无头时在同一个正交机位逐点测量。另可由隔离桌面以 --isolated 复拍。
const Cast=preload("res://nobi_study/friend_models.gd")
const Home=preload("res://snow_street/life.tscn")
const Speaking=preload("res://snow_street/speaking_ink.gd")
const ANGLES:=[0,-45,45,-90,90,180]
const OUT:="res://builds/verify/agent-face/"
const CACHE:="res://snow_street/winter_cast.res"
var checks:=0
var failures:=0

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func compare_heads(pair:Array,cam:Camera3D)->void:
	var heads:=[pair[0].parts.head.get_child(0),pair[1].parts.head.get_child(0)]
	var a:Array=heads[0].mesh.surface_get_arrays(0)
	var b:Array=heads[1].mesh.surface_get_arrays(0)
	var left:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var right:PackedVector3Array=b[Mesh.ARRAY_VERTEX]
	check(left.size()==10512 and right.size()==10512,"头网顶点数")
	if left.size()!=10512 or right.size()!=10512:return
	# Bobo 原版前正中环线，防止两只同时失去眉骨和口鼻的深度修形。
	for vertices:PackedVector3Array in [left,right]:
		check(vertices[6*4*144].distance_to(Vector3(0,-26,77.431182))<.0001,"口鼻前缘")
		check(vertices[11*4*144].distance_to(Vector3(0,23,67.476275))<.0001,"眉骨前缘")
	var delta:=Vector3.ZERO
	var count:=0
	for i in left.size():
		var d:=left[i]-right[i]
		delta=delta.max(d.abs())
		if d!=Vector3.ZERO:count+=1
	print("HEAD points=",left.size()," different=",count," max_xyz=",delta)
	for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
		check(a[slot]==b[slot],"头网表面槽 %d"%slot)
	for yaw in ANGLES:
		for m in pair:
			m.rotation_degrees.y=yaw
			m.animate({},"smile",0.,false)
		var gap:=0.
		for i in left.size():
			var p:=cam.unproject_position(heads[0].to_global(left[i]))
			var q:=cam.unproject_position(heads[1].to_global(right[i]))
			gap=maxf(gap,p.distance_to(q))
		print("VIEW yaw=",yaw," max_px=",gap)
		check(gap==0.,"视角 %d°"%yaw)

func compare_source(pair:Array)->void:
	# 与出包脚本相同的入口和键名。发现远景网格时也核对原始顶点，防止旧缓存覆盖。
	var cached:=ResourceLoader.exists(CACHE)
	var meshes:Dictionary=load(CACHE).get_meta("meshes") if cached else {}
	for i in 2:
		var actor:=Cast.make(i)
		root.add_child(actor)
		var head:MeshInstance3D=actor.parts.head.get_child(0)
		var live:MeshInstance3D=pair[i].parts.head.get_child(0)
		var id:="%s/head/%d"%[actor.name,head.get_index()]
		check(head.mesh.surface_get_arrays(0)==live.mesh.surface_get_arrays(0),id+" 与共用源一致")
		if cached:
			check(meshes.has(id) and meshes[id].surface_get_arrays(0)==head.mesh.surface_get_arrays(0),id+" 远景缓存")
		actor.free()
	print("CACHE ",cached)

func run()->void:
	var photo:=DisplayServer.get_name()!="headless"
	var isolated:="builds/verify/" in OS.get_user_data_dir().replace("\\","/")
	if not isolated or AudioServer.get_driver_name()!="Dummy" or (photo and "--isolated" not in OS.get_cmdline_user_args()):
		quit(2)
		return
	var home:=Home.instantiate()
	root.add_child(home)
	home.set_process(false)
	home.art.fill_light(Vector3.ONE)
	var stage:=SubViewport.new()
	stage.own_world_3d=true
	stage.size=Vector2i(1280,720)
	stage.msaa_3d=Viewport.MSAA_4X
	stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var cam:=Camera3D.new()
	stage.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=1.24
	cam.position=Vector3(0,.57,3.2)
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color("e2edf2")
	var pair:Array=home.art.models.slice(0,2)
	for i in 2:
		home.art.wear(i,0)
		var m=pair[i]
		check(m.hero==Cast.HEROES[i] and m.ink.hero==m.hero and m.ink is Speaking,"小屋角色和对白层")
		check(m.surface.get_shader_parameter("marking")==i,"毛色分区")
		check(m.scale.is_equal_approx(Vector3.ONE*Cast.HOME_UNIT),"等高")
		check(m.canvas.size==Vector2i(768,768) and m.ink.position==Vector2(384,384) and m.ink.scale==Vector2(4,4),"表情贴图")
		check(m.surface.get_shader_parameter("lines")==m.canvas.get_texture(),"实际头部材质")
		m.reparent(stage,false)
		m.show()
		m.position=Vector3.ZERO
		m.rotation=Vector3.ZERO
		m.ink.perform(Vector2.ZERO,Vector2.ZERO,"",false)
	compare_heads(pair,cam)
	compare_source(pair)
	if photo:
		var args:=OS.get_cmdline_user_args()
		var idx:=args.find("--face-dir")
		if idx<0 or idx+1>=args.size() or not args[idx+1].begins_with("shots-") or not args[idx+1].trim_prefix("shots-").is_valid_hex_number(false):
			home.free()
			stage.free()
			quit(2)
			return
		var folder:=OUT+args[idx+1]+"/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
		for i in 2:pair[i].position.x=(i-.5)*1.04
		for mode in ["smile","blink","talk"]:
			for m in pair:
				m.animate({},"smile",0.,false)
				m.ink.perform(Vector2(.8,.5),Vector2(2,1) if mode=="talk" else Vector2.ZERO,"blink" if mode=="blink" else "",mode=="talk")
			for yaw in ANGLES:
				for m in pair:m.rotation_degrees.y=yaw
				for frame in 3:await RenderingServer.frame_post_draw
				var img:=stage.get_texture().get_image()
				var tag:="%s_%d.png"%[mode,yaw]
				check(img!=null and not img.is_empty() and img.save_png(folder+tag)==OK,tag)
		# 身体不动，仅转动头部。另拍小幅俯仰以检查额头、灰白边界和两只眼的关系。
		for pitch in [-14,0,14]:
			for yaw in range(-80,81,5 if pitch==0 else 25):
				var rotation:=Basis(Vector3.UP,deg_to_rad(yaw))*Basis(Vector3.RIGHT,deg_to_rad(pitch))
				for m in pair:
					m.rotation_degrees.y=0
					m.animate({"head":Transform3D(rotation,Vector3.ZERO)},"smile",0.,false)
					m.ink.perform(Vector2.ZERO,Vector2.ZERO,"",false)
				for frame in 2:await RenderingServer.frame_post_draw
				var pic:=stage.get_texture().get_image()
				var tag:="turn_%d_%d.png"%[pitch,yaw]
				check(pic!=null and not pic.is_empty() and pic.save_png(folder+tag)==OK,tag)
		home.music.finish()
		await create_timer(.16).timeout
	home.free()
	stage.free()
	print("FACE checks=",checks," failed=",failures)
	quit(1 if failures else 0)
