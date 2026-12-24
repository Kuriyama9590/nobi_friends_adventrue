extends SceneTree
## 袜下相片交接（stockings:10）与早餐后拼照（prints 0,3,4,5,6,7,8,9,10）独立复核。
## 实际入口 life.tscn + tale_presents 舞台实测，不读产品源码做字符串判定。
## 对照少动效（motion_off）与正常两遍；正常遍另采动画中点与按住初态。
## 判据先于运行固定，不放水（单位=场景全局单位，角色身高约 1.0-1.4，卡片 0.30×0.169）：
##  1) 卡片可见：等待与完成后对应卡都在场可见，中心投影在相机前方、画面内且不被对白盖住。
##  2) 拼照（prints 3-5）：pair0 在屏左、pair1 在屏右；等待时中心距≈.434、内边距≈.134
##     （容差 .012）；拼合后中心距≈CARD_W=.30、上下内边角错位≤.008、两面共面（|dot|≥.999）。
##  3) 爪够卡边：分工爪到目标卡边点 ≤.075（同 snow_gift_contact 握持口径）；
##     同角色另一只爪到同点至少远 .05；屏左角色用 -1 爪、屏右用 +1 爪。
##     PAW 行另记「贴卡面」=爪到卡面矩形最近距离，只作证据不另设判据。
##  4) 朝向：头关节前向与递接人或相片中心方向的点积 ≥.60（身体数值如实记录不判）。
##  5) 中心不遮挡：在场爪/头在卡片局部 |x|≤.08、|y|≤.05 且与相机同侧即判遮挡。
##  6) 翻面：prints:0 等待时背面朝镜头属正常（dot<0 记通过），完成后正面朝镜头（dot>0）；
##     stockings:10 属翻面前交接，卡片朝向只记录不判。
##  特例：stockings:10 终态两种模式都是 let_go=1（Banban 已松手），Banban 的距边值
##  只记录不判，Nobi 照常判到边；正常遍另采 age=0 按住初态判双爪压边，少动效无按住态。
##
## 执行（仓库根目录 PowerShell，后台无窗无声；APPDATA 与日志隔离到 snow_print_pairs）：
##  New-Item -ItemType Directory -Force 'game/builds/verify/snow_print_pairs/appdata' | Out-Null
##  $env:APPDATA = (Resolve-Path 'game/builds/verify/snow_print_pairs/appdata').Path
##  & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##    --path (Resolve-Path 'game').Path --script res://tests/snow_print_pairs.gd `
##    --log-file (Join-Path (Resolve-Path 'game/builds/verify/snow_print_pairs').Path 'run.log')
## 退出码：0=全部通过；1=存在可见/几何/够边/朝向/遮挡问题（真实保留，不放水）；2=环境不合。
## 落盘产物：本目录日志与隔离 user:// 缓存；不写任何产品文件。
## （Godot 首次加载可能自动生成同目录 snow_print_pairs.gd.uid 伴生文件。）

const Cast=preload("res://nobi_study/friend_models.gd")
const CARD_W:=0.30
const CARD_H:=0.30*288.0/512.0
const PAW_MAX:=0.075
const FACE_DOT:=0.60
const SEAM_MAX:=0.008
const SEP_TOL:=0.012
const OC_X:=0.08
const OC_Y:=0.05

var g
var d
var sim
var failures:=0
var checks:=0
var samples:=0
var pass_tag:="low"
var low:=true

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

func paint(age:=2.0)->void:
	d.age=age
	g._update_view()
	g.ui.render()

func _head_node(i:int)->Node3D:
	var m:Node3D=g.art.models[i]
	return m.get("root_joint") if i==4 else m.parts.head

func _paw(i:int,side:int)->Node3D:
	var m:Node3D=g.art.models[i]
	return m.parts["left_hand" if side<0 else "right_hand"]

func run()->void:
	await _pass(true)
	await _pass(false)
	print("PRINT_PAIRS_SUMMARY passes=2 samples=%d checks=%d failures=%d"%[samples,checks,failures])
	quit(1 if failures else 0)

