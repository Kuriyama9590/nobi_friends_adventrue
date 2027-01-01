extends SceneTree
## 第二批 08 观景窗双人队形返工专项夹具。
## 真实进入 life.tscn 的观景窗机台，从主视口合成结果取帧；
## sweep 输出 30 秒连续逻辑指标与渲染轮廓测量原料，diag 输出单人隔离对照帧。

const Life=preload("res://snow_street/life.tscn")
const MASKS:Array[int]=[31,0,1,2,4,8,16]
const KEY_TIMES:Array[float]=[5.01,6.51,8.01,9.51,11.01,12.51]

var fails:=0
var args:=OS.get_cmdline_user_args()

func _arg(name:String,fallback:String="")->String:
	var prefix:="--"+name+"="
	for a in args:
		if a.begins_with(prefix):return a.substr(prefix.length())
	return fallback

func _flag(name:String)->bool:
	return ("--"+name) in args

func _initialize()->void:
	var marker:="/08-window-pair/"
	var app:=OS.get_environment("APPDATA").replace("\\","/").to_lower()
	var local:=OS.get_environment("LOCALAPPDATA").replace("\\","/").to_lower()
	var temp:=OS.get_environment("TEMP").replace("\\","/").to_lower()
	var tmp:=OS.get_environment("TMP").replace("\\","/").to_lower()
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").to_lower()
	var user:=OS.get_user_data_dir().replace("\\","/").to_lower()
	var rendered:=DisplayServer.get_name()!="headless"
	var isolated:=marker in app and marker in local and marker in temp and marker in tmp
	isolated=isolated and marker in project and marker in user and user.begins_with(app+"/")
	if AudioServer.get_driver_name()!="Dummy" or not isolated or not rendered or "--camera-proof" not in args:
		printerr("PAIR_ABORT guard=",[DisplayServer.get_name(),AudioServer.get_driver_name(),app,user,project,args])
		quit(2)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var res:=_arg("resolution","1280x800").split("x")
	root.size=Vector2i(int(res[0]),int(res[1]))
	_run.call_deferred()

func check(ok:bool,label:String,detail:Variant=null)->bool:
	if not ok:
		fails+=1
		print("FAIL ",label," ",detail)
	return ok

func _setup(mode:String,resolution:String)->void:
	AudioServer.set_bus_mute(0,true)
	var game:Node=Life.instantiate()
	root.add_child(game)
	for i in 8:await process_frame
	game.set_process(false)
	game.title.active=false
	game.welcome.active=false
	game.music.enabled=false
	game.chatter.enabled=false
	game.eve.audio=false
	game.tale.begin_daily()
	game.sim.choose_preset(0)
	game.checkpoint=[]
	game.reset_camera()
	game.sim.people[0].zone=5
	game.sim.people[0].p=Vector2(-48.,-53.4)
	game.sim.people[0].moving=false
	game.sim.people[0].tasks=[]
	var period:=_arg("period","")
	var day:=period=="day" or (period=="" and mode.begins_with("day"))
	var low:=_flag("low") or ("low" in mode)
	var quiet:=_flag("quiet") or ("quiet" in mode)
	var minute:=720. if day else 1140.
	if _arg("minute","")!="":minute=float(_arg("minute"))
	game.sim.minutes=minute
	game.dusk=-1.
	game.ui.motion_off=quiet
	game.mobile_budget.active=low
	game.mobile_budget.quality=0 if low else 1
	game._process(.05)
	game.arcade.enter("观景窗")
	check(game.arcade.active and game.arcade.station=="观景窗","真实观景窗已进入",[game.arcade.active,game.arcade.station])
	var upper=game.art.windows.pedestrians
	check(upper!=null,"窗外街景已打开")
	if upper:
		check(upper.people.size()==5,"窗外恰为复用角色五人",upper.people.size())
		var want_size:=Vector2i(528,270) if low else Vector2i(792,405)
		var want_interval:=1./15. if low else 1./24.
		check(upper.size==want_size,"档位对应子视口尺寸",[low,upper.size,want_size])
		check(absf(upper.interval-want_interval)<.00001,"档位对应刷新间隔",[low,upper.interval,want_interval])
	print("PAIR_SETUP tag=",_arg("tag","")," mode=",mode," root=",root.size," upper=",upper.size," interval=",upper.interval," low=",low," quiet=",quiet," minutes=",game.sim.minutes," dusk=",game.dusk," motion_off=",game.ui.motion_off)

