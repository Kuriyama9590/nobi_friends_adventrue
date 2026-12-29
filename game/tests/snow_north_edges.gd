extends SceneTree
## 按真实墙线从外向内试跑。每条射线先在步行带寻找起点，禁止挪到别的街面充数。
## 与全队从家门出发、独立成员走访、隔离分面截图分开统计。
## 北口现况：临街窗口只剩五扇（north_focus.SHOPS）。原暖汤食堂改「灯下大排档」只留街面，
## 原窗前让给店旁新增的一桌五席（walk.at_terrace 外摆碰撞），F 在门位附近打开点单菜单，
## 原 19/29 室内（含旧楼梯）一律拒入。窗口归属按楼名核对，不再按下标对位。
const Walk=preload("res://snow_street/walk.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const WINDOWS=["栗子炉房","糖画铺","松风茶屋","花纸屋","玻璃花房"]
const SHOPS=[# 楼名、中心、宽、深、正面朝向。六座楼仍逐面 8 条墙线，共 48 条判定。
	["栗子炉房",Vector2(-25,-50),8.,7.,Vector2.DOWN],
	["灯下大排档",Vector2(-1,-50.5),8.,8.,Vector2.DOWN],
	["糖画铺",Vector2(21.5,-49.5),7.,6.,Vector2.DOWN],
	["松风茶屋",Vector2(47,-50),10.,7.,Vector2.DOWN],
	["花纸屋",Vector2(-24.75,-19),7.,7.5,Vector2.RIGHT],
	["玻璃花房",Vector2(45,-17.5),7.,8.,Vector2.LEFT],
]
const FACES={"正面":Vector2.DOWN,"背面":Vector2.UP,"左侧":Vector2.LEFT,"右侧":Vector2.RIGHT,
	"左前":Vector2(-1,1),"右前":Vector2(1,1),"左后":Vector2(-1,-1),"右后":Vector2(1,-1)}
var app
var errors:=0
var tested:=0
var blocked:=0
var opened:=0
var dt:=.04

func _initialize()->void:run.call_deferred()
func expect(ok:bool,msg:String)->void:
	if not ok:
		errors+=1
		push_error(msg)

func key(code:int,on:bool)->void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.pressed=on
	if on:app._unhandled_input(ev)
	else:app._input(ev)

func steer(v:Vector2,on:bool)->String:
	var letters:=""
	var down:={KEY_D:v.x>0,KEY_A:v.x<0,KEY_S:v.y>0,KEY_W:v.y<0}
	for k in down:
		if down[k]:
			key(k,on)
			letters+=OS.get_keycode_string(k)
	return letters

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.reset_camera()
	app.sim.choose_preset(0)
	app.sim.select(0)
	app.sim.pace=1.
	for i in WINDOWS.size():expect(app.north.SHOPS[i]==WINDOWS[i],"窗口名单")
	for i in SHOPS.size():
		for face in FACES:probe(i,face)
	await diner()
	expect(opened==WINDOWS.size() and tested+blocked==48,"缺项")
	print("North edges 1x tried ",tested," restricted ",blocked," windows ",opened," errors ",errors)
	quit(int(errors>0))

func probe(i:int,face:String)->void:
	var row:Array=SHOPS[i]
	var name:String=row[0]
	var label:=name+" "+face
	var window:bool=name in WINDOWS
	var center:Vector2=row[1]
	var front:Vector2=row[4]
	var right:=Vector2(front.y,-front.x)
	var local:Vector2=FACES[face]
	var wall:Vector2=center+right*(local.x*row[2]*.5)+front*(local.y*row[3]*.5)
	var outward:Vector2=(right*local.x+front*local.y).normalized()
	var nav=app.sim.nav
	var start:=Vector2.INF
	# 只试墙面中线和角平分线。墙边三米内必须有路，沿线至少留一米起跑。
	for n in range(4,31):
		var end:=wall+outward*(.1*n)
		if not nav.allows(0,end):continue
		for j in range(25,9,-1):
			var p:=end+outward*(.1*j)
			if nav.clear(0,end,p):
				start=p
				break
		if start.is_finite():break
	if not start.is_finite():
		blocked+=1
		print("LIMIT ",label," wall=",wall," outward=",outward)
		# 大排档正面被新增的外摆五席占住，正面无入口属本轮布局；五扇窗口正面仍必须可达。
		if window:expect(face!="正面",label+" 无入口")
		return
	var a:Dictionary=app.sim.actor()
	app.sim.cancel()
	a.p=start
	a.zone=0
	app._process(dt)
	key(KEY_SHIFT,true)
	var keys:=steer(-outward,true)
	var duration:=0.
	for j in 30:
		var old:Vector2=a.p
		app._process(dt)
		var offset:Vector2=a.p-center
		expect(absf(offset.dot(right))>row[2]*.5 or absf(offset.dot(front))>row[3]*.5,label+" 穿入墙体")
		expect(nav.clear(0,old,a.p) and old.distance_to(a.p)<.216,label+" 跨障碍")
		duration+=dt
		# 在首次碰到步行边界时松键，避免顺墙滑到另一扇窗口。
		if (old-a.p).dot(outward)<5.35*dt-.001:break
	steer(-outward,false)
	key(KEY_SHIFT,false)
	var stop:Vector2=a.p
	app._process(dt)
	expect(stop.distance_to(start)>.85 and stop.distance_to(wall)<3.1 and stop==a.p,label+" 未在墙边停步 "+str(stop))
	if window:
		if face=="正面":
			expect(app.near_name==name,label+" 错选 "+app.near_name)
			for enter in [true,false]:
				key(KEY_F,true)
				key(KEY_F,false)
				app._process(dt)
				expect(app.north.active==(name if enter else "") and a.p==stop,label+" F 进出")
			opened+=1
		else:expect(app.near_name!=name,label+" 背墙或墙角误触")
	else:expect(app.near_name not in app.north.SHOPS,label+" 误触窗口 "+app.near_name)
	steer(outward,true)
	for j in 6:app._process(dt)
	steer(outward,false)
	app._process(dt)
	expect((a.p-stop).dot(outward)>.42 and not a.moving,label+" 转身失败")
	print("EDGE ",label," Shift+",keys," %.2fs "%duration,start," -> ",stop," turn 0.24s ",a.p)
	tested+=1

## 灯下大排档专项。从真实可达街面起点沿步行带走到门位附近的有效街面：
## F 点单开菜单、Esc 关、Enter 拒入原 19/29 室内、外摆五席碰撞、背身转身。
func diner()->void:
	var nav=app.sim.nav
	expect(app.north.active=="" and app.ui.page=="","专项前置状态")
	for z in [Shops.DINER,Shops.UPSTAIRS]:
		expect(not Shops.interior(z),"室内开关 %d"%z)
		for p in [Shops.street(z),Shops.landing(z),Shops.DOOR]:
			expect(not nav.allows(z,p),"拒入 %d 室内 %s"%[z,p])
			expect(not nav.clear(z,Shops.DOOR,p),"拒入线 %d"%z)
	expect(not nav.allows(0,Vector2(-1,-44.4)),"原窗前未被外摆占住")
	expect(nav.allows(0,Vector2(-3.87,-46.)),"门位踏步不可达")
	var a:Dictionary=app.sim.actor()
	app.sim.cancel()
	var start:=Vector2(-8.6,-45.3)
	expect(nav.allows(0,start),"大排档起点不可达 "+str(start))
	a.p=start
	a.zone=0
	app._process(dt)
	key(KEY_SHIFT,true)
	steer(Vector2(1,0),true)
	for j in 90:
		var old:Vector2=a.p
		app._process(dt)
		expect(nav.clear(0,old,a.p) and old.distance_to(a.p)<.216,"赶路跨障碍")
		if Shops.nearby(a.p)==19 and app.north.stall(a.p,app.CART_X)=="":break
		if j==89:expect(false,"未到大排档有效街面 "+str(a.p))
	steer(Vector2(1,0),false)
	key(KEY_SHIFT,false)
	var stop:Vector2=a.p
	app._process(dt)
	expect(stop==a.p and Shops.nearby(stop)==19 and app.near_name=="灯下大排档" and not Walk.at_terrace(stop),"未停在大排档有效街面 "+str(stop))
	key(KEY_F,true)
	key(KEY_F,false)
	app._process(dt)
	expect(app.ui.page=="采买" and app.ui.shop=="灯下大排档" and app.north.active=="" and a.p==stop,"F 点单未开 "+app.ui.page)
	key(KEY_ESCAPE,true)
	key(KEY_ESCAPE,false)
	app._process(dt)
	expect(app.ui.page=="" and app.north.active=="" and a.p==stop,"点单菜单未关")
	# _process 只推进模拟，不会替 SceneTree 播放退场动画。
	expect(app.ui.panel.visible and not app.ground_enabled(),"点单页淡出时不应接收场景输入")
	await create_timer(.25).timeout
	expect(not app.ui.panel.visible and app.ground_enabled() and a.p==stop,"点单页淡出后恢复操作")
	for code in [KEY_ENTER,KEY_KP_ENTER]:
		key(code,true)
		key(code,false)
		app._process(dt)
		expect(a.p==stop and a.zone==0 and a.tasks.is_empty() and app.ui.page=="","Enter 拒入原 19 室内")
	for f in app.sim.people:expect(f.zone==0 and f.tasks.is_empty(),"队友被送进室内")
	key(KEY_SHIFT,true)
	steer(Vector2(1,0),true)
	# 先东行对齐外摆五席前沿（仍在有效街面内），再向南压线撞上座位碰撞。
	for j in 30:
		var old:Vector2=a.p
		app._process(dt)
		expect(nav.clear(0,old,a.p) and old.distance_to(a.p)<.216,"对齐跨障碍")
		expect(Shops.nearby(a.p)==19,"对齐时离开大排档街面")
		if a.p.x>=-2.5:break
	steer(Vector2(1,0),false)
	key(KEY_SHIFT,false)
	app._process(dt)
	var edge:Vector2=a.p
	key(KEY_SHIFT,true)
	steer(Vector2(0,1),true)
	var block:=Vector2.ZERO
	for j in 10:
		var old:Vector2=a.p
		app._process(dt)
		expect(nav.clear(0,old,a.p) and old.distance_to(a.p)<.216,"外摆跨障碍")
		expect(not Walk.at_terrace(a.p),"踩上外摆五席 "+str(a.p))
		if a.p==old:
			block=old
			break
	steer(Vector2(0,1),false)
	key(KEY_SHIFT,false)
	expect(block!=Vector2.ZERO and (block-edge).y>.2 and not Walk.at_terrace(block),"未撞上外摆 "+str(block))
	app._process(dt)
	steer(Vector2(0,-1),true)
	for j in 6:app._process(dt)
	steer(Vector2(0,-1),false)
	app._process(dt)
	expect((a.p-block).dot(Vector2(0,-1))>.42 and not a.moving,"外摆前转身失败")
	print("DINER street ",start," -> ",stop," menu block ",block," turn ",a.p)
