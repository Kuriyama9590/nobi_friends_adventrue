extends SceneTree
## 雪橇夜驯鹿动作回归。由 life.tscn 推进至 quilt:6 关灯，再按放映时间采样。
## 从仓库根目录用 PowerShell 运行，所有检查静音并隔离玩家存档。
##
## 完整检查（含普通与少动效时，两根缰绳从各自握点到肩扣的对应关系）
##   ./game/tests/verify_render.ps1 -Test snow_reindeer
## 上面的入口在独立桌面运行并传入 --isolated。请勿在用户桌面直接传此参数。
##
## 仅检查关节、错步、近景、落蹄、起飞、少动效与乱序回放时可用下面的无头命令。
## 无头环境读不到 MultiMesh 实例变换，缰绳端点会记为未测。
##   New-Item -ItemType Directory -Force 'game/builds/verify/evening23/deer24/qa/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/evening23/deer24/qa/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_reindeer.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/deer24/qa').Path 'run.log')
## 退出码：0=全部通过（可含已注明的未测项）；1=存在失败；2=环境不合（user:// 不在 builds/verify 下、
##         非 Dummy、未隔离）；3=待联测（鹿的新接口节点尚未就位；采样通道已空跑验证）。
## 落盘产物：隔离 user:// 里的存档与引擎日志；不写任何产品文件、不联网、不碰 Git。

const DT:=0.08
const WALK_CAP:=12000
const STALL:=54.
const W1_A:=7.15
const W1_B:=20.8
const Flight=preload("res://snow_street/sleigh_flight.gd")
const W2_A:=Flight.ROOFTOP
const W2_B:=Flight.HOME-.01
const STEP:=0.02
const RUN_A:=7.6
const RUN_B:=17.0
const NOSE_A:=10.6
const NOSE_B:=12.6
const ROOF_Y:=-0.3995
const PEN_EPS:=0.005
const TOUCH_LO:=0.008
const TOUCH_HI:=0.04
const LAG_MAX:=200

var g
var sleigh
var sv
var deer:Array=[]
var nodes:Array=[]
var roof:Node3D
var checks:=0
var faults:=0
var skips:=0
var total:=0.
var taps:=0
var away_t:=0.
var away_reported:=false
var pending:Array=[]

var rendered:=false

func _initialize()->void:
	rendered=DisplayServer.get_name()!="headless" and "--isolated" in OS.get_cmdline_user_args()
	var folder:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	if not user.begins_with(folder) or AudioServer.get_driver_name()!="Dummy" or (DisplayServer.get_name()!="headless" and not rendered):
		printerr("环境不符：需要无头或隔离渲染、Dummy 音频，且 APPDATA 隔离到 game/builds/verify/ 之下")
		quit(2)
		return
	go.call_deferred()

func check(ok:bool,title:String)->void:
	checks+=1
	if ok:return
	faults+=1
	printerr("FAIL ",title)

func skip(title:String)->void:
	skips+=1
	printerr("SKIP ",title)

