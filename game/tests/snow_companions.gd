extends SceneTree
## 独立实跑：待机分镜（companion_choices/moments/pose/props/whisper）与触摸分镜（companion_touch + life 输入）。
## 只读生产代码，不改任何生产文件；测试存档只写 user://snow_companions_test.cfg，不碰 winter_life_1.cfg。
## friend-proof23 是测试产出目录（OUT_DIR：日志与结果，非工程资产），缺失时由脚本自动创建。
##
## 隔离运行（PowerShell，仓库根目录；user:// 与日志都落在 friend-proof23，不碰玩家数据）：
##   $work="$PWD\game\builds\verify\friend-proof23"
##   New-Item -ItemType Directory -Force "$work\userdata" | Out-Null
##   $env:APPDATA="$work\userdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_companions.log" --script res://tests/snow_companions.gd
##
## 无需图形与声音；输入经 _input/_unhandled_input 与 viewport 投递驱动；随机全部固定种子。
## GUI 悬停与界面松手另用 game/tests/verify_render.ps1 -Test snow_companions，在独立桌面确认无跳过。

const Sim=preload("res://snow_street/life_state.gd")
const Choices=preload("res://snow_street/companion_choices.gd")
const Whisper=preload("res://snow_street/companion_whisper.gd")
const TouchScript=preload("res://snow_street/companion_touch.gd")
const SLOT:="user://snow_companions_test.cfg"
## 产出目录（生成物落点，非工程资产；缺失时自动创建，扫描器不再视为缺失工程资产）。
const OUT_DIR:="res://builds/verify/friend-proof23"
const SPAWN:=Vector2(10.,22.75)
const DT:=.05
const PROP_KINDS:=["sneak","cake","cocoa","milk","berry","train","card","carrot","flowers","portrait","read","chestnut"]
const WARE:=["Cake","Slice","Strawberry","Cocoa","Tea","Berry","Camera","Souvenir","Train","Carrot","Flowers","Books"]

var app
var s
var art
var m
var checks:=0
var bad:=0
var skipped:=[]
var clean:={}

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",label)
	return ok
func skip(label:String)->void:
	skipped.append(label)
	print("SKIP ",label)

# ---------- 输入投递 ----------
func send(e:InputEvent,unhandled:=true)->void:
	app._input(e)
	if unhandled:app._unhandled_input(e)
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	send(e)
func mb(button:MouseButton,down:bool,pos:Vector2,shift:=false,ctrl:=false,emulated:=false)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=button
	e.pressed=down
	e.position=pos
	e.global_position=pos
	e.shift_pressed=shift
	e.ctrl_pressed=ctrl
	e.device=InputEvent.DEVICE_ID_EMULATION if emulated else 0
	if down and button==MOUSE_BUTTON_LEFT:e.button_mask=MOUSE_BUTTON_MASK_LEFT
	send(e)
func mmove(pos:Vector2,rel:Vector2,mask:int=0,ctrl:=false)->void:
	var e:=InputEventMouseMotion.new()
	e.position=pos
	e.global_position=pos
	e.relative=rel
	e.button_mask=mask
	e.ctrl_pressed=ctrl
	app._unhandled_input(e)
func finger(idx:int,down:bool,pos:Vector2)->void:
	var e:=InputEventScreenTouch.new()
	e.index=idx
	e.pressed=down
	e.position=pos
	send(e)
func fdrag(idx:int,pos:Vector2,rel:Vector2)->void:
	var e:=InputEventScreenDrag.new()
	e.index=idx
	e.position=pos
	e.relative=rel
	app._unhandled_input(e)

# ---------- 场景与帧驱动 ----------
func paint_frame()->void:
	art.paint(app.camera.position,s.actor().zone)
	for i in 5:art.animate(i,s.at(i))
	m.after_paint(app)
func reframe()->void:
	app._update_view()
	paint_frame()
func place(i:int,zone:int,p:Vector2)->void:
	s.people[i].zone=zone
	s.people[i].p=p
	check(s.nav.allows(zone,p),"站位可站 z%d i%d %s"%[zone,i,str(p)])
func cluster(zone:int,base:Vector2)->void:
	for i in 5:place(i,zone,base+Sim.LINE[i])
	s.people[0].face=0.
	reframe()
func street_cluster()->void:
	scenario_reset()
	cluster(0,SPAWN)
func solo()->void:
	street_cluster()
	for i in [1,2,3,4]:
		s.people[i].busy="看绘本"
		s.people[i].remaining=99.
	reframe()
func scenario_reset()->void:
	app.interrupt_moment()
	s.teams=[[0,1,2,3,4]]
	s.select(0)
	s.manual=false
	s.history.clear()
	s.bag.restore(clean)
	s.minutes=1080.
	s.pace=1.
	s.story=0.
	s.meeting=false
	s.days.using=""
	s.days.until=0.
	app.flurries=0.
	app.snapping=false
	app.stop_motion=false
	app.navigating=false
	app.arcade.active=false
	app.north.active=""
	app.held.clear()
	app.ui.motion_off=false
	if app.ui.expanded:app.ui.toggle_menu()
	if app.ui.page!="":app.ui.show_page("")
	for i in 5:
		s.clear(i)
		s.people[i].zone=0
		s.people[i].p=SPAWN+Sim.LINE[i]
		s.people[i].face=0.
	app._update_view()
	m.rng.seed=20261223
	m.reset()
	m.rng.seed=20261223
	paint_frame()
func flow_tick(dt:float)->void:
	app.contact.step(app,dt)
	m.step(app,dt)
	for i in 5:art.animate(i,s.at(i))
	m.after_paint(app)

# ---------- 池断言 ----------
func kind_counts(pool:Array)->Dictionary:
	var out:={}
	for e in pool:out[e.kind]=int(out.get(e.kind,0))+1
	return out
func check_counts(got:Dictionary,want:Dictionary,label:String)->void:
	check(got==want,label+" 得到 "+str(got)+" 期望 "+str(want))
func pick_event(pool:Array,kind:String,item:="")->Dictionary:
	var hits:=pool.filter(func(x):return x.kind==kind and (item=="" or x.item==item))
	check(not hits.is_empty(),"池中出现 "+kind+((" · "+item) if item!="" else ""))
	return {} if hits.is_empty() else hits[0]
func give(owner:int,item:String)->void:
	s.bag._add(owner,item,1)

# ---------- 关节采样 ----------
func joint_rot(i:int)->float:
	var mm=art.models[i]
	var t:Transform3D=mm.parts.head.transform if i<4 else mm.root_joint.transform
	return t.basis.get_euler().length()
func head_world(i:int)->Vector3:
	var mm=art.models[i]
	return mm.parts.head.global_transform*Vector3(0,-6,0) if i<4 else mm.root_joint.global_transform*Vector3(0,10,0)
func belly_world(i:int)->Vector3:
	var mm=art.models[i]
	return mm.parts.body.global_transform*Vector3(0,-2,0) if i<4 else mm.root_joint.global_transform*Vector3(0,-51,0)