func _pass(is_low:bool)->void:
	low=is_low
	pass_tag="low" if is_low else "normal"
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
	g.ui.motion_off=is_low
	_run_stockings()
	_run_prints()
	g.queue_free()
	await process_frame

func _jump(key:String,line:int)->void:
	d.st.key=key
	d.st.line=line
	sim.done.erase("tale_cue")
	for i in 5:sim.clear(i)
	d.go_to(true)
	paint()
	check(d.st.key==key and d.st.line==line,"%s 直接落到 %s:%d（实际 %s:%d）"%[pass_tag,key,line,d.st.key,d.st.line])

func _advance(ln:int)->void:
	check(d.st.line==ln-1 and d.talking and d.action=="","%s 翻页前停在 prints:%d 对白（实际 line=%d action=%s talking=%s）"%[pass_tag,ln-1,d.st.line,d.action,d.talking])
	d.choose()
	paint()
	check(d.st.line==ln,"%s 翻到 prints:%d"%[pass_tag,ln])

func _state(tag:String,phase:String,action:String,talking:bool,ids:Array)->void:
	samples+=1
	check(d.action==action and d.talking==talking,"%s %s 舞台状态（action=%s talking=%s）"%[tag,phase,d.action,d.talking])
	for i in ids:
		check(g.art.models[i].visible,"%s %s %s 在场"%[tag,phase,Cast.HEROES[i]])

func _cards_visible(tag:String,phase:String,keys:Array)->void:
	for k in keys:
		var n:Node3D=d.stage.props.cached.get(k)
		check(is_instance_valid(n) and n.visible,"%s %s %s 保持可见"%[tag,phase,k])

func _occluders()->Array:
	var pts:Array=[]
	for i in 5:
		var m:Node3D=g.art.models[i]
		if not m.visible:continue
		pts.append(_paw(i,-1).global_position)
		pts.append(_paw(i,1).global_position)
		pts.append(_head_node(i).global_position)
	return pts

func _sample_cards(tag:String,phase:String,entries:Array)->void:
	var cam:Camera3D=g.camera
	var size:Vector2=root.get_visible_rect().size
	var paper:Rect2=d.paper._card_rect
	var top:=size.y*.806
	if paper.size.y>0.:top=minf(top,paper.position.y+g.ui.offset.y)
	var pts:=_occluders()
	for e in entries:
		var n:Node3D=d.stage.props.cached.get(e[0])
		check(is_instance_valid(n) and n.visible,"%s %s 卡片 %s 在场可见"%[tag,phase,e[0]])
		if not is_instance_valid(n) or not n.visible:continue
		var c:Vector3=n.global_position
		var behind:=cam.is_position_behind(c)
		check(not behind,"%s %s %s 中心在相机前方"%[tag,phase,e[0]])
		if behind:continue
		var at:Vector2=cam.unproject_position(c)
		check(at.x>0. and at.x<size.x and at.y>78. and at.y<top,"%s %s %s 中心在画面内且不被对白盖住（投影=%s 对白上沿=%.0f）"%[tag,phase,e[0],at,top])
		var inv:Transform3D=n.global_transform.affine_inverse()
		var cam_l:Vector3=inv*cam.global_position
		var dot:float=n.global_transform.basis.z.normalized().dot((cam.global_position-c).normalized())
		if int(e[2])>0:
			check(dot>0.,"%s %s %s 正面朝镜头（dot=%.3f）"%[tag,phase,e[0],dot])
		elif int(e[2])<0:
			check(dot<0.,"%s %s %s 翻动前背面朝镜头属正常（dot=%.3f）"%[tag,phase,e[0],dot])
		else:
			print("CARD %s %s %s 朝向dot=%.3f（翻面前，只记录）"%[tag,phase,e[0],dot])
		for p in pts:
			var l:Vector3=inv*p
			if absf(l.x)<=OC_X and absf(l.y)<=OC_Y and l.z*cam_l.z>0.:
				check(false,"%s %s %s 中心被遮挡（遮挡点局部 %.3f,%.3f,%.3f）"%[tag,phase,e[0],l.x,l.y,l.z])

