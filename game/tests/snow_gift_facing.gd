extends SceneTree
## 树下互送（parcels）身体/头部朝向独立复核。必须将 APPDATA 隔离到 game/builds/verify 下。
## --headless --audio-driver Dummy --path game --script res://tests/snow_gift_facing.gd
## 基于 life.tscn+tale 的真实舞台实测，不读产品源码做字符串判定。
## 采样 0,4,6 递交前后（提示挂起=未拆，按下后=礼物抬起）与 1,2,3,5,7,8 常规，全程少动效。
## 每个采样对左右两只（0-5 行 Nobi+Bobo，6-8 行 Yesbi+Bibi）各取：
##  1) 真实朝前方向（模型根 basis.z 与头关节 basis.z，投影水平面后归一）
##     与对方头部方向做点积：可读的侧对约 0.60 及以上，俩人都正对镜头即不合格。
##  2) 头投影在镜头内（顶部留 78px 章节栏，下界取对白卡片上沿），不在对白后面。
##
## 执行（仓库根目录 PowerShell，后台无窗无声；APPDATA 与日志隔离到 evening23/deer24/qa_face）：
##  New-Item -ItemType Directory -Force 'game/builds/verify/evening23/deer24/qa_face/appdata' | Out-Null
##  $env:APPDATA = (Resolve-Path 'game/builds/verify/evening23/deer24/qa_face/appdata').Path
##  & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##    --path (Resolve-Path 'game').Path --script res://tests/snow_gift_facing.gd `
##    --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/deer24/qa_face').Path 'run.log')
## 退出码：0=全部通过；1=存在朝向或镜头内核对未过（真实保留，不放水）；2=环境不合。
## 落盘产物：引擎日志与隔离 user:// 内的缓存；不写任何产品文件、不改台词与存档内容
## （Godot 首次加载可能自动生成同目录 snow_gift_facing.gd.uid 伴生文件）。

const Cast=preload("res://nobi_study/friend_models.gd")
const SIDE_DOT:=0.60

var g
var d
var sim
var failures:=0
var checks:=0
var samples:=0
var min_body:=INF
var min_head:=INF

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
	g._update_view()
	g.ui.render()

func _head_node(i:int)->Node3D:
	var m:Node3D=g.art.models[i]
	return m.get("root_joint") if i==4 else m.parts.head

func _verdict(v:float)->String:
	return "相向/侧对" if v>=SIDE_DOT else "偏正对镜头"

func run()->void:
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
	for i in 5:sim.clear(i)
	sim.story=0.
	sim.meeting=false
	g.ui.motion_off=true
	d.go_to(true)
	paint()
	check(d.st.key=="parcels" and d.st.line==0,"直接落到 parcels:0")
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
	g.queue_free()
	await process_frame
	_final()

func _advance(ln:int)->void:
	check(d.st.line==ln-1 and d.talking and d.action=="","翻页前停在 parcels:%d 对白（实际 line=%d action=%s talking=%s）"%[ln-1,d.st.line,d.action,d.talking])
	d.choose()
	paint()
	check(d.st.line==ln,"翻到 parcels:%d"%ln)

func _sample(ln:int,phase:String,left:int,right:int,expect:String)->void:
	var tag:="parcels:%d"%ln
	samples+=1
	check(d.st.key=="parcels" and d.st.line==ln and d.action==expect and d.talking==(expect==""),
		"%s %s 舞台状态（line=%d action=%s talking=%s）"%[tag,phase,d.st.line,d.action,d.talking])
	var cam:Camera3D=g.camera
	var size:Vector2=root.get_visible_rect().size
	var card:Rect2=d.paper._card_rect
	var top:=size.y*.806
	if card.size.y>0.:top=minf(top,card.position.y+g.ui.offset.y)
	if ln in [0,4,6]:
		var kind:="bear_clip" if ln>=6 else ("mitt" if ln<4 else ("handle_red" if sim.done.get("tale_red_thread",false) else "handle_blue"))
		var gift:Node=d.stage.props.cached.get("craft_"+kind)
		var bun:Node=d.stage.props.cached.get("craft_bundle_"+kind)
		print("PROP %s %s 礼物可见=%s 包装可见=%s"%[tag,phase,is_instance_valid(gift) and gift.visible,is_instance_valid(bun) and bun.visible])
	var pos:={}
	for i in [left,right]:
		var m:Node3D=g.art.models[i]
		check(m.visible,"%s %s 在场"%[tag,Cast.HEROES[i]])
		pos[i]=_head_node(i).global_position
	for i in [left,right]:
		var other:int=right if i==left else left
		var m:Node3D=g.art.models[i]
		var head:=_head_node(i)
		var dv:Vector3=pos[other]-pos[i]
		var to:=Vector2(dv.x,dv.z)
		var bz:Vector3=m.global_transform.basis.z
		var hz:Vector3=head.global_transform.basis.z
		var body_fwd:=Vector2(bz.x,bz.z)
		var head_fwd:=Vector2(hz.x,hz.z)
		var bd:=-2.
		var hd:=-2.
		if to.length_squared()>1e-8 and body_fwd.length_squared()>1e-8 and head_fwd.length_squared()>1e-8:
			bd=body_fwd.normalized().dot(to.normalized())
			hd=head_fwd.normalized().dot(to.normalized())
		min_body=minf(min_body,bd)
		min_head=minf(min_head,hd)
		print("FACE %s %s %s %s 身体dot=%.3f(%s) 头部dot=%.3f(%s)"%[tag,phase,Cast.HEROES[i],"左" if i==left else "右",bd,_verdict(bd),hd,_verdict(hd)])
		check(bd>=SIDE_DOT,"%s %s 身体与对方相向/侧对（dot=%.3f<%.2f，夹角%.1f°）"%[tag,Cast.HEROES[i],bd,SIDE_DOT,rad_to_deg(acos(clampf(bd,-1.,1.)))])
		check(hd>=SIDE_DOT,"%s %s 头部与对方相向/侧对（dot=%.3f<%.2f）"%[tag,Cast.HEROES[i],hd,SIDE_DOT])
		var behind:=cam.is_position_behind(pos[i])
		check(not behind,"%s %s 头在相机前方"%[tag,Cast.HEROES[i]])
		if not behind:
			var at:Vector2=cam.unproject_position(pos[i])
			var fn:=Vector3(head_fwd.x,0.,head_fwd.y)
			var fv:Vector2=Vector2(-1,-1) if fn.length_squared()<1e-8 else cam.unproject_position(pos[i]+fn.normalized()*.05)
			print("VIEW %s %s 头=(%.0f,%.0f) 脸尖=(%.0f,%.0f) 画面=%s 对白上沿=%.0f"%[tag,Cast.HEROES[i],at.x,at.y,fv.x,fv.y,size,top])
			check(at.x>0. and at.x<size.x and at.y>78. and at.y<top,"%s %s 脸在镜头内且不被对白盖住（头投影=%s 上沿=%.0f）"%[tag,Cast.HEROES[i],at,top])

func _final()->void:
	print("FACING_SUMMARY samples=%d threshold=%.2f min_body_dot=%.3f min_head_dot=%.3f"%[samples,SIDE_DOT,min_body,min_head])
	print("SNOW_GIFT_FACING %d checks %d failures"%[checks,failures])
	quit(1 if failures else 0)