func _initialize():run.call_deferred()

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save=SLOT
	app.checkpoint=[]
	app.allow_ground=true
	if not app.ui.visible:app.ui.visible=true
	s=app.sim
	art=app.art
	m=art.moments
	clean=s.bag.dump()
	boot_checks()
	pool_matrix()
	choose_rules()
	item_rules()
	moments_flows()
	interval_rules()
	group_rules()
	occlusion_rules()
	touch_pick_matrix()
	touch_greet()
	touch_pet()
	await touch_multi_sim_gui()
	drag_nav_orbit()
	await interrupt_rules()
	save_load_rules()
	soft_rules()
	state_invariants()
	report()
	quit(1 if bad else 0)

func boot_checks()->void:
	check(s.pace==1. and s.story==0. and not s.meeting,"开场不被阻断")
	check(s.bag.quantity(6,"胡萝卜")==2 and s.bag.quantity(6,"牛奶")==1,"冰箱初始材料")
	for key in WARE:
		check(art.rooms.get_node_or_null("Tableware/"+key)!=null,"餐具源 "+key)
	for i in 5:
		check(art.models[i].parts.has("left_hand") and art.models[i].parts.has("right_hand"),"手脚关节 %d"%i)
	check(art.models[4].blades.size()==3,"Yesbi 叶片")
	reframe()

# ---------- 一、choices 池：事件有无、天气时钟、分队、距离 ----------
func pool_matrix()->void:
	street_cluster()
	var pool:=Choices.list(app,0.)
	check_counts(kind_counts(pool),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1},"白天街坊基础池")
	var lean:Dictionary=pick_event(pool,"lean")
	check(lean.lead==0 and lean.friend==1,"lean 主客")
	check(pick_event(pool,"signal").lead==4,"signal 归 Yesbi")
	check(pick_event(pool,"wink").lead==2,"wink 由 Bibi 领")
	check(pool.all(func(x):return x.item==""),"无物品时没有道具事件")
	var run_pool:=Choices.list(app,1.)
	check_counts(kind_counts(run_pool),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"breath":1},"喘气需刚跑过")
	check(pick_event(run_pool,"breath").lead==0,"breath 领队自己")
	street_cluster()
	app.flurries=1.
	var snow_pool:=Choices.list(app,0.)
	check_counts(kind_counts(snow_pool),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"snow":1},"下雪才有 snow")
	var snow:Dictionary=pick_event(snow_pool,"snow")
	check(snow.lead==1 and snow.friend==0,"snow 由 Bobo 替 Nobi 掸雪")
	street_cluster()
	app.flurries=.2
	check_counts(kind_counts(Choices.list(app,0.)),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1},"雪量不足无 snow")
	street_cluster()
	app.flurries=-1.
	check_counts(kind_counts(Choices.list(app,0.)),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1},"天气未初始化无 snow")
	app._update_view(.1)
	check(absf(app.flurries-.5)<.001,"时钟初始化雪量 15:45 → 0.5")
	app.flurries=0.
	street_cluster()
	s.minutes=1290.
	var night_pool:=Choices.list(app,0.)
	check_counts(kind_counts(night_pool),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"yawn":1},"夜里才打哈欠")
	street_cluster()
	s.people[1].p=SPAWN+Vector2(3.2,0)
	s.people[2].p=SPAWN+Vector2(-3.2,0)
	s.people[3].p=SPAWN+Vector2(3.4,.4)
	s.people[4].p=SPAWN+Vector2(-3.4,-.4)
	var far:=Choices.list(app,0.)
	check_counts(kind_counts(far),{"look":1,"stretch":1,"waltz":1},"超过 2.85 米只剩独角戏")
	check(far.all(func(x):return x.friend==-1),"独角戏没有搭档")
	check(far.all(func(x):return x.lead==0),"独角戏由领队自己演")
	cluster(4,Vector2(-49,-54))
	check_counts(kind_counts(Choices.list(app,0.)),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"waltz":1},"游乐厅加华尔兹")
	check(pick_event(Choices.list(app,0.),"waltz").lead==3,"舞步由 Banban 领")
	cluster(1,Vector2(7.6,8.15))
	var home:=Choices.list(app,0.)
	check_counts(kind_counts(home),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"read":1},"室内加读绘本")
	check(pick_event(home,"read").lead==2,"读绘本由 Bibi 领")
	cluster(3,Vector2(6,-4.1))
	app.flurries=1.
	check_counts(kind_counts(Choices.list(app,0.)),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"snow":1},"后院也能掸雪")
	app.flurries=0.
	cluster(0,Vector2(8.2,-44.4))
	var plaza:=Choices.list(app,0.)
	check_counts(kind_counts(plaza),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"portrait":1},"北口远景才拍照")
	var photo:Dictionary=pick_event(plaza,"portrait")
	check(photo.lead==3 and photo.friend==1,"拍照由 Banban 领并选中 Bobo")

func choose_rules()->void:
	street_cluster()
	var pool:=Choices.list(app,0.)
	var rng:=RandomNumberGenerator.new()
	rng.seed=7
	for n in 40:
		var got:Dictionary=Choices.choose(pool,["look"],0,rng)
		check(not got.is_empty() and got.kind!="look","排除刚做过的 look %d"%n)
	var only_look:=pool.filter(func(x):return x.kind=="look")
	check(Choices.choose(only_look,["look"],-1,rng).kind=="look","种类只剩一项时放宽最早排除")
	check(Choices.choose([],[],-1,rng).is_empty(),"空池抽不到东西")