func _gp(node:Node3D,path:String)->Node3D:
	return node.get_node(path) as Node3D

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://deer24_walk.cfg"
	var d=g.tale
	d.begin()
	g._update_view()
	g.ui.render()
	check(d.st.key!="","小屋故事已开始")
	sleigh=d.sleigh
	check(sleigh!=null,"雪橇夜控制器已挂上")
	await _walk(d)
	if sleigh==null or not sleigh.active or sleigh.sky==null:
		check(false,"雪橇夜未能激活，无法采样")
		_finish()
		return
	sv=sleigh.sky
	check(sv.cam!=null,"雪橇夜独立相机已就绪")
	print("INFO 视口 ",sv.cam.get_viewport().get_visible_rect().size," 比例 ",
		snappedf(sv.cam.get_viewport().get_visible_rect().size.aspect(),.001))
	# —— 新接口在位检查：缺失即交还待联测（退出码 3）——
	deer=_collect_deer()
	check(deer.size()==2,"鹿根数量 %d（应 2）"%deer.size())
	var want:Array=["Head/Nose","Bell","TackL","TackR",
		"L0","L1","L2","L3",
		"L0/Shin","L1/Shin","L2/Shin","L3/Shin",
		"L0/Shin/Sole","L1/Shin/Sole","L2/Shin/Sole","L3/Shin/Sole"]
	for i in deer.size():
		var a:Node3D=deer[i]
		for p in want:
			if a.get_node_or_null(p)==null:
				pending.append("Deer%d/%s"%[i,p])
	check(pending.is_empty(),"鹿的新接口节点全部在位（缺失 %d 项）"%pending.size())
	if not pending.is_empty():
		_smoke()
		printerr("PENDING 待联测：鹿的新接口节点尚未就位（Kimi 建模中），产品结论不评")
		for p in pending:printerr("  缺少 ",p)
		_finish(3)
		return
	_cache_nodes()
	_stage()
	if roof==null:
		_finish()
		return
	_tack_structure()
	_visible_rig()
	_window_sleeve()
	# —— 正常模式全程网格采样 ——
	var rel:=_series()
	var knee:=_series()
	var ang:=_series()
	var minroof_all:=1e9
	var invis:=0
	for t in _grid(W1_A,W1_B,STEP):
		var s:=_sample(t,false)
		if not s.vis:invis+=1
		minroof_all=minf(minroof_all,s.minroof)
		if t>=RUN_A and t<=RUN_B:
			for i in 2:
				for j in 4:
					rel[i][j].append(s.rel[i*4+j])
					knee[i][j].append(s.knee[i*4+j])
					ang[i][j].append(s.ang[i*4+j])
	var minroof_w2:=1e9
	for t in _grid(W2_A,W2_B,STEP):
		var s:=_sample(t,false)
		if not s.vis:invis+=1
		minroof_w2=minf(minroof_w2,s.minroof)
	check(invis==0,"可见帧里队伍全程可见（不可见 %d 次）"%invis)
	print("INFO 全程最低蹄底（屋面局部） W1=%.4f W2=%.4f 屋面=%.4f"%[minroof_all,minroof_w2,ROOF_Y])
	check(minroof_all>=ROOF_Y-PEN_EPS,"屋面不穿插：7.15..20.8 最低蹄底余量 %.4f"%[minroof_all-ROOF_Y])
	check(minroof_w2>=ROOF_Y-PEN_EPS,"屋面不穿插：屋顶起飞段最低蹄底余量 %.4f"%[minroof_w2-ROOF_Y])
	# —— 跑动段四条小腿屈伸 ——
	for i in 2:
		var rel_min:=1e9
		var knee_min:=1e9
		var ang_min:=1e9
		for j in 4:
			rel_min=minf(rel_min,_amp(rel[i][j]))
			knee_min=minf(knee_min,_amp(knee[i][j]))
			ang_min=minf(ang_min,_amp(ang[i][j]))
		print("INFO 鹿%d 屈伸最小幅值：蹄底 %.4f m 膝距 %.4f m 膝角 %.2f°"%[i,rel_min,knee_min,ang_min])
		check(rel_min>=.015 and knee_min>=.006 and ang_min>=2.,
			"鹿%d 四条小腿屈伸可见（蹄底 %.4f 膝距 %.4f 膝角 %.2f°）"%[i,rel_min,knee_min,ang_min])
		var flat:=0
		for a in [[0,1],[2,3],[0,2],[1,3],[0,3],[1,2]]:
			if absf(_corr(rel[i][a[0]],rel[i][a[1]]))>.95:flat+=1
		check(flat<=4,"鹿%d 四腿交替、不同起同落（近同相对数 %d/6）"%[i,flat])
	_phase_check(rel)
	_landing_and_delivery()
	# —— 近景鼻子可见 ——
	_nose_check()
	# —— 停稳四蹄落地 ——
	var pa:=_probe(20.3,false)
	var pb:=_probe(20.7,false)
	var drift:=_diff(pa,pb)
	check(drift<=1e-5,"停稳：20.3 与 20.7 姿态一致（最大偏差 %s）"%drift)
	for q in [20.3,20.7]:
		_last_soles=_sample(q,false).soles
		for i in 2:
			check(_touch_ok(i),"停稳：%.1f 鹿%d 四蹄落在屋面触地带（%s）"%[q,i,_touch_text(i)])
	# —— 离开 ——
	var sa:=_sample(W2_A+.07,false)
	var sb:=_sample(W2_B-.04,false)
	check(sb.minroof-sa.minroof>=.25,"离开：最低蹄底抬升 %.3f m（要求 ≥0.25）"%[sb.minroof-sa.minroof])
	check(sb.minroof>=ROOF_Y+.5,"离开：飞远前最低蹄底高于屋面 %.3f m（要求 ≥0.5）"%[sb.minroof-ROOF_Y])
	# —— 少动效：桶内冻结、独立姿态数、档位结论 ——
	var buckets:=[[8.8,9.2,9.6,10.0,10.3],[18.5,18.9,19.3],[31.6,32.0,33.3]]
	for b in buckets.size():
		var base:=_probe(buckets[b][0],true)
		var worst:=0.
		for k in range(1,buckets[b].size()):
			worst=maxf(worst,_diff(base,_probe(buckets[b][k],true)))
		check(worst<=1e-9,"少动效：桶%d 内连续采样无抖动（最大偏差 %s）"%[b+1,worst])
	var poses:={}
	for t in _grid(W1_A,W1_B,.06):
		sv.pose(t,true)
		poses[_pose_key()]=true
	for t in _grid(W2_A,W2_B,.06):
		sv.pose(t,true)
		poses[_pose_key()]=true
	check(poses.size()<=16,"少动效：独立姿态数 %d（要求 ≤16）"%poses.size())
	var sminroof:=1e9
	var soft_ok:=true
	for q in [8.8,12.0,18.5,20.5,31.6]:
		var s:=_sample(q,true)
		sminroof=minf(sminroof,s.minroof)
		if q==20.5:
			_last_soles=s.soles
			for i in 2:
				if not _touch_ok(i):soft_ok=false
	check(sminroof>=ROOF_Y-PEN_EPS,"少动效：屋面不穿插（最低蹄底余量 %.4f）"%[sminroof-ROOF_Y])
	check(soft_ok,"少动效：停稳档位四蹄同样落地")
	# —— 乱序重复采样确定性 ——
	var probe_set:Array=[[7.3,false],[9.3,true],[11.62,false],[14.0,false],[17.5,true],[19.9,false],
		[20.7,false],[31.5,false],[32.7,true],[33.5,false],[12.3,false],[10.0,true],[10.0,true]]
	var first:Array=[]
	for p in probe_set:first.append(_probe(p[0],p[1]))
	var worst:=0.
	for idx in [7,2,11,12,0,8,4,1,9,3,10,5,6]:
		worst=maxf(worst,_diff(first[idx],_probe(probe_set[idx][0],probe_set[idx][1])))
	check(worst<=1e-9,"乱序重放确定性（最大偏差 %s）"%worst)
	var dup:=_diff(first[11],first[12])
	check(dup<=1e-9,"同刻连采两次不漂移（偏差 %s）"%dup)
	_flight_save()
	_finish()