func _sample_pair(tag:String,phase:String,waiting:bool)->void:
	var p0:Node3D=d.stage.props.cached.get("mp_pair0")
	var p1:Node3D=d.stage.props.cached.get("mp_pair1")
	if not is_instance_valid(p0) or not is_instance_valid(p1):return
	var cam:Camera3D=g.camera
	var c0:Vector3=p0.global_position
	var c1:Vector3=p1.global_position
	if cam.is_position_behind(c0) or cam.is_position_behind(c1):
		check(false,"%s %s 拼照中心在相机后方"%[tag,phase])
		return
	var x0:float=cam.unproject_position(c0).x
	var x1:float=cam.unproject_position(c1).x
	check(x0<x1,"%s %s 拼照顺序：pair0 在屏左 pair1 在屏右（%.0f vs %.0f）"%[tag,phase,x0,x1])
	var dist:float=c0.distance_to(c1)
	if waiting:
		var sep:float=p0.to_global(Vector3(CARD_W*.5,0.,0.)).distance_to(p1.to_global(Vector3(-CARD_W*.5,0.,0.)))
		check(absf(dist-(CARD_W+.134))<=SEP_TOL,"%s %s 等待中心距≈.434（实际=%.4f）"%[tag,phase,dist])
		check(absf(sep-.134)<=SEP_TOL,"%s %s 等待内边距≈.134（实际=%.4f）"%[tag,phase,sep])
		print("SEAM %s %s 等待 中心距=%.4f 内边距=%.4f"%[tag,phase,dist,sep])
	else:
		var dot:float=absf(p0.global_transform.basis.z.normalized().dot(p1.global_transform.basis.z.normalized()))
		check(absf(dist-CARD_W)<=SEAM_MAX,"%s %s 拼合中心距≈CARD_W（实际=%.4f）"%[tag,phase,dist])
		check(dot>=.999,"%s %s 拼合两面共面（|dot|=%.4f）"%[tag,phase,dot])
		for y in [-1.,1.]:
			var cl:Vector3=p0.to_global(Vector3(CARD_W*.5,y*CARD_H*.5,0.))
			var cr:Vector3=p1.to_global(Vector3(-CARD_W*.5,y*CARD_H*.5,0.))
			check(cl.distance_to(cr)<=SEAM_MAX,"%s %s 拼合内边角错位 y=%s（%.4f>%.3f）"%[tag,phase,"上" if y<0 else "下",cl.distance_to(cr),SEAM_MAX])
		print("SEAM %s %s 拼合 中心距=%.4f 共面=%.4f"%[tag,phase,dist,dot])

func _sample_paws(tag:String,phase:String,specs:Array)->void:
	var cam:Camera3D=g.camera
	for sp in specs:
		var i:int=sp[0]
		var side:int=sp[1]
		var judged:bool=sp[5]
		var n:Node3D=d.stage.props.cached.get(sp[3])
		if not is_instance_valid(n) or not n.visible:
			check(false,"%s %s %s 爪目标卡 %s 缺失"%[tag,phase,Cast.HEROES[i],sp[3]])
			continue
		var target:Vector3=n.to_global(sp[4])
		var paw:Node3D=_paw(i,side)
		var dist:float=paw.global_position.distance_to(target)
		var odist:float=_paw(i,-side).global_position.distance_to(target)
		var l:Vector3=n.global_transform.affine_inverse()*paw.global_position
		var gap:=Vector2(maxf(absf(l.x)-CARD_W*.5,0.),maxf(absf(l.y)-CARD_H*.5,0.))
		var touch:=sqrt(gap.length_squared()+l.z*l.z)
		var mi:Vector3=_head_node(i).global_position
		var mo:Vector3=_head_node(int(sp[2])).global_position
		if not cam.is_position_behind(mi) and not cam.is_position_behind(mo):
			var left:=cam.unproject_position(mi).x<cam.unproject_position(mo).x
			check(left==(side<0),"%s %s %s 屏侧与爪对应（屏左=%s 用%s爪）"%[tag,phase,Cast.HEROES[i],left,"-1" if side<0 else "+1"])
		if judged:
			check(dist<=PAW_MAX,"%s %s %s%s 够到卡边（距=%.3f>=%.3f）"%[tag,phase,Cast.HEROES[i],"左爪" if side<0 else "右爪",dist,PAW_MAX])
			check(odist>dist+.05,"%s %s %s 分工爪更近（另一只距=%.3f）"%[tag,phase,Cast.HEROES[i],odist])
		print("PAW %s %s %s %s 距边点=%.4f 贴卡面=%.4f 另爪=%.4f 判定=%s"%[tag,phase,Cast.HEROES[i],"-1" if side<0 else "+1",dist,touch,odist,"是" if judged else "记录"])