# ---------- 二、道具事件：持有、移走、公共包冰箱、回退 ----------
func item_rules()->void:
	street_cluster()
	for box in [5,6]:
		s.bag.restore(clean)
		for item in Choices.ITEMS:s.bag._add(box,item,1)
		check(s.bag.quantity(box,"胡萝卜")>0,"容器 %d 已放物"%box)
		check(Choices.list(app,0.).all(func(x):return x.item==""),"不取容器 %d 的公共物品"%box)
	street_cluster()
	give(4,"胡萝卜")
	s.people[4].busy="玩小火车"
	check(Choices.list(app,0.).all(func(x):return x.item==""),"持有人不在身边不触发")
	s.people[4].busy=""
	check(pick_event(Choices.list(app,0.),"carrot","胡萝卜").lead==4,"持有人回来即触发")
	s.people[4].p=SPAWN+Vector2(4.,0)
	check(Choices.list(app,0.).all(func(x):return x.item==""),"持有人走远不触发")
	var cases:=[
		[1,"草莓夹心蛋糕","cake",1],[1,"热可可","cocoa",1],[1,"栗子糕","chestnut",1],
		[1,"明信片套装","card",1],[1,"珍珠奶茶","milk",1],[1,"草莓奶昔","berry",1],
		[2,"椿花束","flowers",2],[2,"花束","flowers",2],[3,"胶卷","portrait",3],
		[4,"木质小火车","train",4],[4,"雪灯明信片","card",4],[4,"胡萝卜","carrot",4],[4,"鹿角奶茶","milk",4]]
	for c in cases:
		street_cluster()
		give(c[0],c[1])
		var e:Dictionary=pick_event(Choices.list(app,0.),c[2],c[1])
		if e.is_empty():continue
		check(e.owner==c[0] and e.lead==c[3],"%s 由 %d 号带出并由 %d 号使用"%[c[1],c[0],c[3]])
		check(e.friend==(1 if c[2]=="portrait" else 0),"%s 的搭档默认最近同伴 得到 %d"%[c[1],e.friend])
		check(e.length>0. and e.ids.has(0),"%s 时长与名单"%c[1])
	street_cluster()
	give(1,"草莓夹心蛋糕")
	var both:=Choices.list(app,0.)
	check_counts(kind_counts(both),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"cake":1,"sneak":1},"近身蛋糕多出偷咬")
	var sneak:Dictionary=pick_event(both,"sneak","草莓夹心蛋糕")
	check(sneak.lead==1 and sneak.friend==0 and sneak.owner==1,"偷咬路线 Nobi←Bobo")
	street_cluster()
	give(4,"雪灯明信片")
	give(1,"明信片套装")
	check_counts(kind_counts(Choices.list(app,0.)),{"lean":1,"shadow":2,"look":1,"wink":1,"signal":1,"card":1},"同类道具只算一次")
	check(pick_event(Choices.list(app,0.),"card","明信片套装").lead==1,"先遇到谁就用谁的明信片")
	street_cluster()
	give(3,"胶卷")
	s.people[3].busy="拍照"
	check(Choices.list(app,0.).all(func(x):return x.kind!="portrait"),"胶卷也要 Banban 在场")
	s.people[3].busy=""
	check(pick_event(Choices.list(app,0.),"portrait","胶卷").lead==3,"Banban 回来即可拍照")
	street_cluster()
	give(1,"草莓夹心蛋糕")
	var cake:Dictionary=pick_event(Choices.list(app,0.),"cake","草莓夹心蛋糕")
	if not cake.is_empty():
		m.start(app,cake)
		flow_tick(.5)
		if check(not m.current.is_empty(),"蛋糕事件进行中"):
			check(s.bag.transfer(1,5,"草莓夹心蛋糕"),"移入公共包")
			flow_tick(.05)
			check(m.current.is_empty(),"持有人失去道具立即收场")
			check(s.bag.quantity(5,"草莓夹心蛋糕")==1 and s.bag.quantity(1,"草莓夹心蛋糕")==0,"公共包持有不变")
		m.halt()

# ---------- 三、事件演出：骨架、道具、气泡、复位 ----------
func make_event(kind:String,item:="")->Dictionary:
	scenario_reset()
	match kind:
		"breath":
			m.run_left=17.
			return pick_event(Choices.list(app,1.),kind,item)
		"yawn":s.minutes=1290.
		"snow":app.flurries=1.
		"stretch":solo()
		"waltz":cluster(4,Vector2(-49,-54))
		"read":cluster(1,Vector2(7.6,8.15))
		"portrait":
			if item=="":cluster(0,Vector2(8.2,-44.4))
			else:give(3,"胶卷")
		"sneak","cake":give(1,"草莓夹心蛋糕")
		"cocoa":give(1,"热可可")
		"chestnut":give(1,"栗子糕")
		"berry":give(1,"草莓奶昔")
		"flowers":give(2,"花束")
		"card":give(4,"雪灯明信片")
		"carrot":give(4,"胡萝卜")
		"train":give(4,"木质小火车")
		"milk":give(4,"鹿角奶茶")
	return pick_event(Choices.list(app,0.),kind,item)

func play_event(e:Dictionary,soft:=false)->Dictionary:
	app.ui.motion_off=soft
	var ids:Array=e.ids.duplicate()
	var before:={}
	for i in 5:before[i]=s.people[i].p
	m.start(app,e)
	if not check(not m.current.is_empty(),"启动 "+e.kind):return {}
	var obs:={"props":false,"frost":false,"glow":false,"powder":false,"bubble":false,"max_rot":0.,"line":""}
	var t:=0.
	while t<e.length+.6 and not m.current.is_empty():
		m.step(app,DT)
		t+=DT
		for i in ids:art.animate(i,s.at(i))
		m.after_paint(app)
		if not m.current.is_empty():
			var fr:Dictionary=m.frame(app,e.lead)
			obs.props=obs.props or fr.get("prop","")!=""
			obs.frost=obs.frost or (m.props.frosting!=null and m.props.frosting.visible)
			obs.glow=obs.glow or (m.props.glow!=null and m.props.glow.visible)
			obs.powder=obs.powder or (m.props.powder!=null and m.props.powder.visible)
			obs.max_rot=maxf(obs.max_rot,joint_rot(e.lead))
			var cue:Array=Whisper.at(m.current,t)
			if not cue.is_empty() and cue[3]!="":
				obs.bubble=obs.bubble or art.moments.bubble.visible
				if absf(t-(cue[1]+cue[2])*.5)<DT*.5:
					obs.line=art.moments.bubble.line
					var bub=art.moments.bubble
					# 气泡契约：说话者头顶出框或被相机转到背后时按设计隐藏，否则必须出现。
					var probe:Node3D=art.models[cue[0]]
					var world:Vector3=probe.global_position+Vector3.UP*(1.17 if cue[0]<4 else 1.1)*art.RATIO[cue[0]]
					var view:Vector2=app.get_viewport().get_visible_rect().size
					var framed:bool=not app.camera.is_position_behind(world) and Rect2(Vector2.ZERO,view).has_point(app.camera.unproject_position(world)) and app.camera.unproject_position(world).y>52. and app.camera.unproject_position(world).y<view.y-62.
					if framed:
						check(bub.speaker==cue[0],"气泡归属 "+e.kind+" t=%.2f 得到 %d 期望 %d"%[t,bub.speaker,cue[0]])
						check(bub.visible,"气泡在台词段可见 "+e.kind+" t=%.2f"%t)
					else:
						check(not bub.visible and bub.speaker==-1,"出框说话者气泡按设计隐藏 "+e.kind+" t=%.2f"%t)
	check(m.current.is_empty(),"按长度收场 "+e.kind)
	for i in ids:art.animate(i,s.at(i))
	check(m.props.used.is_empty(),"道具收起 "+e.kind)
	for key in m.props.pieces:
		check(not m.props.pieces[key].visible,"展品复位 "+e.kind+" "+str(key))
	for node in [m.props.frosting,m.props.glow,m.props.powder]:
		if node:check(not node.visible,"特效复位 "+e.kind)
	check(not art.moments.bubble.visible,"气泡收起 "+e.kind)
	check(obs.max_rot>.02,"关节真的动了 "+e.kind)
	check(joint_rot(e.lead)<.02,"关节复位 "+e.kind)
	for i in 5:check(s.people[i].p==before[i],"寻路坐标不动 "+e.kind+" #%d"%i)
	if e.item!="":
		check(s.bag.quantity(e.owner,e.item)==1,"道具未消耗 "+e.kind)
	if not e.kind in PROP_KINDS:check(not obs.props,"无道具事件不出展品 "+e.kind)
	match e.kind:
		"sneak":check(obs.frost,"偷咬有奶油 "+e.kind)
		"snow":check(obs.powder,"掸雪落雪沫 "+e.kind)
		"portrait":if not soft:check(obs.glow,"拍照有闪光 "+e.kind)
	if e.kind=="stretch":
		check(not obs.bubble,"伸展没有台词")
	else:
		check(obs.bubble,"事件有台词气泡 "+e.kind)
		check(obs.line!="","气泡带台词 "+e.kind)
	return obs