# 同名空节点也能通过姿态测试。另取关节实际带动的实体网格，检查鼻尖和八处踝部。
func _solid(joint:Node3D)->MeshInstance3D:
	var part:=joint.get_node_or_null("Batch_solid") as MeshInstance3D
	var ok:=part!=null and part.mesh!=null and part.mesh.get_surface_count()>0 and part.is_visible_in_tree()
	check(ok,"%s 直接带动可见网格"%joint.get_path())
	return part if ok else null

func _visible_rig()->void:
	sv.pose(11.04,false)
	var joints:=[]
	for i in 2:
		var nose:Node3D=nodes[i].nose
		var face:=_solid(nose.get_parent_node_3d())
		if face:
			var tip:=face.to_local(nose.global_position)
			var nearest:=INF
			for v:Vector3 in face.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				nearest=minf(nearest,v.distance_to(tip))
			check(nearest<.002,"鹿%d 鼻端在头部网格上，偏差 %.5f"%[i,nearest])
		for j in 4:
			var shin:Node3D=nodes[i].legs[j][1]
			var calf:=_solid(shin)
			var foot:=_solid(_gp(shin,"Hoof"))
			if not calf or not foot:continue
			# 后腿从膝到踝向前弯，取最下端截面，不能用整段小腿的中心线。
			var bottom:=calf.get_aabb().position.y
			var ring:=AABB()
			var found:=false
			for v:Vector3 in calf.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if v.y>bottom+.004:continue
				ring=ring.expand(v) if found else AABB(v,Vector3.ZERO)
				found=true
			if not found:continue
			var ankle:=ring.get_center()
			var sole:Node3D=nodes[i].legs[j][2]
			var shape:=foot.get_aabb()
			check(absf(foot.to_local(sole.global_position).y-shape.position.y)<.002,"鹿%d 第%d蹄网格底面与蹄印锚点等高"%[i,j])
			joints.append([calf,ankle,foot,shape.grow(-.004)])
	var misses:=0
	for t in [11.04,12.,19.04,32.4]+_grid(17.8,19.1,.02):
		sv.pose(t,false)
		for pair in joints:
			var at:Vector3=pair[2].to_local(pair[0].to_global(pair[1]))
			if not pair[3].has_point(at):
				if misses==0:printerr("首个脱离 ",pair[2].get_path()," t=",t," 踝=",at," 蹄=",pair[3])
				misses+=1
	print("INFO 踝部网格 ",joints.size()," 处，腿末中心脱出蹄包围盒 ",misses," 次")
	check(joints.size()==8 and misses==0,"屈伸、落地和起飞时小腿末端与蹄部保持重叠")