func _to_elapsed(game:Node,target:float)->void:
	game.arcade.paused=false
	while game.arcade.elapsed<target-.000001:
		game._process(1./24.)

func _capture(game:Node,dir:String,name:String)->Image:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	check(img!=null and not img.is_empty(),"主画面非空 "+name)
	if img and not img.is_empty():
		var path:=dir+"/"+name+".png"
		check(img.save_png(path)==OK,"保存主画面 "+name,path)
	return img

func _capture_crop(dir:String,base:String,roi:Rect2i,full_path:String="")->void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	check(img!=null and not img.is_empty(),"主画面非空 "+base)
	if img==null or img.is_empty():return
	if full_path!="":check(img.save_png(full_path)==OK,"保存产品全帧 "+base,full_path)
	check(img.get_width()>=roi.end.x and img.get_height()>=roi.end.y,"裁幅位于主视口内 "+base,[img.get_size(),roi])
	var crop:Image=img.get_region(roi)
	check(crop.save_png(dir+"/"+base+".png")==OK,"保存渲染裁幅 "+base)

func _snapshot(upper:Node,lens:Camera3D)->Array:
	var rows:Array=[]
	for i in upper.people.size():
		var n:Node3D=upper.people[i]
		var proj:Vector2=lens.unproject_position(n.position+Vector3(0.,.62,0.))
		rows.append({
			"role":String(n.get_meta(&"upper_role","")),"visible":n.visible,
			"x":snappedf(n.position.x,.0001),"z":snappedf(n.position.z,.0001),
			"yaw":snappedf(n.rotation.y,.0001),"sub_x":snappedf(proj.x,.01),"sub_y":snappedf(proj.y,.01)
		})
	return rows

func _emit_sample(game:Node,upper:Node,lens:Camera3D,meta:Dictionary,raw_dir:String,shot_dir:String,id:int,time:float,label:String,roi:Rect2i,quiet_samples:Array)->void:
	var base:="s%03d"%id
	var vis:Array[bool]=[]
	for n:Node3D in upper.people:vis.append(n.visible)
	meta["samples"].append({
		"id":id,"base":base,"t":snappedf(time,.0001),"label":label,"roi":[roi.position.x,roi.position.y,roi.size.x,roi.size.y],
		"people":_snapshot(upper,lens)
	})
	for mask in MASKS:
		for i in upper.people.size():upper.people[i].visible=((mask>>i)&1)!=0
		upper.render_target_update_mode=SubViewport.UPDATE_ONCE
		var save_full:=""
		if mask==31 and (label.begins_with("key_") or label in quiet_samples):
			save_full=shot_dir+"/"+base+"_"+label+"_full.png"
		await _capture_crop(raw_dir,base+"_m%02d"%mask,roi,save_full)
	for i in upper.people.size():upper.people[i].visible=vis[i]
	upper.render_target_update_mode=SubViewport.UPDATE_ONCE
	await process_frame