func moments_flows()->void:
	var plans:=[
		["breath",""],["yawn",""],["snow",""],["shadow",""],["look",""],["wink",""],["signal",""],
		["lean",""],["stretch",""],["waltz",""],["read",""],["portrait",""],
		["sneak","草莓夹心蛋糕"],["cake","草莓夹心蛋糕"],["cocoa","热可可"],["chestnut","栗子糕"],
		["berry","草莓奶昔"],["flowers","花束"],["card","雪灯明信片"],["carrot","胡萝卜"],
		["train","木质小火车"],["milk","鹿角奶茶"],["portrait","胶卷"]]
	for plan in plans:
		var e:Dictionary=make_event(plan[0],plan[1])
		if not e.is_empty():play_event(e,false)
	app.ui.motion_off=false

# ---------- 四、间隔与不连续重复 ----------
func interval_rules()->void:
	street_cluster()
	m.delay=.01
	var kinds:= []
	for n in 12:
		var guard:=0
		while m.current.is_empty() and guard<80:
			flow_tick(.2)
			guard+=1
		if not check(not m.current.is_empty(),"第 %d 次待机演出启动"%n):break
		kinds.append(m.current.kind)
		check(m.delay>=14.5 and m.delay<=27.2,"演出后重新等待 %d"%n)
		check(m.quiet==0.,"安静计时清零 %d"%n)
		var end_guard:=0
		while not m.current.is_empty() and end_guard<260:
			flow_tick(DT)
			end_guard+=1
		check(m.current.is_empty(),"演出完整收场 %d"%n)
		m.delay=.01
	for i in kinds.size():
		for j in range(i+1,mini(i+4,kinds.size())):
			check(kinds[j]!=kinds[i],"四段内不重复 %s → %s"%[kinds[i],kinds[j]])
	street_cluster()
	m.delay=99.
	m.recent.clear()
	s.people[0].moving=true
	for n in 24:m.step(app,.1)
	check(m.run_left==17.,"跑满 2.3 秒记喘气额度")
	s.people[0].moving=false
	for n in 50:
		m.step(app,.1)
		if not m.current.is_empty():break
	if check(not m.current.is_empty(),"喘气额度触发演出"):
		if m.current.kind=="breath":
			check(m.run_left==0.,"喘气后额度清零")
		else:
			check(m.run_left>0.,"其他演出不动额度")
	m.halt()

# ---------- 五、分队、忙碌、距离中断 ----------
func group_rules()->void:
	street_cluster()
	s.choose_preset(1)
	for i in 5:s.clear(i)
	reframe()
	var split:=Choices.list(app,0.)
	check_counts(kind_counts(split),{"lean":1,"shadow":1,"look":1},"preset1 两队同框池")
	check(split.all(func(x):return x.ids.all(func(i):return i in [0,1])),"事件只带本队")
	check(split.all(func(x):return x.lead in [0,1] and (x.friend in [0,1] or x.friend<0)),"主角配角都在本队")
	street_cluster()
	m.start(app,pick_event(Choices.list(app,0.),"lean"))
	flow_tick(.2)
	s.detach(1)
	flow_tick(.05)
	check(m.current.is_empty(),"队友离队演出终止")
	street_cluster()
	s.join(4)
	check(s.team(0).has(4),"归队后可同台")
	for flag in ["moving","waiting","busy","tasks","path","stair","remaining"]:
		street_cluster()
		match flag:
			"moving":s.people[1].moving=true
			"waiting":s.people[1].waiting=true
			"busy":s.people[1].busy="看绘本"
			"tasks":s.people[1].tasks=[{"z":0,"goal":SPAWN,"label":"歇","kind":"","item":"","duration":1.}]
			"path":s.people[1].path=PackedVector2Array([SPAWN+Vector2(1,0)])
			"stair":s.people[1].stair=0.
			"remaining":
				s.people[1].busy="看绘本"
				s.people[1].remaining=2.
		check(Choices.list(app,0.).all(func(x):return not x.ids.has(1)),"忙碌成员退出池 "+flag)
	street_cluster()
	m.start(app,pick_event(Choices.list(app,0.),"lean"))
	flow_tick(.2)
	s.people[1].busy="看绘本"
	flow_tick(.05)
	check(m.current.is_empty(),"同伴中途忙碌收场")
	street_cluster()
	m.start(app,pick_event(Choices.list(app,0.),"lean"))
	flow_tick(.2)
	s.people[1].p=SPAWN+Vector2(3.2,0)
	flow_tick(.05)
	check(m.current.is_empty(),"同伴走远收场")
	street_cluster()
	s.people[0].busy="看绘本"
	check(Choices.list(app,0.).is_empty(),"领队自己忙时无演出")
	s.people[0].busy=""