func _window_sleeve()->void:
	sv.pose(24.08,false)
	var sleeve:=_solid(sv.sleeps.mitten)
	if not sleeve:return
	var cap:=PackedVector3Array()
	for v:Vector3 in sleeve.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if v.distance_to(sv.sleeps.SLEEVE_ROOT)<.15:cap.append(v)
	check(cap.size()>=3,"窗台袖根有实际端面")
	if cap.size()<3:return
	for soft in [false,true]:
		var lowest:=-INF
		var count:=0
		for t in _grid(22.35,26.97,.02)+[24.08]:
			sv.pose(t,soft)
			if not sleeve.is_visible_in_tree():continue
			count+=1
			for v in cap:
				var point:Vector2=sv.cam.unproject_position(sleeve.to_global(v))
				lowest=maxf(lowest,point.y)
		print("INFO 窗台少动效=",soft," 可见采样 ",count," 袖根最低投影 y=",lowest)
		check(count>0 and lowest<0.,"提盒、放下、抽手全段袖根在画顶外")

func _flight_save()->void:
	# 按真正的故事时钟推进，存下绿盒刚从手中松开的瞬间。读回走演出入口。
	g.eve.audio=false
	g.ui.motion_off=false
	sleigh.step(30.21-sleigh.elapsed)
	var saved:Vector3=sv.parcel.global_position
	var checkpoint:="user://reindeer_chimney.cfg"
	check(sleigh.active and sv.parcel.visible and g.sim.done.get("tale_flight",0)==3021,"绿盒落下时记住进度")
	sleigh.freeze()
	sleigh.step(.71)
	check(absf(sleigh.elapsed-30.21)<.001,"暂停时留在原画面")
	check(g.sim.save_at(checkpoint),"送礼途中存档")
	sleigh.freeze()
	sleigh.step(1.4)
	check(not sv.parcel.visible,"飞起后绿盒留在屋里")
	check(g.sim.read_at(checkpoint),"取回烟囱前的档")
	g.tale.loaded()
	check(sleigh.active and not sleigh.replay and not sleigh.paused and absf(sleigh.elapsed-30.21)<.011,"读档从原处续播")
	check(sv.parcel.visible and sv.parcel.global_position.distance_to(saved)<.002,"读档没有多送盒子或重播开头")
	sleigh.back()
	check(g.tale.st.away and g.camera.is_current(),"暂离归还小屋相机")
	g.tale.resume()
	check(sleigh.active and absf(sleigh.elapsed-30.21)<.011,"从小屋回来仍在绿盒落下处")
	sleigh.step(Flight.END)
	check(not sleigh.active and g.tale.st.key=="morning" and g.sim.done.get("tale_visit",false) and not g.sim.done.has("tale_flight"),"放完清掉播放指针，正常交回 25 号早晨")

