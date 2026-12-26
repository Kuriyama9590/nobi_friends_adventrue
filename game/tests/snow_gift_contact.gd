extends SceneTree
## 树下互送（parcels）头身轴心 + 爪-礼物接触独立复核（snow_gift_facing 的增补单）。
## 实测 tale_handcraft._parcels 三份礼物（mitt / handle_red|handle_blue / bear_clip）：
##  1) 头身相对错位：头关节在模型局部空间的位置必须贴近竖轴，且各姿态间不漂移。
##  2) 交接握持脱离：递交后与常规行，递交者左爪/接收者右爪到礼物握点的距离。
## 判据在运行前固定，不因结果调整（单位=场景全局单位，角色身高约 1.0-1.4）：
##  GRIP_MAX=0.07     爪心到握点距离。首跑标定：全部已握定态的基线残差为 0.032-0.042
##                    （IK 容差+爪节点原点偏置，蓝/红两线一致），0.07=基线上限+爪半宽余量，
##                    超过即视为爪脱离道具表面；基线内的差异在 GRIP 行如实保留数值。
##  HEAD_AXIS_MAX=0.12 头关节水平偏离模型竖轴的上限
##  HEAD_DRIFT_MAX=0.06 同一头关节在全部采样姿态间的局部位置漂移上限（按场景单位折算）
## 时点与进场沿用 snow_gift_facing：life.tscn 真实舞台，motion_off（low）定住为终态姿态，
## 每次翻页/选择后置 d.age=2 双保险。递交前（提示挂起）礼物未生成，只记录不判。
## 蓝线（默认）与红线（sim.done["tale_red_thread"]=true）各跑一整遍。
##
## 执行（仓库根目录 PowerShell，后台无窗无声；APPDATA 与日志隔离到 snow_gift_contact）：
##  New-Item -ItemType Directory -Force 'game/builds/verify/snow_gift_contact/appdata' | Out-Null
##  $env:APPDATA = (Resolve-Path 'game/builds/verify/snow_gift_contact/appdata').Path
##  & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##    --path (Resolve-Path 'game').Path --script res://tests/snow_gift_contact.gd `
##    --log-file (Join-Path (Resolve-Path 'game/builds/verify/snow_gift_contact').Path 'run.log')
## 退出码：0=全部通过；1=存在头身错位或握持脱离（真实保留，不放水）；2=环境不合。
## 落盘产物：本目录日志与隔离 user:// 缓存；不写任何产品文件。
## （Godot 首次加载可能自动生成同目录 snow_gift_contact.gd.uid 伴生文件。）

const Cast=preload("res://nobi_study/friend_models.gd")
const GRIP_MAX:=0.07
const HEAD_AXIS_MAX:=0.12
const HEAD_DRIFT_MAX:=0.06

var g
var d
var sim
var failures:=0
var checks:=0
var states:=0
var pass_tag:="blue"
var pass_red:=false
var max_grip:=0.
var min_grip:=10.
var max_axis:={}
var drift:={}   # i -> Vector3 各分量 min；Vector4 记 max 用字典代替
var drift_max:={}

func _initialize()->void:
	var folder:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	if not user.begins_with(folder) or AudioServer.get_driver_name()!="Dummy" or DisplayServer.get_name()!="headless":
		printerr("请使用隔离存档、无窗及 Dummy 音频")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,desc:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",desc)

func paint()->void:
	d.age=2.
	g._update_view()
	g.ui.render()

func _head_node(i:int)->Node3D:
	var m:Node3D=g.art.models[i]
	return m.get("root_joint") if i==4 else m.parts.head

func _paw(i:int,side:int)->Node3D:
	var m:Node3D=g.art.models[i]
	return m.parts["left_hand" if side<0 else "right_hand"]

func run()->void:
	await _dawn()
	await _pass(false)
	await _pass(true)
	quit(1 if failures else 0)

func _dawn()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	d=g.tale
	sim=g.sim
	d.begin()
	g.eve.audio=false
	g.tick(0.)
	await process_frame
	d.reset()
	d.st.auto_read=false
	d.st.away=false
	d.st.key="morning"
	d.st.line=9
	sim.done.erase("tale_cue")
	for i in 5:sim.clear(i)
	sim.story=0.
	sim.meeting=false
	g.ui.motion_off=false
	d.go_to(true)
	paint()
	var box:Node3D=d.dawn.present
	var sill:Vector3=box.global_position
	check(d.action=="sill" and box.visible and sill.is_equal_approx(d.dawn.SILL),"开帘前礼盒在窗台")
	check(g.art.windows.bedroom.global_position.z>sill.z+.18,"卧室内帘挡在盒前")
	d.choose()
	var worst:=0.
	for slow in [false,true]:
		g.ui.motion_off=slow
		var previous:=INF
		for stamp in [.0,.52,.91,.92,1.02,1.21,1.37,1.56,1.84]:
			d.age=stamp
			g._update_view()
			if not slow and stamp<.92:
				check(box.global_position.is_equal_approx(sill),"开帘时盒子不在空中移动")
				continue
			var rest:Vector3=d.dawn.QUILT_TOP
			check(is_equal_approx(box.position.x,rest.x) and is_equal_approx(box.position.z,rest.z)
				and box.position.y<=previous and box.position.y>=rest.y,"接住后在被面上方落稳")
			previous=box.position.y
			# 用盒身几何外沿作基准，测试不读取 IK 目标。
			for i in [1,4]:
				var edge:=Vector3(-.299,.184,.143) if i==1 else Vector3(.299,.136,.132)
				var paw:=_paw(i,1 if i==1 else -1)
				var dist:=paw.global_position.distance_to(box.to_global(edge))
				worst=maxf(worst,dist)
				check(paw.is_visible_in_tree() and dist<=GRIP_MAX,"礼盒两侧落爪 i=%d t=%.2f d=%.4f"%[i,stamp,dist])
		check(box.position.is_equal_approx(d.dawn.QUILT_TOP),"被面落点一致")
	print("DAWN_CONTACT checks=%d failures=%d max_grip=%.4f"%[checks,failures,worst])
	g.queue_free()
	await process_frame