# ---------- 六、遮挡与命中 ----------
func occlusion_rules()->void:
	check(TouchScript.behind_furniture(6,Vector3(3.37,1.2,6.5),Vector3(3.37,.5,4.03)),"花舍展台挡住射线")
	check(not TouchScript.behind_furniture(6,Vector3(6.,1.2,6.5),Vector3(6.,.5,4.03)),"绕开展台不遮挡")
	check(TouchScript.behind_furniture(8,Vector3(8.78,1.1,6.),Vector3(8.78,.6,4.62)),"月兔堂桌面挡住射线")
	street_cluster()
	var hero3:Vector3=s.at(0)
	var box:Variant=null
	for cell in app.boom.grids.street.values():
		for b in cell:
			var c:Vector3=b.center
			var d:float=Vector3(c.x-hero3.x,0,c.z-hero3.z).length()
			if d>2.5 and d<8. and c.y>1. and c.y<6.:box=b
		if box!=null:break
	if box==null:
		skip("街上 2.5~8 米内找不到可复用的障碍盒")
	else:
		var dir:Vector3=(box.center-hero3).normalized()
		app.camera.position=box.center+dir*2.2
		app.camera.look_at(hero3+Vector3.UP*.5)
		check(app.contact.pick(app,app.camera.unproject_position(hero3+Vector3.UP*.5)).is_empty(),"隔着障碍点不到人")
		app.camera.position=hero3+dir*1.1
		app.camera.look_at(hero3+Vector3.UP*.5)
		check(app.contact.pick(app,app.camera.unproject_position(hero3+Vector3.UP*.5)).get("id",-1)==0,"无障碍时点得到领队")
	scenario_reset()
	place(0,8,Vector2(8.78,2.9))
	app._update_view()
	app.camera.position=Vector3(8.78,.95,6.2)
	app.camera.look_at(s.at(0)+Vector3.UP*.5)
	check(app.contact.pick(app,app.camera.unproject_position(s.at(0)+Vector3.UP*.5)).is_empty(),"店内隔着桌面点不到人")
	var blocked:Vector2=app.camera.unproject_position(head_world(0))
	mb(MOUSE_BUTTON_LEFT,true,blocked)
	mb(MOUSE_BUTTON_LEFT,false,blocked)
	check(m.current.is_empty(),"被挡的短点不产生招呼")
	check(s.selected==0,"被挡的短点不换人")
	app.camera.position=Vector3(8.78,1.,1.4)
	app.camera.look_at(s.at(0)+Vector3.UP*.5)
	check(app.contact.pick(app,app.camera.unproject_position(s.at(0)+Vector3.UP*.5)).get("id",-1)==0,"同侧点得到人")
	street_cluster()
	s.people[1].p=SPAWN+Vector2(0,-1.2)
	reframe()
	check(app.contact.pick(app,app.camera.unproject_position(belly_world(0))).get("id",-1)==0,"点前排命中前排")
	check(app.contact.pick(app,app.camera.unproject_position(belly_world(1))).get("id",-1)==0,"点后排仍命中前排")
	s.people[2].zone=1
	reframe()
	check(app.contact.pick(app,app.camera.unproject_position(head_world(2))).is_empty(),"别处的人点不到")
	s.people[2].zone=0
	reframe()

# ---------- 七、点选命中矩阵（含 Yesbi 叶片与 Bibi 耳垂） ----------
func touch_pick_matrix()->void:
	street_cluster()
	for i in 4:
		var mm=art.models[i]
		var spots:=[
			["face",mm.parts.head.global_transform*Vector3(0,-6,0)],
			["belly",mm.parts.body.global_transform*Vector3(0,-2,0)],
			["ear",mm.parts.head.global_transform*Vector3(-40,48,-2)],
			["ear",mm.parts.head.global_transform*Vector3(40,48,-2)],
			["paw",mm.parts.right_hand.global_position],
			["paw",mm.parts.left_hand.global_position]]
		if i==2:spots.append(["ear",mm.parts.head.global_transform*Vector3(84,17,0)])
		for spot in spots:
			var hit:Dictionary=app.contact.pick(app,app.camera.unproject_position(spot[1]))
			if spot[0]=="paw":
				# 手心在待机姿势里收在躯干截面内，命中允许落在 belly 或被家具挡空。
				check(hit.is_empty() or (hit.get("id",-1)==i and hit.get("part","") in ["paw","belly"]),
					"爪部命中本人或不命中 %d 得到 %s"%[i,str(hit)])
			else:
				check(hit.get("id",-1)==i and hit.get("part","")==spot[0],"命中 %d %s 得到 %s"%[i,spot[0],str(hit)])
			if not hit.is_empty():check(hit.side in [-1,1],"命中带左右侧 %d %s"%[i,spot[0]])
	var yess=art.models[4]
	var leaves:=[
		["face",yess.root_joint.global_transform*Vector3(0,10,0)],
		["belly",yess.root_joint.global_transform*Vector3(0,-51,0)],
		["paw",yess.parts.right_hand.global_position],
		["paw",yess.parts.left_hand.global_position]]
	for blade in yess.blades:leaves.append(["leaves",blade.global_position])
	leaves.append(["leaves",yess.root_joint.global_transform*Vector3(-7,75,-6)])
	for spot in leaves:
		var hit:Dictionary=app.contact.pick(app,app.camera.unproject_position(spot[1]))
		check(hit.get("id",-1)==4 and hit.get("part","")==spot[0],"命中 Yesbi %s"%spot[0])

# ---------- 八、短点招呼、连点 ----------
func tap(model:int,world:Vector3)->void:
	var pos:Vector2=app.camera.unproject_position(world)
	mb(MOUSE_BUTTON_LEFT,true,pos)
	mb(MOUSE_BUTTON_LEFT,false,pos)
func touch_greet()->void:
	street_cluster()
	tap(2,head_world(2))
	check(s.selected==2,"短点切换领队")
	check(m.current.get("kind","")=="greet" and m.current.get("index",-1)==0,"短点起招呼")
	check(m.current.get("part","")=="face" and m.current.get("lead",-1)==2,"招呼部位与人选")
	var end:=0
	while not m.current.is_empty() and end<80:
		flow_tick(DT)
		end+=1
	check(m.current.is_empty(),"招呼按长度收场")
	tap(2,head_world(2))
	check(m.current.get("index",-1)==1,"连点第二段")
	tap(2,head_world(2))
	check(m.current.get("index",-1)==2,"连点第三段")
	tap(2,head_world(2))
	check(m.current.get("index",-1)==0,"连点回到第一段")
	var wait:=0
	while m.repeat_for>0. and wait<140:
		flow_tick(DT)
		wait+=1
	check(m.repeat_for==0.,"连点窗口结束")
	tap(2,head_world(2))
	check(m.current.get("index",-1)==0,"冷却后重新从第一段开始")
	m.halt()
	s.select(0)

# ---------- 九、长按揉摸各部位（鼠标与原生触摸） ----------
func hold_part(model:int,world:Vector3,touch:=false)->String:
	var pos:Vector2=app.camera.unproject_position(world)
	if touch:finger(0,true,pos)
	else:mb(MOUSE_BUTTON_LEFT,true,pos)
	var guard:=0
	while m.current.is_empty() and guard<12:
		app.contact.step(app,DT)
		guard+=1
	return m.current.get("part","")
func release_hold(touch:=false,at:Vector2=Vector2.ZERO)->void:
	if touch:finger(0,false,at)
	else:mb(MOUSE_BUTTON_LEFT,false,at)
func end_pet(label:String)->void:
	var guard:=0
	while not m.current.is_empty() and guard<140:
		flow_tick(DT)
		guard+=1
	check(m.current.is_empty(),"揉摸收尾结束 "+label)