func _landing_and_delivery()->void:
	# 按真实关节坐标检查先后着地，站稳后雪橇还会向前滑，鹿蹄要留在原地。
	var slide:=0.
	var gap:=0.
	var distinct:={}
	for i in 2:
		for j in 4:
			var at:=Flight.contact(i,j)
			var hoof:=_gp(deer[i],"L%d/Shin/Hoof"%j)
			sv.pose(at-.062,false)
			var clear:=hoof.global_position.y
			sv.pose(at,false)
			var start:=hoof.global_position
			distinct[roundi(at*1000.)]=true
			check(clear>start.y+.005,"鹿%d 第%d蹄着地前仍有高度"%[i,j])
			for t in _grid(at,Flight.STOP+.01,.039):
				sv.pose(t,false)
				slide=maxf(slide,hoof.global_position.distance_to(start))
				gap=maxf(gap,absf(hoof.global_position.y-ROOF_Y))
	check(distinct.size()==8 and Flight.contact(0)<Flight.RUNNERS,"八蹄错开着地，早于橇板触雪")
	check(slide<.002 and gap<.002,"落蹄后保持贴地，最大滑移 %.6f 高差 %.6f"%[slide,gap])
	check(Flight.distance_left(Flight.RUNNERS)>.15 and Flight.distance_left(Flight.STOP)==0.,"橇板落雪后有减速滑行")
	var knocks:=[]
	for cue in sleigh.bells.CUES:
		if str(cue[1])=="hoof":knocks.append(cue[0])
	check(knocks.size()==2 and is_equal_approx(knocks[0],Flight.contact(0)) and is_equal_approx(knocks[1],Flight.contact(1)),"两组四蹄声与各自第一蹄同步")
	var radius:=0.
	for t in _grid(3.2,Flight.HOME,.12):
		sv.pose(t,false)
		var moon:Vector3=sv.sky.get_shader_parameter("moon")
		radius=maxf(radius,moon.z)
	check(radius>.045 and radius<=.081,"月面直径不超过画面高度的 16.2%")
	for t in [7.53,9.4,16.9,18.25,32.57]:
		sv.pose(t,false)
		check(sv.wake.visible and sv.wake.strip.get_surface_count()==2,"%.2f 秒两条橇轨留下金色尾迹"%t)
	for t in [19.85,23.12,29.89,34.91]:
		sv.pose(t,false)
		check(not sv.wake.visible,"%.2f 秒不残留上个镜头的尾迹"%t)
	for soft in [false,true]:
		sv.pose(29.55,soft)
		check(sv.parcel.visible and sv.glove.visible and not sv.train.visible,"烟囱上方能看见绿盒和手套，少动效=%s"%soft)
		check(sv.parcel.get_node_or_null("SnowGlobe/GlobeBody")==null,"屋顶未额外加载盒内角色组")
		var from:float=sv.parcel.position.y
		sv.pose(30.41,soft)
		check(sv.parcel.visible and sv.parcel.position.y<from-.30,"能看见绿盒沉入烟囱，少动效=%s"%soft)
		sv.pose(30.8,soft)
		check(not sv.parcel.visible and not sv.glove.visible,"落盒后手套与盒子离画，少动效=%s"%soft)
		sv.pose(Flight.ROOFTOP+.5,soft)
		check(not sv.parcel.visible and not sv.glove.visible and sv.train.visible,"投递后返回雪橇，少动效=%s"%soft)
	sv.pose(29.89,false)
	var box_y:float=sv.parcel.position.y
	var hand_y:float=sv.glove.position.y
	sv.pose(30.32,false)
	check(sv.parcel.position.y<box_y-.23 and sv.glove.position.y>hand_y,"松手后绿盒落入烟囱，手套独立收回")

func _finish(code:int=-1)->void:
	g.queue_free()
	await process_frame
	print("REINDEER ",checks," checks ",faults," failures ",skips," skipped pending=",pending.size())
	if code>=0:quit(code)
	else:quit(1 if faults else 0)

# —— 走到雪橇夜 ——
func _walk(d)->void:
	var slot:=""
	var watch:=""
	var still:=0.
	for i in WALK_CAP:
		var key:String=d.st.key
		var tag:String="%s-%d-%s-%s"%[key,d.st.line,d.wait_for,d.action]
		if tag!=watch:
			watch=tag
			still=0.
			if key!=slot:
				slot=key
				print("WALK_AT ",key,":",d.st.line," t=",snappedf(total,.1))
		if g.eve.active:
			if g.eve.paused:g.eve.freeze(false)
			preload("res://tests/snow_choice_driver.gd").answer(g.eve)
		var transit:bool=d.moving or d.cutting
		if d.st.away:
			away_t+=DT
			if away_t>1.2:
				away_t=0.
				if not away_reported:
					away_reported=true
					check(false,"走到雪橇前出现计划外退场 "+key)
				d.choose()
		elif not g.eve.active and not transit:
			if d.wait_for=="blocked" and d.age>1.:
				d.choose()
			elif d.wait_for=="":
				if d.talking:
					if d.age>.55:d.choose()
				elif d.action!="":
					_cue(d,key,d.st.line)
		if sleigh!=null and sleigh.active and sleigh.sky!=null:
			print("SLEIGH_ON tick=",i," t=",snappedf(total,.1))
			return
		g._process(DT)
		total+=DT
		still+=DT
		if still>STALL:
			check(false,"走向雪橇时卡住超过 %.0f 秒 %s"%[STALL,watch])
			return
		if i%100==99:await process_frame
	check(false,"步数超时未进雪橇（停在 %s:%d）"%[d.st.key,d.st.line])