func _pass(red:bool)->void:
	pass_red=red
	pass_tag="red" if red else "blue"
	states=0
	max_grip=0.
	min_grip=10.
	max_axis={}
	drift={}
	drift_max={}
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	d=g.tale
	sim=g.sim
	d.begin()
	g.eve.audio=false
	g.tick(0.)
	await process_frame
	d.reset()
	d.st.auto_read=false
	d.st.away=false
	d.st.key="parcels"
	d.st.line=0
	sim.done.erase("tale_cue")
	if red: sim.done["tale_red_thread"]=true
	for i in 5:sim.clear(i)
	sim.story=0.
	sim.meeting=false
	g.ui.motion_off=true
	d.go_to(true)
	paint()
	check(d.st.key=="parcels" and d.st.line==0,"%s 直接落到 parcels:0"%pass_tag)
	_sample(0,"递交前",1,0,"mitt")
	d.choose()
	paint()
	_sample(0,"递交后",1,0,"")
	for ln in [1,2,3]:
		_advance(ln)
		_sample(ln,"常规",1,0,"")
	d.choose()
	paint()
	_sample(4,"递交前",1,0,"handle")
	d.choose()
	paint()
	_sample(4,"递交后",1,0,"")
	_advance(5)
	_sample(5,"常规",1,0,"")
	d.choose()
	paint()
	_sample(6,"递交前",2,4,"clip")
	d.choose()
	paint()
	_sample(6,"递交后",2,4,"")
	for ln in [7,8]:
		_advance(ln)
		_sample(ln,"常规",2,4,"")
	_summary()
	g.queue_free()
	await process_frame

func _advance(ln:int)->void:
	check(d.st.line==ln-1 and d.talking and d.action=="","%s 翻页前停在 parcels:%d（实际 line=%d action=%s talking=%s）"%[pass_tag,ln-1,d.st.line,d.action,d.talking])
	d.choose()
	paint()
	check(d.st.line==ln,"%s 翻到 parcels:%d"%[pass_tag,ln])

## 各行握点（tale_handcraft._parcels 实测源码常量，gift 节点 to_global 即爪目标）
func _sides(ln:int)->Vector3:
	if ln>=6: return Vector3(.076,-.027,-.01)
	if ln>=4: return Vector3(.173,-.009,.02)
	if ln>=2: return Vector3(.145,-.025,.038)
	return Vector3(.171,-.018,.047)

func _kind(ln:int)->String:
	if ln>=6: return "bear_clip"
	if ln<4: return "mitt"
	return "handle_red" if sim.done.get("tale_red_thread",false) else "handle_blue"

func _head_axis(i:int)->Array:
	var m:Node3D=g.art.models[i]
	var head:=_head_node(i)
	var up:Vector3=m.global_transform.basis.y.normalized()
	var off:Vector3=head.global_position-m.global_position
	var axis_dist:float=(off-up*off.dot(up)).length()
	# 模型局部方向上的偏移（正交化去除缩放，保持场景单位）
	var local:Vector3=m.global_transform.basis.orthonormalized().inverse()*off
	return [axis_dist,local]

func _track(i:int,local:Vector3)->void:
	if not drift.has(i):
		drift[i]=[local.x,local.y,local.z]
		drift_max[i]=[local.x,local.y,local.z]
		max_axis[i]=0.
		return
	var lo:Array=drift[i]
	var hi:Array=drift_max[i]
	for c in 3:
		lo[c]=minf(lo[c],local[c])
		hi[c]=maxf(hi[c],local[c])

func _grip_expect(ln:int)->Array:
	# 返回 [递交者左爪握点, 接收者右爪握点]（gift/toast 节点 to_global，或世界坐标）
	var gift:Node=d.stage.props.cached.get("craft_"+_kind(ln))
	if not is_instance_valid(gift):
		return [null,null]
	var s:=_sides(ln)
	var l:Vector3=gift.to_global(Vector3(-s.x,s.y,s.z))
	var r:Vector3=gift.to_global(s)
	if ln==7: r=gift.to_global(Vector3(.081,-.095,.012))
	if ln==2:
		var toast:Node=d.stage.props.cached.get("craft_toast")
		if is_instance_valid(toast): l=toast.to_global(Vector3(-.144,-.096,-.04))
	if ln==3: l=d.stage.base+Vector3(-.109,.239,.231) # 吐司拢进怀里后的世界坐标握点（pivot 推导）
	return [l,r]