func _run_sweep()->void:
	var mode:=_arg("mode","day")
	var resolution:=_arg("resolution","1280x800")
	var tag:=_arg("tag",mode+"_"+resolution)
	await _setup(mode,resolution)
	var game:Node=root.get_child(root.get_child_count()-1)
	var upper=game.art.windows.pedestrians
	var lens:Camera3D=upper.get_child(0)
	var low:=_flag("low") or ("low" in mode)
	var quiet:=_flag("quiet") or ("quiet" in mode)
	var lite:=_flag("lite")
	# 与既有 30 秒专项一致，步长略高于档位间隔，避免浮点边界吞掉首帧。
	var raw_dt:float=upper.interval
	var dt:float=raw_dt+.0001
	var total_frames:=int(round(30./raw_dt))
	var raw_dir:=ProjectSettings.globalize_path("user://pair_raw_"+tag)
	var shot_dir:=ProjectSettings.globalize_path("user://pair_shots_"+tag)
	DirAccess.make_dir_recursive_absolute(raw_dir)
	DirAccess.make_dir_recursive_absolute(shot_dir)
	var roi:=Rect2i(0,int(root.size.y*.50),root.size.x,int(root.size.y*.40))
	var meta:={
		"tag":tag,"mode":mode,"resolution":resolution,"root_size":[root.size.x,root.size.y],
		"upper_size":[upper.size.x,upper.size.y],"interval":raw_dt,"sim_dt":dt,"low":low,"quiet":quiet,
		"motion_off":game.ui.motion_off,"minutes":game.sim.minutes,"dusk":game.dusk,"lite":lite,
		"roi":[roi.position.x,roi.position.y,roi.size.x,roi.size.y],"samples":[],"logic":{}
	}
	var quiet_samples:Array=["t0"]
	var next_grid:=0.0
	var sample_counter:Array[int]=[0]
	var prev_pos:Array[Vector2]=[]
	var prev_yaw:Array[float]=[]
	for n:Node3D in upper.people:
		prev_pos.append(Vector2(n.position.x,n.position.z))
		prev_yaw.append(n.rotation.y)
	var all_allow:=true
	var max_walk_speed:=0.
	var max_yaw_step:=0.
	var max_yaw_rate:=0.
	var min_pair:=INF
	var min_center:=INF
	var pair_world_min:=INF
	var pair_proj_min:=INF
	var pair_proj_max:=0.
	var pair_proj_sum:=0.
	var pair_x_min:=INF
	var pair_x_sum:=0.
	var pair_proj_frames:=0
	var five_frames:=0
	var frames:=0
	var take_sample:Callable=func(label:String)->void:
		var tnow:float=game.arcade.elapsed
		await _emit_sample(game,upper,lens,meta,raw_dir,shot_dir,sample_counter[0],tnow,label,roi,quiet_samples)
		sample_counter[0]+=1
	await take_sample.call("t0")
	next_grid=1.0 if not lite else INF
	for frame in range(1,total_frames+1):
		game._process(dt)
		frames+=1
		var here:Array[Vector2]=[]
		var inframe:=0
		for i in upper.people.size():
			var n:Node3D=upper.people[i]
			var p:=Vector2(n.position.x,n.position.z)
			here.append(p)
			all_allow=all_allow and sim_nav_allows(p)
			var moved:=p.distance_to(prev_pos[i])
			if i>=2:
				max_walk_speed=maxf(max_walk_speed,moved/dt)
				min_center=minf(min_center,absf(p.x+49.))
				var yd:=absf(angle_difference(prev_yaw[i],n.rotation.y))
				if lens.is_position_in_frustum(Vector3(p.x,.62,p.y)):
					max_yaw_step=maxf(max_yaw_step,yd)
					max_yaw_rate=maxf(max_yaw_rate,yd/dt)
			if lens.is_position_in_frustum(Vector3(p.x,.62,p.y)):inframe+=1
		if inframe==5:five_frames+=1
		for i in 5:
			for j in range(i+1,5):min_pair=minf(min_pair,here[i].distance_to(here[j]))
		pair_world_min=minf(pair_world_min,here[2].distance_to(here[3]))
		if upper.people[2].visible and upper.people[3].visible:
			var pa:Vector3=Vector3(here[2].x,.62,here[2].y)
			var pb:Vector3=Vector3(here[3].x,.62,here[3].y)
			if lens.is_position_in_frustum(pa) and lens.is_position_in_frustum(pb):
				var sa:Vector2=lens.unproject_position(pa)
				var sb:Vector2=lens.unproject_position(pb)
				var d:=sa.distance_to(sb)
				pair_proj_min=minf(pair_proj_min,d)
				pair_proj_max=maxf(pair_proj_max,d)
				pair_proj_sum+=d
				var dx:=absf(sa.x-sb.x)
				pair_x_min=minf(pair_x_min,dx)
				pair_x_sum+=dx
				pair_proj_frames+=1
		prev_pos=here
		for i in 5:prev_yaw[i]=upper.people[i].rotation.y
		var now:float=game.arcade.elapsed
		if not lite and now>=next_grid-.0002 and next_grid<30.0001:
			await take_sample.call("grid_%.2f"%next_grid)
			next_grid+=1.0
	var sweep_end_elapsed:float=game.arcade.elapsed
	for target in KEY_TIMES:
		game.arcade.elapsed=target-dt
		game._process(dt)
		check(absf(game.arcade.elapsed-target)<.002,"关键实拍时刻准确",[target,game.arcade.elapsed])
		await take_sample.call("key_%.2f"%target)
	var logic:={
		"frames":frames,"fps":snappedf(1./raw_dt,.001),"sim_dt":snappedf(dt,.0001),"elapsed":snappedf(sweep_end_elapsed,.001),
		"five_in_frame":five_frames,"all_allow":all_allow,"max_walk_speed":snappedf(max_walk_speed,.001),
		"max_yaw_step":snappedf(max_yaw_step,.001),"max_yaw_rate":snappedf(max_yaw_rate,.001),"min_pair_world":snappedf(min_pair,.001),
		"min_center_world":snappedf(min_center,.001),"pair_world_min":snappedf(pair_world_min,.001),
		"pair_projected_px_min":snappedf(pair_proj_min,.001),"pair_projected_px_max":snappedf(pair_proj_max,.001),
		"pair_projected_px_mean":snappedf(pair_proj_sum/maxf(1.,pair_proj_frames),.001),
		"pair_projected_x_px_min":snappedf(pair_x_min,.001),
		"pair_projected_x_px_mean":snappedf(pair_x_sum/maxf(1.,pair_proj_frames),.001),
		"pair_projected_frames":pair_proj_frames
	}
	meta["logic"]=logic
	var meta_path:=raw_dir+"/meta.json"
	var file:=FileAccess.open(meta_path,FileAccess.WRITE)
	check(file!=null,"写入渲染测量元数据",meta_path)
	if file:
		file.store_string(JSON.stringify(meta,"\t"))
		file.close()
	check(frames==total_frames,"连续逻辑帧完整",[frames,total_frames])
	check(all_allow,"全部逻辑帧落在可行走地面")
	if not quiet:
		check(max_walk_speed<1.6 and max_walk_speed>1.0,"行人步速仍在原判据带内",max_walk_speed)
		# 原 24fps 判据为每帧 <0.24；低档 15fps 按实际 dt 换算同一角速度上限。
		var yaw_rate_limit:=.24/(1./24.+.0001)
		check(max_yaw_rate<yaw_rate_limit,"镜头内转身连续，无停止后反向瞬跳",[max_yaw_step,max_yaw_rate,yaw_rate_limit])
		check(min_pair>=.78,"五名居民全时段不过近扎堆",min_pair)
		check(min_center>=.90,"三名行人离商店街中轴至少 0.90 米",min_center)
	check(pair_proj_frames==frames,"30 秒双人每帧均在投影视锥内",pair_proj_frames)
	check(FileAccess.file_exists(meta_path),"元数据已落盘",meta_path)
	print("PAIR_LOGIC ",JSON.stringify(logic))
	print("PAIR_SWEEP_DONE tag=",tag," fails=",fails," samples=",meta["samples"].size()," raw=",raw_dir," shots=",shot_dir)
	game.free()
	await process_frame
	quit(int(fails>0))