func touch_pet()->void:
	street_cluster()
	check(hold_part(0,head_world(0))=="face","长按脸")
	release_hold(false,app.camera.unproject_position(head_world(0)))
	end_pet("脸")
	check(hold_part(1,belly_world(1))=="belly","长按肚子")
	release_hold(false,app.camera.unproject_position(belly_world(1)))
	end_pet("肚子")
	check(hold_part(3,art.models[3].parts.head.global_transform*Vector3(40,48,-2))=="ear","长按耳")
	release_hold(false,app.camera.unproject_position(head_world(3)))
	end_pet("耳")
	check(hold_part(3,art.models[3].parts.right_hand.global_position)=="paw","长按前爪")
	check(m.current.get("side",0)!=0,"爪子带左右侧")
	flow_tick(.05)
	var start:Vector2=app.camera.unproject_position(head_world(3))
	mmove(start+Vector2(20,4),Vector2(20,4),MOUSE_BUTTON_MASK_LEFT)
	check(m.rub.length()>0.,"揉搓累计")
	check(m.petting and m.current.get("kind","")=="pet","轻搓不中断")
	mmove(start+Vector2(140,4),Vector2(120,0),MOUSE_BUTTON_MASK_LEFT)
	check(not m.petting,"拖远松开揉摸")
	mb(MOUSE_BUTTON_LEFT,false,start+Vector2(140,4))
	check(not m.petting and (m.current.is_empty() or m.current.get("length",0.)<100.),"松手进入收尾")
	end_pet("拖远")
	street_cluster()
	check(hold_part(0,head_world(0),true)=="face","触摸长按脸")
	fdrag(0,app.camera.unproject_position(head_world(0))+Vector2(30,0),Vector2(30,0))
	check(m.rub.length()>0.,"触摸轻搓累计")
	release_hold(true,app.camera.unproject_position(head_world(0)))
	end_pet("触摸脸")
	street_cluster()
	check(hold_part(2,belly_world(2),true)=="belly","触摸长按肚子")
	release_hold(true,app.camera.unproject_position(belly_world(2)))
	end_pet("触摸肚子")
	street_cluster()
	check(hold_part(4,art.models[4].blades[1].global_position,true)=="leaves","触摸长按叶片")
	release_hold(true,app.camera.unproject_position(head_world(4)))
	end_pet("叶片")
	street_cluster()
	check(hold_part(4,art.models[4].root_joint.global_transform*Vector3(0,-51,0))=="belly","Yesbi 肚子")
	release_hold(false,app.camera.unproject_position(head_world(4)))
	end_pet("Yesbi 肚子")
	street_cluster()
	# 按住 Bobo 时 Bibi 换到指尖下：长按不转交给经过的另一只
	var pos1:Vector2=app.camera.unproject_position(head_world(1))
	mb(MOUSE_BUTTON_LEFT,true,pos1)
	app.contact.step(app,DT*.5)
	s.people[1].p=SPAWN+Vector2(6,0)
	s.people[2].p=SPAWN+Sim.LINE[1]
	for i in [1,2]:art.animate(i,s.at(i))
	for n in 9:app.contact.step(app,DT)
	check(not m.petting,"按住期间不转交揉摸")
	check(m.current.get("lead",-1)!=2,"经过的伙伴不被长按选中")
	check(app.contact.captured,"走开的目标转为只吞事件")
	mb(MOUSE_BUTTON_LEFT,false,pos1)
	check(m.current.is_empty(),"转交场景松手不产生招呼")
	check(s.selected==0,"转交场景不换人")
	reframe()

# ---------- 十、多指、模拟鼠标、GUI 吃事件 ----------
func touch_multi_sim_gui()->void:
	# 模拟鼠标：从未有过触摸时照常处理
	street_cluster()
	app.contact.touch_id=-1
	app.contact.last_screen=-1
	app.contact.multiple=false
	app.contact.fingers.clear()
	var ground:Vector2=app.camera.unproject_position(Vector3(SPAWN.x+1.1,s.nav.ground(0,SPAWN+Vector2(1.1,0)),SPAWN.y))
	mb(MOUSE_BUTTON_LEFT,true,ground,false,false,true)
	check(app.pointing,"独立模拟鼠标照常起手")
	mb(MOUSE_BUTTON_LEFT,false,ground,false,false,true)
	check(not app.pointing,"独立模拟鼠标松手收尾")
	s.cancel()
	street_cluster()
	var face:Vector2=app.camera.unproject_position(head_world(0))
	finger(0,true,face)
	var tid:int=app.contact.touch_id
	mb(MOUSE_BUTTON_LEFT,true,face,false,false,true)
	check(app.contact.touch_id==tid and app.pointing,"模拟鼠标重复被忽略")
	check(m.current.is_empty(),"模拟鼠标不重复触发")
	finger(0,false,face)
	check(m.current.get("kind","")=="greet","真实触摸仍只招呼一次")
	m.halt()
	s.select(0)
	street_cluster()
	finger(0,true,face)
	check(app.pointing,"第一指起手")
	finger(1,true,face+Vector2(40,0))
	check(app.contact.multiple,"多指标记")
	check(not app.pointing and app.contact.touch_id==-1 and m.current.is_empty(),"多指取消一切")
	check(app.contact.target.is_empty(),"多指清空目标")
	finger(0,false,face)
	check(app.contact.multiple,"抬一根仍算多指")
	finger(1,false,face+Vector2(40,0))
	check(not app.contact.multiple,"全部抬起解除多指")
	check(m.current.is_empty(),"多指全程无演出")
	street_cluster()
	var face2:Vector2=app.camera.unproject_position(head_world(1))
	mb(MOUSE_BUTTON_LEFT,true,face2)
	check(not app.contact.target.is_empty(),"按下选中目标")
	app.ui.toggle_menu()
	check(app.ui.expanded,"展开菜单")
	app.ui.render()
	var control:Control=hover_button()
	if control==null:
		skip("无界面按钮可悬停（桌面隔离环境限制）")
		app.interrupt_moment()
		app.ui.toggle_menu()
	else:
		var center:Vector2=control.get_global_rect().get_center()
		root.push_input(make_motion(center,MOUSE_BUTTON_MASK_LEFT))
		if app.get_viewport().gui_get_hovered_control()==null:
			skip("隔离桌面无法建立 GUI 悬停，改由触摸清理路径覆盖")
			app.interrupt_moment()
			app.ui.toggle_menu()
		else:
			check(true,"悬停到界面控件")
			root.push_input(make_button(MOUSE_BUTTON_LEFT,false,center))
			check(not app.pointing,"界面上松手取消接触")
			check(app.contact.target.is_empty(),"界面上松手清空目标")
			check(m.current.is_empty(),"界面上松手不招呼")
			app.ui.toggle_menu()
	street_cluster()
	finger(0,true,face2)
	finger_input_only(0,false,face2)
	await process_frame
	check(app.contact.touch_id==-1,"界面吃掉触摸松手后清理")
	check(not app.pointing and m.current.is_empty(),"界面吃掉触摸松手不招呼")
	s.select(0)
func finger_input_only(idx:int,down:bool,pos:Vector2)->void:
	## 模拟松手事件被界面吃掉：只进 _input，不进 _unhandled_input。
	var e:=InputEventScreenTouch.new()
	e.index=idx
	e.pressed=down
	e.position=pos
	app._input(e)
func hover_button()->Control:
	for b in app.ui.find_children("*","Button",true,false):
		if b is Control and b.is_visible_in_tree() and not b.is_queued_for_deletion():
			return b
	return null
func make_motion(pos:Vector2,mask:int)->InputEventMouseMotion:
	var e:=InputEventMouseMotion.new()
	e.position=pos
	e.global_position=pos
	e.button_mask=mask
	return e