func _cue(d,key:String,line:int)->void:
	# quilt:6 是「关灯」入口，动作一出现就按，不等档位。
	if key=="quilt" and line==6:
		d.choose()
		return
	if d.age<=.56:return
	match d.action:
		"beat":
			if d.beats.count<3 and d.beats.since>.64:d.choose()
		"wait":
			if taps==0:
				taps+=1
				d.choose()
		_:
			d.choose()

# —— 通道空跑：接口未就位时只证明采样可用，不评产品 ——
func _smoke()->void:
	sv.pose(9.0,false)
	check(sv.train.visible,"通道空跑：跑动帧队伍可见")
	sv.pose(20.5,false)
	check(sv.train.visible and sv.cam!=null,"通道空跑：停稳帧可采样")

func _collect_deer()->Array:
	var out:Array=[]
	if sv.get("deer")!=null and sv.deer.size()==2:
		out=sv.deer
	elif sv.get("train")!=null:
		for c in sv.train.find_children("Deer*","Node3D",false,false):out.append(c)
	return out

func _cache_nodes()->void:
	nodes=[]
	for i in 2:
		var a:Node3D=deer[i]
		var legs:Array=[]
		for j in 4:
			legs.append([_gp(a,"L%d"%j),_gp(a,"L%d/Shin"%j),_gp(a,"L%d/Shin/Sole"%j)])
		nodes.append({
			"nose":_gp(a,"Head/Nose"),"bell":_gp(a,"Bell"),
			"tackL":_gp(a,"TackL"),"tackR":_gp(a,"TackR"),"legs":legs})

func _stage()->void:
	roof=sv.roof as Node3D
	if roof==null:roof=sv.find_child("LastRoof",true,false) as Node3D
	check(roof!=null,"屋面节点 LastRoof 在位")

# —— 缰绳挽具（结构层）：能读的只有节点变换本身 ——
func _tack_structure()->void:
	sv.pose(20.3,false)
	for i in 2:
		var a:Node3D=deer[i]
		var rec:Dictionary=nodes[i]
		var inv:=a.global_transform.affine_inverse()
		var l:Vector3=inv*(rec.tackL as Node3D).global_position
		var r:Vector3=inv*(rec.tackR as Node3D).global_position
		var wide:=maxf(absf(l.z),absf(r.z))
		var ok:=l.z*r.z<0. and wide>=.15 \
			and absf(absf(l.z)-absf(r.z))<=.3*wide and absf(l.x-r.x)<=.05
		print("INFO 鹿%d 挽具局部坐标 TackL=(%.3f,%.3f,%.3f) TackR=(%.3f,%.3f,%.3f)"%[
			i,l.x,l.y,l.z,r.x,r.y,r.z])
		check(ok,"鹿%d TackL/TackR 分居正负 z 两侧且左右对称（L.z=%.3f R.z=%.3f）"%[i,l.z,r.z])
	if sv.get("santa")!=null:
		for i in 2:
			var palm:Node3D=sv.santa.get_node_or_null(("Arm" if i==0 else "Guide")+"/Elbow/Palm/Grip")
			var start:Node3D=sv.santa.get_node_or_null("Reins" if i==0 else "FarReins")
			check(palm!=null and start!=null,"缰绳%d 手心与锚点齐全"%i)
			if not palm or not start:return
			for soft in [false,true]:
				var drift:=.0
				for t in _grid(W1_A,W1_B,.08)+_grid(W2_A,W2_B,.08):
					sv.pose(t,soft)
					drift=maxf(drift,palm.global_position.distance_to(start.global_position))
				check(drift<.002,"缰绳%d 手心和锚点同步（少动效 %s，偏差 %.5f 米）"%[i,soft,drift])
	else:
		skip("santa 节点不可达，手心锚点未验")
	# 渲染线末端与铜环贴合：headless 读不到 MultiMesh 实例缓冲（写读回实验：写后读回恒为单位变换，
	# RenderingServer 缓冲 size=0，实例 AABB 退化），留待可渲染隔离环境复测。
	if not rendered:
		skip("缰绳末端与铜环需另跑隔离渲染检查")
		return
	var lines:Array=sv.train.find_children("*","MultiMeshInstance3D",true,false)
	check(lines.size()==2,"两只鹿各一根缰绳")
	if lines.size()!=2:return
	for soft in [false,true]:
		var gap:=0.
		var handles:=0.
		for t in _grid(W1_A,W1_B,.04)+_grid(W2_A,W2_B,.04):
			sv.pose(t,soft)
			for i in 2:
				var inst:=lines[i] as MultiMeshInstance3D
				var mm:=inst.multimesh
				var first:=mm.get_instance_transform(0)
				var hand:=inst.to_global(first.origin-first.basis.y*.5)
				var glove:Node3D=sv.santa.get_node(("Arm" if i==0 else "Guide")+"/Elbow/Palm/Grip")
				handles=maxf(handles,hand.distance_to(glove.global_position))
				var last:=mm.get_instance_transform(mm.instance_count-1)
				var tip:=inst.to_global(last.origin+last.basis.y*.5)
				var buckle:Node3D=nodes[i].tackL if i==0 else nodes[i].tackR
				gap=maxf(gap,tip.distance_to(buckle.global_position))
		print("INFO 少动效=",soft," 缰绳末端最大偏差 ",gap," 掌心端最大偏差 ",handles)
		check(handles<.002,"两条缰绳分别从两只手套中引出")
		check(gap<.002,"两条缰绳的末端分别落在各自肩扣上")

