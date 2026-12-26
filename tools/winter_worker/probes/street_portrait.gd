extends "res://tests/snow_photo_reply.gd"
## 定格在回应开始 0.55 秒，只推进斑马线上的行人。抽样两位伙伴的头部中心和四个邻点。
var meshes:={}
var rows:=[]
var walkers:=[]
var sight_data:=[]
var total_raw:=0
var total_xf:=0
var total_encoded:=0
var bounds:=AABB()

func _initialize()->void:
	var visual:=DisplayServer.get_name()=="X11" and "--isolated" in OS.get_cmdline_user_args()
	if (DisplayServer.get_name()!="headless" and not visual) or AudioServer.get_driver_name()!="Dummy" or verify_dir()=="":
		quit(2)
		return
	inspect.call_deferred()

# town.gdshader 在顶点阶段把带标记的方块还原为圆角，需按实例尺寸计算。
func live_tri(mesh:Mesh,scale:Vector3)->TriangleMesh:
	var faces:=PackedVector3Array()
	for surf in mesh.get_surface_count():
		var ar:=mesh.surface_get_arrays(surf)
		var verts:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
		var ns:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			if absf(verts[i].x)>1.5:
				var radius:=minf(.135,minf(scale.x,minf(scale.y,scale.z))*.31)
				verts[i]=(verts[i].sign()*(.5*scale-Vector3.ONE*radius)+ns[i]*radius)/scale
		if ar[Mesh.ARRAY_INDEX]==null:
			faces.append_array(verts)
		else:
			for idx in ar[Mesh.ARRAY_INDEX]:faces.append(verts[idx])
	var tri:=TriangleMesh.new()
	if not tri.create_from_faces(faces):bad+=1
	return tri

func add_parts(body:Node3D)->void:
	for part:MultiMeshInstance3D in body.find_children("*","MultiMeshInstance3D",true,false):
		if not part.is_visible_in_tree():continue
		var mm:=part.multimesh
		var mesh:=mm.mesh
		if mesh==null:continue
		var box:=mesh.get_aabb()
		var encoded:=box.position.x < -1.5 or box.end.x>1.5
		if not encoded and not meshes.has(mesh):
			meshes[mesh]=live_tri(mesh,Vector3.ONE)
		var parts:=[]
		# 无头模式下实例查询可能只返回单位矩阵。直接使用资源里的行主序缓冲区。
		var raw:=mm.get_buffer()
		var limit:=mm.visible_instance_count if mm.visible_instance_count>=0 else mm.instance_count
		for i in limit:
			var xf:=mm.get_instance_transform(i)
			if mm.use_custom_data and not mm.use_colors and raw.size()==mm.instance_count*16:
				var k:=i*16
				var data:=Transform3D(Vector3(raw[k],raw[k+4],raw[k+8]),Vector3(raw[k+1],raw[k+5],raw[k+9]),Vector3(raw[k+2],raw[k+6],raw[k+10]),Vector3(raw[k+3],raw[k+7],raw[k+11]))
				if not xf.is_equal_approx(data):total_xf+=1
				xf=data
				total_raw+=1
			if absf(xf.basis.determinant())<1.e-14:continue
			var tri:TriangleMesh
			if encoded:
				var b:Basis=part.global_basis*xf.basis
				tri=live_tri(mesh,Vector3(b.x.length(),b.y.length(),b.z.length()))
				if tri==null:continue
				box=AABB(Vector3.ONE*-.501,Vector3.ONE*1.002)
				total_encoded+=1
			else:tri=meshes[mesh]
			parts.append([xf*box,xf.affine_inverse(),tri])
			var rel:=part.global_transform*xf*box
			rel.position-=body.global_position
			bounds=bounds.merge(rel)
		walkers.append([part,parts])
	print("MULTI raw=",total_raw," api_diff=",total_xf," custom_vertex=",total_encoded," bounds=",bounds)

# 仅计算路口 2 号居民。这个统计不含队员彼此、场景物件和界面遮挡。
func overlap(eye:Vector3,target:Vector3)->bool:
	for shape in sight_data:
		var inv:Transform3D=shape[0]
		var p:=inv*eye
		var end:=inv*target
		for sub in shape[1]:
			var box:AABB=sub[0]
			if box.intersects_segment(p,end)==null:continue
			var xf:Transform3D=sub[1]
			if not (sub[2] as TriangleMesh).intersect_segment(xf*p,xf*end).is_empty():return true
	return false