func _sample_faces(tag:String,phase:String,specs:Array)->void:
	for f in specs:
		var i:int=f[0]
		var m:Node3D=g.art.models[i]
		var head:=_head_node(i)
		var hp:Vector3=head.global_position
		var photo:=Vector3.ZERO
		var has:=false
		for k in f[2]:
			var n:Node3D=d.stage.props.cached.get(k)
			if is_instance_valid(n) and n.visible:
				photo+=n.global_position
				has=true
		if has:photo/=float((f[2] as Array).size())
		var op:Vector3=_head_node(int(f[1])).global_position
		var bf:=Vector2(m.global_transform.basis.z.x,m.global_transform.basis.z.z)
		var hf:=Vector2(head.global_transform.basis.z.x,head.global_transform.basis.z.z)
		var to_o:=Vector2(op.x-hp.x,op.z-hp.z)
		var to_p:=Vector2(photo.x-hp.x,photo.z-hp.z) if has else Vector2.ZERO
		var bd:=-2.
		var hd:=-2.
		var pd:=-2.
		if to_o.length_squared()>1e-8 and bf.length_squared()>1e-8:
			bd=bf.normalized().dot(to_o.normalized())
		if to_o.length_squared()>1e-8 and hf.length_squared()>1e-8:
			hd=hf.normalized().dot(to_o.normalized())
		if to_p.length_squared()>1e-8 and hf.length_squared()>1e-8:
			pd=hf.normalized().dot(to_p.normalized())
		check(maxf(hd,pd)>=FACE_DOT,"%s %s %s 头朝递接人或相片（伙伴dot=%.3f 相片dot=%.3f<%.2f）"%[tag,phase,Cast.HEROES[i],hd,pd,FACE_DOT])
		print("FACE %s %s %s 身体伙伴dot=%.3f 头伙伴dot=%.3f 头相片dot=%.3f"%[tag,phase,Cast.HEROES[i],bd,hd,pd])

func _run_stockings()->void:
	_jump("stockings",10)
	# 终态 let_go=1：Nobi 按边判到边；Banban 属松手，距离只记录。
	var cards:=[["mp_card0",true,0]]
	var paws:=[[0,-1,3,"mp_card0",Vector3(.14,-.048,.014),true],[3,1,0,"mp_card0",Vector3(-.134,.012,-.009),false]]
	var hold_paws:=[[0,-1,3,"mp_card0",Vector3(.14,-.048,.014),true],[3,1,0,"mp_card0",Vector3(-.134,.012,-.009),true]]
	var faces:=[[0,3,["mp_card0"]],[3,0,["mp_card0"]]]
	_state("stockings:10","终态","",true,[0,3])
	_sample_cards("stockings:10","终态",cards)
	_sample_paws("stockings:10","终态",paws)
	_sample_faces("stockings:10","终态",faces)
	if not low:
		paint(0.)
		_state("stockings:10","按住初态","",true,[0,3])
		_sample_cards("stockings:10","按住初态",cards)
		_sample_paws("stockings:10","按住初态",hold_paws)
		_sample_faces("stockings:10","按住初态",faces)