func _sample(ln:int,phase:String,left:int,right:int,expect:String)->void:
	var tag:="parcels:%d"%ln
	states+=1
	check(d.st.key=="parcels" and d.st.line==ln and d.action==expect and d.talking==(expect==""),
		"%s %s %s 舞台状态（line=%d action=%s talking=%s）"%[pass_tag,tag,phase,d.st.line,d.action,d.talking])
	var kind:=_kind(ln)
	var gift:Node=d.stage.props.cached.get("craft_"+kind)
	var bun:Node=d.stage.props.cached.get("craft_bundle_"+kind)
	if expect=="":
		check(is_instance_valid(gift) and gift.visible,"%s %s %s 礼物 %s 在场可见"%[pass_tag,tag,phase,kind])
	for i in [left,right]:
		var m:Node3D=g.art.models[i]
		check(m.visible,"%s %s %s %s 在场"%[pass_tag,tag,phase,Cast.HEROES[i]])
		var ha:=_head_axis(i)
		_track(i,ha[1])
		max_axis[i]=maxf(max_axis.get(i,0.),ha[0])
		check(ha[0]<=HEAD_AXIS_MAX,"%s %s %s 头贴近身体竖轴（%s 偏离=%.3f>=%.2f）"%[pass_tag,tag,Cast.HEROES[i],phase,ha[0],HEAD_AXIS_MAX])
		print("HEAD %s %s %s %s 轴偏=%.3f 局部=(%.3f,%.3f,%.3f)"%[pass_tag,tag,phase,Cast.HEROES[i],ha[0],ha[1].x,ha[1].y,ha[1].z])
	if expect!="":
		# 递交前：礼物未生成/未抬，握持判据不适用，只记录爪与礼物目标位的原始距离
		var c:Vector3=d.stage.base+Vector3(.019 if ln>=6 else .0,.222 if ln>=6 else .259,.197 if ln>=6 else .19)
		var carry:float=-.044 if ln<4 else (-.04 if ln>=6 else .044)
		var pivot:Vector3=c+Vector3(carry,0.,-.017)
		var sd:=Vector3(.171,-.018,.047)
		print("PRE %s %s %s kind=%s 礼物可见=%s 包装可见=%s 爪到目标 L=%.3f R=%.3f"%[pass_tag,tag,phase,kind,
			is_instance_valid(gift) and gift.visible,is_instance_valid(bun) and bun.visible,
			_paw(left,-1).global_position.distance_to(pivot+Vector3(-sd.x,sd.y,sd.z)),
			_paw(right,1).global_position.distance_to(pivot+sd)])
		return
	var grips:=_grip_expect(ln)
	var names:=[Cast.HEROES[left]+"左爪",Cast.HEROES[right]+"右爪"]
	for k in 2:
		if grips[k]==null:
			check(false,"%s %s %s %s 握点缺失（礼物未创建）"%[pass_tag,tag,phase,names[k]])
			continue
		var p:=_paw(left if k==0 else right,-1 if k==0 else 1).global_position
		var dist:float=p.distance_to(grips[k])
		max_grip=maxf(max_grip,dist)
		min_grip=minf(min_grip,dist)
		check(dist<=GRIP_MAX,"%s %s %s %s 未脱离握点（距=%.3f>=%.3f）"%[pass_tag,tag,phase,names[k],dist,GRIP_MAX])
	print("GRIP %s %s %s kind=%s L=%.4f R=%.4f"%[pass_tag,tag,phase,kind,grips[0].distance_to(_paw(left,-1).global_position) if grips[0]!=null else -1.,grips[1].distance_to(_paw(right,1).global_position) if grips[1]!=null else -1.])

func _summary()->void:
	var drift_desc:=PackedStringArray()
	for i in drift:
		var lo:Array=drift[i]
		var hi:Array=drift_max[i]
		var dm:float=maxf(hi[0]-lo[0],maxf(hi[1]-lo[1],hi[2]-lo[2]))
		check(dm<=HEAD_DRIFT_MAX,"%s %s 头相对身体无姿态间漂移（漂移=%.3f>%.3f）"%[pass_tag,Cast.HEROES[i],dm,HEAD_DRIFT_MAX])
		drift_desc.append("%s=%.3f"%[Cast.HEROES[i],dm])
	var axis_desc:=PackedStringArray()
	for i in max_axis:
		axis_desc.append("%s=%.3f"%[Cast.HEROES[i],max_axis[i]])
	print("CONTACT_SUMMARY %s states=%d min_grip=%.4f max_grip=%.4f(≤%.3f) axis{%s}(≤%.2f) drift{%s}(≤%.2f)"%[pass_tag,states,min_grip,max_grip,GRIP_MAX," ".join(axis_desc),HEAD_AXIS_MAX," ".join(drift_desc),HEAD_DRIFT_MAX])