# —— 采样 ——
func _grid(a:float,b:float,step:float)->Array:
	var out:Array=[]
	var t:=a
	while t<=b+1e-9:
		out.append(t)
		t+=step
	return out

func _series()->Array:
	var out:Array=[]
	for i in 2:
		var legs:Array=[]
		for j in 4:legs.append(PackedFloat64Array())
		out.append(legs)
	return out

func _sample(t:float,soft:bool)->Dictionary:
	sv.pose(t,soft)
	var out:={
		"vis":sv.train.visible,
		"minroof":1e9,
		"rel":PackedFloat64Array(),"knee":PackedFloat64Array(),
		"ang":PackedFloat64Array(),
		"soles":PackedFloat64Array()}
	var inv:=roof.global_transform.affine_inverse()
	for i in 2:
		var rec:Dictionary=nodes[i]
		var root_y:float=(deer[i] as Node3D).global_position.y
		for j in 4:
			var trio:Array=rec.legs[j]
			var lj:Node3D=trio[0]
			var sh:Node3D=trio[1]
			var so:Node3D=trio[2]
			var pg:Vector3=so.global_position
			var ly:Vector3=inv*pg
			out.minroof=minf(out.minroof,ly.y)
			out.soles.append(ly.y)
			out.rel.append(pg.y-root_y)
			out.knee.append(pg.distance_to(lj.global_position))
			var u:Vector3=(sh.global_position-lj.global_position).normalized()
			var v:Vector3=(pg-sh.global_position).normalized()
			out.ang.append(rad_to_deg(acos(clampf(u.dot(v),-1.,1.))))
	return out

func _probe(t:float,soft:bool)->PackedFloat64Array:
	var s:=_sample(t,soft)
	var n:=PackedFloat64Array()
	_push(n,sv.train.global_position)
	for i in 2:
		var a:Node3D=deer[i]
		var xf:=a.global_transform
		_push(n,xf.origin)
		_push(n,xf.basis.x)
		_push(n,xf.basis.z)
		var rec:Dictionary=nodes[i]
		for node in [rec.nose,rec.bell,rec.tackL,rec.tackR]:
			_push(n,(node as Node3D).global_position)
		for j in 4:
			for node in rec.legs[j]:_push(n,(node as Node3D).global_position)
	for v in s.soles:n.append(v)
	return n

func _push(n:PackedFloat64Array,v:Vector3)->void:
	n.append(v.x);n.append(v.y);n.append(v.z)

func _diff(a:PackedFloat64Array,b:PackedFloat64Array)->float:
	if a.size()!=b.size():return 1e18
	var worst:=0.
	for i in a.size():worst=maxf(worst,absf(a[i]-b[i]))
	return worst