func register_views(base:Array)->void:
	for dx in [0.,-1.5,1.5,-2.5,2.5,-3.5,3.5]:
		var clear:=true
		for i in 5:
			s.people[i].p=base[i]+Vector2(dx,0.)
			if not s.nav.allows(0,s.people[i].p):clear=false
		for i in [2,3]:
			if not s.nav.clear(0,s.people[0].p,s.people[i].p):clear=false
		print("SPOT dx=",dx," all_walkable=",clear)
		if not clear and dx!=0.:continue
		for a in [-1.10,-.58,0.,.58,1.10]:
			app.yaw=a
			app.boom.length_m=-1.
			app._update_view()
			var cam:Camera3D=app.camera
			var eyes:=[]
			for i in [3,2]:
				var h:Vector3=art.models[i].parts.head.global_transform*Vector3(0,-6,0)
				if absf(h.x-s.people[i].p.x)>.85:bad+=1
				var dots:=[h]
				for side in [-1.,1.]:
					dots.append(h+cam.global_basis.x*.135*side)
					dots.append(h+cam.global_basis.y*.135*side)
				eyes.append(dots)
			if absf(a+.58)<.01:print("VIEW ",dx," eye=",cam.global_position," heads=",eyes[0][0]," ",eyes[1][0])
			rows.append({"dx":dx,"yaw":a,"camera":cam.global_position,"points":eyes,"blocked":0,"core":0,"both":0,"hits":0,"at":[]})

func inspect()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save=SLOT
	s=app.sim
	art=app.art
	m=art.moments
	app.ui.motion_off=true
	app.tick(0.)
	s.minutes=780.
	s.time=11.
	place_all()
	app.yaw=-.58
	app._update_view()
	s.bag._add(3,"胶卷",1)
	m.rng.seed=262626
	m.notice_photo(app)
	var lat:=wait_portrait(6.5)
	if lat<0. or m.current.get("lead",-1)!=3 or m.current.get("friend",-1)!=2:
		printerr("FAIL no item")
		app.free()
		quit(3)
		return
	advance(.55)
	var base:=[]
	for i in 5:base.append(s.people[i].p)
	var body:Node3D=app.folk[2]
	print("TEST actor=",body.get_meta(&"winter_look",-1)," position=",body.global_position," posed=",base," clock=",app.clock," event=",m.current.get("kind"))
	add_parts(body)
	var n:=0
	for rec in walkers:n+=rec[1].size()
	print("SHAPES ",walkers.size()," subparts=",n," surfaces=",meshes.size())
	if n<10 or total_raw!=n or bounds.size.x<.3 or bounds.size.x>1.8:bad+=1
	if DisplayServer.get_name()=="X11" and total_xf!=0:bad+=1
	register_views(base)
	# 红绿灯 24 秒，行人隔一轮换向。跨完整来回，每 0.2 秒取一次样。
	for frame in range(240):
		app.clock=frame*.2
		app.last_time=-INF
		app.tick(0.)
		sight_data.clear()
		for sub in walkers:sight_data.append([sub[0].global_transform.affine_inverse(),sub[1]])
		if frame in [0,38,120,160]:print("PATH ",frame*.2," ",body.global_position)
		for rec in rows:
			var hidden:=0
			var centers:=0
			var hits:=0
			for dots in rec.points:
				var count:=0
				for idx in dots.size():
					if overlap(rec.camera,dots[idx]):
						count+=1
						if idx==0:centers+=1
				hits+=count
				# 每颗头取 5 条射线。至少 3 条相交才将该时刻计入明显遮挡。
				if count>=3:hidden+=1
			if hidden>0:
				rec.blocked+=1
				rec.at.append(frame)
			if centers>0:rec.core+=1
			if hidden==2:rec.both+=1
			rec.hits+=hits
	for r in rows:
		r.erase("points")
		print("ROW ",r.dx," ",r.yaw," blocked=",r.blocked," centers=",r.core," simultaneous=",r.both," hits=",r.hits)
	if rows.size()!=35:bad+=1
	if FileAccess.file_exists("user://occlusion.json"):
		app.free()
		quit(5)
		return
	var out:=FileAccess.open("user://occlusion.json",FileAccess.WRITE)
	if not out:
		app.free()
		quit(6)
		return
	out.store_string(JSON.stringify(rows,"\t"))
	out.close()
	print("SUMMARY views=",rows.size()," frames=240 errors=",bad)
	if DisplayServer.get_name()=="X11":
		var output:=ProjectSettings.globalize_path("user://proof")
		if DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK:
			app.free()
			quit(4)
			return
		for dx in [0.,2.5]:
			for i in 5:s.people[i].p=base[i]+Vector2(dx,0.)
			app.clock=8.4
			app.last_time=-INF
			app.tick(0.)
			app.yaw=-.58
			app.boom.length_m=-1.
			app._process(.0001)
			print("REAL dx=",dx," pos=",app.camera.global_position," pedestrian=",body.global_position," moment=",m.current.get("kind"))
			await RenderingServer.frame_post_draw
			var path:=output.path_join("original.png" if dx==0. else "side.png")
			var img:=root.get_texture().get_image()
			if img==null or img.is_empty() or img.save_png(path)!=OK:bad+=1
			print("RENDER ",dx," ms=",Time.get_ticks_msec())
	print("SIGHT checks=",rows.size()*240," errors=",bad)
	app.free()
	quit(1 if bad else 0)