func _run_prints()->void:
	_jump("prints",0)
	_state("prints:0","等待","print",false,[0,1])
	_sample_cards("prints:0","等待",[["mp_card0",true,-1]])
	_sample_paws("prints:0","等待",[[0,-1,1,"mp_card0",Vector3(.136,-.056,-.014),true]])
	_sample_faces("prints:0","等待",[[0,1,["mp_card0"]],[1,0,["mp_card0"]]])
	d.choose()
	if not low:
		paint(.4)
		_state("prints:0","翻面中","",true,[0,1])
		_cards_visible("prints:0","翻面中",["mp_card0"])
	paint()
	_state("prints:0","完成","",true,[0,1])
	_sample_cards("prints:0","完成",[["mp_card0",true,1]])
	_sample_paws("prints:0","完成",[[0,-1,1,"mp_card0",Vector3(-.136,-.056,-.014),true]])
	_sample_faces("prints:0","完成",[[0,1,["mp_card0"]],[1,0,["mp_card0"]]])
	_advance(1)
	_advance(2)
	_advance(3)
	var pair_cards:=[["mp_pair0",true,1],["mp_pair1",true,1]]
	var pair_paws:=[[0,-1,1,"mp_pair0",Vector3(-.126,-.063,-.023),true],[1,1,0,"mp_pair1",Vector3(.126,-.063,-.023),true]]
	var pair_faces:=[[0,1,["mp_pair0","mp_pair1"]],[1,0,["mp_pair0","mp_pair1"]]]
	_state("prints:3","等待","match",false,[0,1])
	_sample_cards("prints:3","等待",pair_cards)
	_sample_pair("prints:3","等待",true)
	_sample_paws("prints:3","等待",pair_paws)
	_sample_faces("prints:3","等待",pair_faces)
	d.choose()
	if not low:
		paint(.4)
		_state("prints:3","拼合中","",true,[0,1])
		_cards_visible("prints:3","拼合中",["mp_pair0","mp_pair1"])
	paint()
	_state("prints:3","拼合","",true,[0,1])
	_sample_cards("prints:3","拼合",pair_cards)
	_sample_pair("prints:3","拼合",false)
	_sample_paws("prints:3","拼合",pair_paws)
	_sample_faces("prints:3","拼合",pair_faces)
	for ln in [4,5]:
		_advance(ln)
		var tag:="prints:%d"%ln
		_state(tag,"拼合","",true,[0,1])
		_sample_cards(tag,"拼合",pair_cards)
		_sample_pair(tag,"拼合",false)
		_sample_paws(tag,"拼合",pair_paws)
		_sample_faces(tag,"拼合",pair_faces)
	for ln in [6,7]:
		_advance(ln)
		var tag:="prints:%d"%ln
		_state(tag,"对白","",true,[3,2])
		_sample_cards(tag,"对白",[["mp_card2",true,1]])
		_sample_paws(tag,"对白",[[3,-1,2,"mp_card2",Vector3(-.134,-.043,-.018),true],[2,1,3,"mp_card2",Vector3(.129,-.057,-.014),true]])
		_sample_faces(tag,"对白",[[3,2,["mp_card2"]],[2,3,["mp_card2"]]])
	for ln in [8,9,10]:
		_advance(ln)
		var tag:="prints:%d"%ln
		var off4:=Vector3(-.133,-.049,-.015) if ln<10 else Vector3(-.133,.004,-.015)
		_state(tag,"对白","",true,[4,3])
		_sample_cards(tag,"对白",[["mp_card3",true,1]])
		_sample_paws(tag,"对白",[[4,-1,3,"mp_card3",off4,true],[3,1,4,"mp_card3",Vector3(.124,-.055,-.015),true]])
		_sample_faces(tag,"对白",[[4,3,["mp_card3"]],[3,4,["mp_card3"]]])