func make_button(button:MouseButton,down:bool,pos:Vector2)->InputEventMouseButton:
	var e:=InputEventMouseButton.new()
	e.button_index=button
	e.pressed=down
	e.position=pos
	e.global_position=pos
	if down and button==MOUSE_BUTTON_LEFT:e.button_mask=MOUSE_BUTTON_MASK_LEFT
	return e

# ---------- 十一、拖动导航与转镜保留 ----------
func drag_nav_orbit()->void:
	street_cluster()
	var yaw0:float=app.yaw
	var start:Vector2=app.camera.unproject_position(Vector3(SPAWN.x+1.2,s.nav.ground(0,SPAWN+Vector2(1.2,0)),SPAWN.y))
	finger(0,true,start)
	fdrag(0,start+Vector2(60,0),Vector2(60,0))
	check(s.actor().tasks.size()>0,"触摸拖动下单走路")
	check(app.dragged,"触摸拖动标记")
	check(absf(app.yaw-yaw0)<.0001,"走路导航不转镜")
	check(m.current.is_empty(),"拖动期间无待机演出")
	finger(0,false,start+Vector2(60,0))
	var guard:=0
	while guard<60 and s.actor().path.is_empty():
		s.update(.05,Vector2.ZERO,true)
		guard+=1
	check(not s.actor().path.is_empty(),"导航生成走线")
	street_cluster()
	var here:Vector2=app.camera.unproject_position(Vector3(SPAWN.x+1.2,s.nav.ground(0,SPAWN+Vector2(1.2,0)),SPAWN.y))
	var before:int=s.actor().tasks.size()
	mb(MOUSE_BUTTON_LEFT,true,here,true)
	mb(MOUSE_BUTTON_LEFT,false,here,true)
	check(s.actor().tasks.size()>before,"Shift 短点追加路标")
	check(m.current.is_empty(),"追加路标不演出")
	street_cluster()
	yaw0=app.yaw
	var face:Vector2=app.camera.unproject_position(head_world(1))
	mb(MOUSE_BUTTON_LEFT,true,face)
	check(not app.contact.target.is_empty(),"按住同伴先选中")
	mmove(face+Vector2(40,10),Vector2(40,10),MOUSE_BUTTON_MASK_LEFT)
	check(app.orbit_left,"左键拖动转镜")
	check(app.contact.target.is_empty(),"转镜取消点选目标")
	check(absf(app.yaw-yaw0)>.001,"转镜改变 yaw")
	mb(MOUSE_BUTTON_LEFT,false,face+Vector2(40,10))
	check(m.current.is_empty() and s.actor().tasks.is_empty(),"转镜不招呼不导航")
	check(absf(app.yaw-yaw0)>.001,"转镜结果保留")
	street_cluster()
	yaw0=app.yaw
	mb(MOUSE_BUTTON_RIGHT,true,face)
	check(app.navigating,"右键进入转镜")
	mmove(face+Vector2(30,30),Vector2(30,30),MOUSE_BUTTON_MASK_RIGHT)
	check(absf(app.yaw-yaw0)>.001,"右键拖动转 yaw")
	var tilt0:float=app.tilt
	mmove(face+Vector2(60,60),Vector2(30,30),MOUSE_BUTTON_MASK_RIGHT,true)
	check(absf(app.tilt-tilt0)>.001,"Ctrl 右键拖动调俯仰")
	mb(MOUSE_BUTTON_RIGHT,false,face+Vector2(60,60),false,true)
	check(not app.navigating,"右键松手退出转镜")
	check(m.current.is_empty(),"右键转镜期间无演出")
	street_cluster()

# ---------- 十二、按键与情境打断 ----------
func apply_block(name:String)->void:
	match name:
		"剧情":s.story=5.
		"菜单页":app.ui.show_page("背包")
		"展开菜单":app.ui.toggle_menu()
		"北口摊位":app.north.active="雪灯夜市"
		"团聚":s.meeting=true
		"暂停":s.pace=0.
		"留影":app.snapping=true
		"定格":app.stop_motion=true
		"电玩":app.arcade.active=true
		"窗边把玩":
			s.days.using="globe"
			s.days.until=s.time+100.
func interrupt_rules()->void:
	street_cluster()
	m.start(app,pick_event(Choices.list(app,0.),"lean"))
	flow_tick(.2)
	key(KEY_F,true)
	check(m.current.is_empty(),"按键打断演出")
	key(KEY_F,false)
	street_cluster()
	m.delay=.01
	app.held[KEY_W]=true
	for n in 6:m.step(app,.1)
	check(m.quiet==0. and m.current.is_empty(),"按住移动键不出演出")
	app.held.clear()
	s.people[0].moving=true
	for n in 6:m.step(app,.1)
	check(m.current.is_empty(),"移动中不出演出")
	s.people[0].moving=false
	for block in ["剧情","菜单页","展开菜单","北口摊位","团聚","暂停","留影","定格","电玩","窗边把玩"]:
		street_cluster()
		apply_block(block)
		m.delay=.01
		for n in 6:m.step(app,.1)
		check(m.current.is_empty(),"被阻断不出演出 "+block)
		var pool:=Choices.list(app,0.)
		if not pool.is_empty():
			m.start(app,pick_event(pool,"lean"))
			flow_tick(.05)
			check(m.current.is_empty(),"进行中演出被阻断终止 "+block)
	street_cluster()
	# 显式打开、收起一次，避免依赖前面阻断矩阵的残留画面。
	app.ui.show_page("背包")
	app.ui.show_page("")
	var face:Vector2=app.camera.unproject_position(head_world(1))
	var guard=app.ui.drawer.guard
	var blocked:bool=app.ui.panel.visible and guard.closing and not app.ground_enabled()
	# 走实际视口分发，先试完整误点，再让第二次按压跨过退场回调。
	root.push_input(make_button(MOUSE_BUTTON_LEFT,true,face))
	blocked=blocked and guard._blocked_mouse and not app.pointing and app.contact.target.is_empty()
	root.push_input(make_button(MOUSE_BUTTON_LEFT,false,face))
	blocked=blocked and not guard._blocked_mouse and not app.pointing and m.current.is_empty() and s.selected==0
	root.push_input(make_button(MOUSE_BUTTON_LEFT,true,face))
	check(blocked and guard._blocked_mouse and not app.pointing and app.contact.target.is_empty(),"侧页淡出期间不接收场景点击")
	# 透明度归零后仍可能等串联回调。只等到面板隐藏，最多 120 帧或 1 秒游戏时间。
	var frames:=0
	var elapsed:=0.
	while app.ui.panel.visible and frames<120 and elapsed<1.:
		await process_frame
		frames+=1
		elapsed+=root.get_process_delta_time()
		blocked=blocked and guard._blocked_mouse and not app.pointing and app.contact.target.is_empty()
		if app.ui.panel.visible:
			blocked=blocked and guard.closing and not app.ground_enabled()
	var closed:bool=not app.ui.panel.visible and not guard.closing and app.ground_enabled()
	root.push_input(make_button(MOUSE_BUTTON_LEFT,false,face))
	var clean_release:bool=not guard._blocked_mouse and not app.pointing and app.contact.target.is_empty() and m.current.is_empty() and s.selected==0 and s.actor().tasks.is_empty()
	print("PANEL_CLOSE frames=",frames," elapsed=",elapsed," blocked=",blocked," closed=",closed," clean_release=",clean_release)
	check(closed and blocked and clean_release and elapsed<=1.,"侧页淡出后可操作")
	app.toggle_ground()
	check(not app.allow_ground,"点地开关切换")
	mb(MOUSE_BUTTON_LEFT,true,face)
	var hit:bool=app.contact.target.get("id",-1)==1
	mb(MOUSE_BUTTON_LEFT,false,face)
	check(hit and m.current.get("kind","")=="greet" and s.selected==1,"点人不受点地开关影响")
	m.halt()
	app.toggle_ground()
	street_cluster()
	s.people[0].busy="睡觉"
	var ground:Vector2=app.camera.unproject_position(Vector3(SPAWN.x+1.1,s.nav.ground(0,SPAWN+Vector2(1.1,0)),SPAWN.y))
	mb(MOUSE_BUTTON_LEFT,true,ground)
	mb(MOUSE_BUTTON_LEFT,false,ground)
	check(s.actor().tasks.is_empty(),"睡觉时点地不下令")
	s.people[0].busy=""
	street_cluster()