var _last_soles:=PackedFloat64Array()

func _touch_ok(i:int)->bool:
	var ok:=true
	for j in 4:
		var ly:float=_last_soles[i*4+j]
		if ly<ROOF_Y-TOUCH_LO or ly>ROOF_Y+TOUCH_HI:ok=false
	return ok

func _touch_text(i:int)->String:
	var parts:=PackedStringArray()
	for j in 4:parts.append("%.3f"%[_last_soles[i*4+j]])
	return "蹄底 "+str(parts)

func _pose_key()->String:
	var parts:=PackedStringArray()
	parts.append("%.6f,%.6f,%.6f"%[sv.train.global_position.x,sv.train.global_position.y,sv.train.global_position.z])
	for i in 2:
		var a:Node3D=deer[i]
		var o:=a.global_position
		parts.append("%.6f,%.6f,%.6f"%[o.x,o.y,o.z])
		for j in 4:
			var so:Node3D=nodes[i].legs[j][2]
			var p:Vector3=so.global_position
			parts.append("%.6f"%[p.x]);parts.append("%.6f"%[p.y]);parts.append("%.6f"%[p.z])
	return " ".join(parts)

func _nose_check()->void:
	var vp:Vector2=sv.cam.get_viewport().get_visible_rect().size
	check(vp.x>4. and vp.y>4.,"视口尺寸有效 %s"%[vp])
	var ratio:=[0.,0.]
	var cnt:=0
	var t:=NOSE_A
	while t<=NOSE_B+1e-9:
		sv.pose(t,false)
		cnt+=1
		for i in 2:
			var p:Vector3=(nodes[i].nose as Node3D).global_position
			if not sv.cam.is_position_behind(p):
				var sp:Vector2=sv.cam.unproject_position(p)
				if Rect2(Vector2.ZERO,vp).has_point(sp):
					ratio[i]=ratio[i]+1.
		t+=.1
	ratio[0]=ratio[0]/cnt
	ratio[1]=ratio[1]/cnt
	print("INFO 近景鼻框内比例 鹿0=%.2f 鹿1=%.2f（抽样 %d）"%[ratio[0],ratio[1],cnt])
	check(maxf(ratio[0],ratio[1])>=.8,"近景鼻子可见 ≥80%%（鹿0=%.2f 鹿1=%.2f）"%[ratio[0],ratio[1]])

func _phase_check(rel:Array)->void:
	var a:PackedFloat64Array=rel[0][0]
	var b:PackedFloat64Array=rel[1][0]
	var r0:=_corr(a,b)
	var peak:=Vector2(0,-2)
	for lag in range(-LAG_MAX,LAG_MAX+1):
		if lag==0:continue
		var va:=PackedFloat64Array()
		var vb:=PackedFloat64Array()
		for i in a.size():
			var k:int=i+lag
			if k<0 or k>=b.size():continue
			va.append(a[i])
			vb.append(b[k])
		var r:=_corr(va,vb)
		if r>peak.y:peak=Vector2(lag,r)
	print("INFO 两鹿同刻相关 %.3f，峰相关 %.3f @ lag=%d（%.2f 秒）"%[r0,peak.y,peak.x,peak.x*STEP])
	var locked:=r0>.98
	var shared:=maxf(r0,peak.y)>=.5
	check(not locked and shared,"两鹿相位错开且有共同步态（同刻相关 %.3f 峰 %.3f）"%[r0,peak.y])

func _amp(a:PackedFloat64Array)->float:
	if a.size()<2:return 0.
	var lo:=a[0]
	var hi:=a[0]
	for v in a:
		lo=minf(lo,v)
		hi=maxf(hi,v)
	return hi-lo

func _corr(a:PackedFloat64Array,b:PackedFloat64Array)->float:
	var n:=a.size()
	if n<8 or n!=b.size():return 0.
	var ma:=0.
	var mb:=0.
	for i in n:
		ma+=a[i]
		mb+=b[i]
	ma/=n
	mb/=n
	var va:=0.
	var vb:=0.
	var ab:=0.
	for i in n:
		var da:=a[i]-ma
		var dbv:=b[i]-mb
		va+=da*da
		vb+=dbv*dbv
		ab+=da*dbv
	if va<1e-12 or vb<1e-12:return 0.
	return ab/sqrt(va*vb)