func sim_nav_allows(p:Vector2)->bool:
	# 与 snow_garden_window_visitors 相同的可行走地面约束，经 life.sim.nav 读取。
	var game:Node=root.get_child(root.get_child_count()-1)
	return game.sim.nav.allows(0,p)

func _run_diag()->void:
	var mode:=_arg("mode","diag")
	var resolution:=_arg("resolution","1280x800")
	var tag:=_arg("tag",mode+"_"+resolution)
	await _setup(mode,resolution)
	var game:Node=root.get_child(root.get_child_count()-1)
	var upper=game.art.windows.pedestrians
	var at:=float(_arg("at","5.01"))
	var out:="user://diag_"+tag+"_"+resolution+"_"+("%.2f"%at)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	await _to_elapsed(game,at)
	var lens:Camera3D=upper.get_child(0)
	for i in upper.people.size():
		var n:Node3D=upper.people[i]
		print("DIAG_PERSON ",i," role=",n.get_meta(&"upper_role","")," visible=",n.visible," pos=",n.position," yaw=",n.rotation.y," sub_px=",lens.unproject_position(n.position+Vector3(0,.62,0)))
	for mask in [0,1,2,4,8,16,31]:
		for i in upper.people.size():upper.people[i].visible=((mask>>i)&1)!=0
		upper.render_target_update_mode=SubViewport.UPDATE_ONCE
		await _capture(game,ProjectSettings.globalize_path(out),"mask%02d"%mask)
	print("PAIR_DIAG_DONE tag=",tag," fails=",fails," out=",ProjectSettings.globalize_path(out))
	game.free()
	await process_frame
	quit(int(fails>0))

func _run()->void:
	var mode:=_arg("mode","diag")
	if mode=="sweep":
		await _run_sweep()
	else:
		await _run_diag()