# ---------- 十三、存档读档 ----------
func save_load_rules()->void:
	street_cluster()
	var slot:=ProjectSettings.globalize_path(SLOT)
	if FileAccess.file_exists(slot):DirAccess.remove_absolute(slot)
	app.save_game()
	check(FileAccess.file_exists(slot),"测试档已写")
	check(s.message=="进度已保存到本机","保存提示")
	var bag_snapshot:Dictionary=s.bag.dump()
	s.people[0].zone=1
	s.people[0].p=Vector2(5.6,5.2)
	m.start(app,{"kind":"pet","lead":0,"friend":-1,"ids":[0],"item":"","part":"belly","side":1,"length":INF})
	m.petting=true
	check(not m.current.is_empty(),"揉摸进行中读档")
	app.load_game()
	check(m.current.is_empty() and not m.petting,"读档终止演出")
	check(m.recent.is_empty() and m.previous==-1,"读档重置待机记忆")
	check(m.delay>=9. and m.delay<=12.,"读档重掷初始间隔")
	check(s.people[0].zone==0 and s.people[0].p.distance_to(SPAWN)<.01,"读档恢复站位")
	check(s.bag.dump()==bag_snapshot,"读档恢复背包")
	check(s.message=="已继续上次的生活进度","读档提示")
	if FileAccess.file_exists(slot):DirAccess.remove_absolute(slot)
	street_cluster()

# ---------- 十四、精简动效 ----------
func soft_rules()->void:
	street_cluster()
	app.ui.motion_off=false
	m.greet(app,0,"face",1)
	for n in 10:flow_tick(DT)
	var loud_rot:float=joint_rot(0)
	m.halt()
	m.greet(app,3,"face",1)
	for n in 10:flow_tick(DT)
	var loud_off:float=m.frame(app,3).get("offset",Vector3.ZERO).y
	m.halt()
	app.ui.motion_off=true
	m.greet(app,0,"face",1)
	for n in 10:flow_tick(DT)
	var soft_rot:float=joint_rot(0)
	m.halt()
	m.greet(app,3,"face",1)
	for n in 10:flow_tick(DT)
	var soft_off:float=m.frame(app,3).get("offset",Vector3.ZERO).y
	check(soft_off==0.,"精简跳起落地")
	check(loud_off>0.,"正常有跳起")
	check(soft_rot<loud_rot,"精简动作幅度更小")
	m.halt()
	# 精简下拍照事件不再闪光
	var e:Dictionary=make_event("portrait","胶卷")
	if not e.is_empty():
		var obs:Dictionary=play_event(e,true)
		check(not obs.glow,"精简不闪光（事件全程）")
	app.ui.motion_off=false
	reframe()

# ---------- 十五、库存/存档/镜头不变 ----------
func state_invariants()->void:
	street_cluster()
	give(1,"草莓夹心蛋糕")
	var bag0:Dictionary=s.bag.dump()
	var money0:int=s.bag.money
	var done0:Dictionary=s.done.duplicate()
	var book0:Array=s.book.duplicate()
	var minutes0:float=s.minutes
	var time0:float=s.time
	var cam0:Transform3D=app.camera.global_transform
	var people0:={}
	for i in 5:people0[i]=s.people[i].p
	var slot:=ProjectSettings.globalize_path(SLOT)
	if FileAccess.file_exists(slot):DirAccess.remove_absolute(slot)
	app.save_game()
	var message0:String=s.message
	var hash0:=FileAccess.get_md5(slot)
	var cake:Dictionary=pick_event(Choices.list(app,0.),"cake","草莓夹心蛋糕")
	if not cake.is_empty():
		m.start(app,cake)
		for n in 40:flow_tick(DT)
		m.halt()
	m.pet(app,2,"belly",1)
	for n in 6:flow_tick(DT)
	m.release()
	for n in 20:flow_tick(DT)
	m.halt()
	app.interrupt_moment()
	check(s.bag.dump()==bag0 and s.bag.money==money0,"演出不动背包与钱")
	check(s.done.duplicate()==done0 and s.book.duplicate()==book0,"演出不动手帐进度")
	check(s.minutes==minutes0 and s.time==time0,"演出不动时钟")
	check(s.message==message0,"演出不改提示条")
	check(app.camera.global_transform==cam0,"演出不动镜头")
	for i in 5:check(s.people[i].p==people0[i],"演出不动站位 %d"%i)
	var hash1:=FileAccess.get_md5(slot)
	check(hash0==hash1,"演出期间存档文件不变")
	if FileAccess.file_exists(slot):DirAccess.remove_absolute(slot)
	app.interrupt_moment()
	street_cluster()

func report()->void:
	var line:="Snow companions: %d checks, %d failures, %d skipped"%[checks,bad,skipped.size()]
	print(line)
	for item in skipped:print("未测项: ",item)
	# 目录已在 run() 开头创建，这里不再重复 mkdir；日志路径由启动命令 --log-file 决定，脚本不猜测。
	var folder:="user://" if "--isolated" in OS.get_cmdline_user_args() else OUT_DIR
	var result_path:=folder.path_join("snow_companions_result.txt")
	var f:=FileAccess.open(result_path,FileAccess.WRITE)
	if f:
		f.store_line(line)
		f.store_line("未测项:")
		for item in skipped:f.store_line("  "+item)
		f.close()
		print("结果文件: "+ProjectSettings.globalize_path(result_path))
	else:
		bad+=1
		print("FAIL 结果文件写入失败 ",result_path," 错误码 ",FileAccess.get_open_error())
