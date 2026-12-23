extends SceneTree
## 19/29 独立房间移除后的旧存档迁移测试（独立复核，未参与实现）。
## 契约：旧档 version=1 或 2 且不含 shop_plan 字段；新档 version=2 另含 shop_plan=1。
## 仅合法旧坐标可迁移：以 HEAD 旧房间家具为准，旧图里本就不合法的坐标不得被"修复"。
## 运行：godot --headless --audio-driver Dummy --path game --script res://tests/snow_shop_legacy.gd
## 全部样本存档与日志只写 game/builds/verify/save-shops23/，不碰玩家存档，不做 Git 写入。
const Sim=preload("res://snow_street/life_state.gd")
const House=Sim.Plan
const DIR:="res://builds/verify/save-shops23/"

var count:=0
var errors:=0
var fails:Array=[]

func check(ok:bool,label:String)->void:
	count+=1
	if not ok:
		errors+=1
		fails.append(label)
		print("FAIL ",label)

## HEAD shop_plan.gd 的旧房间家具（旧坐标复核基准，只在测试内使用）。
const OLD_FLOOR:=[.69,1.67,11.31,6.68]
const OLD_REAR:=[[7.05,0.,12.,2.70],[7.52,2.84,11.47,6.02]]
## HEAD：19/29 两间房用 TABLES，其余按类别取 ISLANDS/BAR，22 店（千羽纸铺）不在任何名单里，用默认 COUNTER。
const OLD_ROOM:=[[.91,1.29,3.79,3.82],[1.67,3.55,4.55,6.02],[4.89,0.,7.,4.55]]+OLD_REAR
const OLD_22:=[[.98,2.18,3.95,4.52]]+OLD_REAR
## HEAD 旧坐标：两间房通用落地/楼梯/桌边点与柜台收银点（HEAD life_menu.gd 的固定 cashier）。
const P_LANDING:=Vector2(1.32,5.63)
const P_UP_LANDING:=Vector2(5.77,5.86)
const P_OLD_STAIRS:=Vector2(5.94,4.94)
const P_OLD_SEAT:=Vector2(3.1,6.3)
const P_OLD_CHECKOUT:=Vector2(7.26,2.83)
## 旧图合法（柜台右侧过道）、新图被纸品展台 (2.185,3.41)-(7.335,5.11) 覆盖的点。
const P22_OLD_LEGAL:=Vector2(5.0,4.5)
const P19_OLD_BLOCKED:=Vector2(2.0,2.0)

func old_legal(blocks:Array,p:Vector2)->bool:
	if p.x<OLD_FLOOR[0] or p.y<OLD_FLOOR[1] or p.x>OLD_FLOOR[2] or p.y>OLD_FLOOR[3]:return false
	for r in blocks:
		if p.x>=r[0] and p.x<=r[2] and p.y>=r[1] and p.y<=r[3]:return false
	return true

var roads:Array=[]
var template:Sim

func make_sim()->Sim:
	return Sim.new(roads)

func _initialize():
	var district=load("res://snow_street/district.scn").instantiate()
	roads=district.get_meta("paths").duplicate(true)
	district.free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	template=make_sim()
	preconditions()
	case_legacy_v2_diner()
	case_legacy_v1_diner()
	case_new_format()
	case_roundtrip()
	case_bad_saves()
	print("RESULT total=%d fail=%d"%[count,errors])
	for f in fails:print("FAILLIST "+f)
	quit(1 if errors else 0)

## 事先核对：本测试引用的旧坐标确实在 HEAD 旧图合法、在新图受阻；防止测试自身写错样本。
func preconditions()->void:
	for p in [P_LANDING,P_OLD_STAIRS,P_OLD_SEAT,P_OLD_CHECKOUT]:
		check(old_legal(OLD_ROOM,p),"前置 旧19/29房间坐标应合法 "+str(p))
	check(old_legal(OLD_ROOM,P_UP_LANDING),"前置 旧29落地点应合法")
	check(old_legal(OLD_22,P22_OLD_LEGAL),"前置 旧22店坐标应合法")
	check(not old_legal(OLD_ROOM,P19_OLD_BLOCKED),"前置 旧家具内坐标应不合法")
	var nav:=template.nav
	check(not nav.allows(22,P22_OLD_LEGAL),"前置 22店旧合法点现被家具阻挡")
	check(not nav.allows(19,P_LANDING),"前置 19 房间现已不可站立")
	check(not nav.allows(29,P_UP_LANDING),"前置 29 房间现已不可站立")
	check(not nav.street.allows(House.Shops.TERRACE),"前置 露天桌中心现已不可站")
	check(House.Shops.cashier(19)=="灯下大排档","前置 19 号收银仍是灯下大排档")
	check(Sim.Pantry.Catalog.price("灯下大排档","热汤面")==10,"前置 热汤面仅大排档有售")
	check(Sim.Pantry.Catalog.items("商店街").has("热汤面")==false,"前置 商店街代购不卖热汤面")
	check(Sim.Pantry.Catalog.items("千羽纸铺").has("手作信纸"),"前置 手作信纸仅千羽纸铺有售")
	check(House.Shops.checkout(22)==Vector2(9.4,2.78),"前置 22 店新柜台位置")

## ---- 存档样本构造 ----

func fresh_people(overrides:Array)->Array:
	var list:=[]
	for i in 5:
		var a:Dictionary=template.people[i].duplicate(true)
		if i<overrides.size() and overrides[i] is Dictionary:
			for k in overrides[i]:a[k]=overrides[i][k]
		list.append(a)
	return list

func task(z:int,goal:Vector2,label:String,kind:="",item:="",duration:=0.0)->Dictionary:
	return {"z":z,"goal":goal,"label":label,"kind":kind,"item":item,"duration":duration}

## 组一份手改旧档。version=1 不带 days；version=2 带全新 days；extra 里可放 shop_plan。
func write_save(path:String,version:int,people:Array,extra:Dictionary={}) ->String:
	var full:=DIR+path
	var cfg:=ConfigFile.new()
	cfg.set_value("life","version",version)
	if version!=1:
		var days:Dictionary=Sim.Days.new().save()
		if extra.has("days"):days=extra.days
		cfg.set_value("life","days",days)
	cfg.set_value("life","month",12)
	cfg.set_value("life","year",2026)
	cfg.set_value("life","teams",[[0,1,2,3,4]])
	cfg.set_value("life","saved_teams",[])
	cfg.set_value("life","selected",0)
	cfg.set_value("life","people",people)
	cfg.set_value("life","minutes",720.0)
	cfg.set_value("life","date",24)
	cfg.set_value("life","time",0.0)
	cfg.set_value("life","done",{})
	cfg.set_value("life","book",[])
	cfg.set_value("life","tree_on",true)
	cfg.set_value("life","dirt",true)
	cfg.set_value("life","dirty_dishes",0)
	cfg.set_value("life","story_seen",false)
	cfg.set_value("life","greetings",0)
	cfg.set_value("life","meeting",false)
	cfg.set_value("life","story",0.0)
	cfg.set_value("life","bag",Sim.Pantry.new().dump())
	for k in extra:
		if k=="days":continue
		cfg.set_value("life",k,extra[k])
	check(cfg.save(full)==OK,"样本写入 "+path)
	return full

func bytes_hash(path:String)->String:
	return Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(path))

func drain(sim:Sim,frames:=4000)->void:
	for n in frames:
		sim.update(.1,Vector2.ZERO,n%240<70)
		if sim.people.all(func(a):return a.tasks.is_empty()):return
	check(false,"排队未在限时内清空")

func positions_valid(sim:Sim)->bool:
	for a in sim.people:
		if a.zone in [19,29]:return false
		if a.zone<0 or a.zone>=Sim.AREAS.size():return false
		if not sim.nav.allows(a.zone,a.p):return false
		for t in a.tasks:
			if t.z<0 or t.z>=Sim.AREAS.size():return false
			if not t.goal is Vector2 or not sim.nav.allows(t.z,t.goal):return false
	return true

## ---- 用例 ----

## 主用例：v2 旧档同时覆盖角色迁移、露天桌避开、住宅楼梯在途、22店家具转移、
## 无关任务保留、19/29 未取货购物不结算不按代购扣钱、19↔29 在途上下楼、29 计时任务保持。
func case_legacy_v2_diner()->void:
	var people:=fresh_people([
		{"p":House.Shops.TERRACE,"zone":0,"tasks":[task(0,House.Shops.TERRACE,"歇一会儿","日常","",2.0)]},
		{"p":Vector2(17,8.85),"zone":2,"stair":1.2,"tasks":[task(0,Vector2(14,21.85),"回家","日常","",3.0)]},
		{"p":P22_OLD_LEGAL,"zone":22,"tasks":[task(22,P_LANDING,"进 千羽纸铺"),task(22,P_OLD_CHECKOUT,"购物 · 手作信纸","购物","手作信纸",1.1),
			task(1,Vector2(2.84,4.6),"看绘本","日常","",4.0)]},
		{"p":P_LANDING,"zone":19,"tasks":[task(19,P_OLD_CHECKOUT,"购物 · 热汤面","购物","热汤面",1.1),task(29,P_UP_LANDING,"上楼")]},
		{"p":P_OLD_SEAT,"zone":29,"busy":"歇一会儿","remaining":1.7,"tasks":[task(29,P_OLD_SEAT,"歇一会儿","日常","",3.4),
			task(29,P_OLD_CHECKOUT,"购物 · 大排档炒饭","购物","大排档炒饭",1.1),task(19,P_LANDING,"下楼")]},
	])
	var path:=write_save("legacy_v2_diner.cfg",2,people)
	var sim:=make_sim()
	var loaded:=sim.read_at(path)
	check(loaded,"C1 v2旧档含19/29应可读入")
	if not loaded:return
	var p4:Dictionary=sim.people[4]
	var timer_pending:bool=(p4.busy=="歇一会儿" and p4.remaining>0.) or (p4.tasks.size() and p4.tasks[0].label=="歇一会儿" and (p4.remaining>0. or p4.tasks[0].duration>0.))
	check(timer_pending,"C2 29房计时任务读入后应仍在进行")
	check(sim.people[1].stair>=0. and sim.current(1)=="走楼梯","R1 住宅楼梯在途应原样保留")
	var p2:Dictionary=sim.people[2]
	if p2.tasks.size()>=3:
		var t0:Dictionary=p2.tasks[0]
		check(p2.zone==22 and t0.z==22 and t0.goal==P_LANDING and t0.label=="进 千羽纸铺","C3 22店进店任务应原样保留")
		var t1:Dictionary=p2.tasks[1]
		check(t1.z==22 and t1.goal==House.Shops.checkout(22) and t1.item=="手作信纸" and t1.duration==1.1 and t1.label=="购物 · 手作信纸","C4 22店排队订单应改到新柜台")
		var t2:Dictionary=p2.tasks[2]
		check(t2.z==1 and t2.goal==Vector2(2.84,4.6) and t2.label=="看绘本" and t2.kind=="日常" and t2.duration==4.0,"C5 无关任务应逐字段保留")
	else:check(false,"C3 22店三件待办应全部保留")
	check(p2.zone==22 and sim.nav.allows(22,p2.p),"C6 22店被家具占用的人应转移到可走位置")
	var p0:Dictionary=sim.people[0]
	check(p0.zone==0 and sim.nav.street.allows(p0.p) and not sim.nav.street.at_terrace(p0.p),"C7 露天桌占用的人应挪到可走处")
	if p0.tasks.is_empty():check(false,"C8 露天桌上的任务点应避开")
	else:
		var g0:Dictionary=p0.tasks[0]
		check(not sim.nav.street.at_terrace(g0.goal) and sim.nav.street.allows(g0.goal),"C8 露天桌上的任务点应避开")
	var money0:int=sim.bag.money
	check(money0==150,"C9 读入后未走完队列不应先扣钱")
	## 19/29 里没取到的货不结算（shop_restore.gd：不能把室内购物变成旧街口代购）。
	var p3:Dictionary=sim.people[3]
	check(p3.tasks.is_empty() and p3.busy=="","C10 19房未取货订单应移除且不转为逛摊代购")
	check(p4.tasks.size()==1 and p4.tasks[0].kind=="日常","C11 29房只保留计时活动，未取货订单移除")
	drain(sim)
	check(not sim.bag.items(3).has("热汤面"),"C12 未取的热汤面不得结算入包")
	check(not sim.bag.items(4).has("大排档炒饭"),"C13 未取的炒饭不得结算入包")
	check(sim.bag.items(2).has("手作信纸"),"R2 22店订单改柜台后应照常完成")
	check(sim.bag.money==150-6,"C14 只扣22店一笔6元，大排档两笔不得按代购扣钱（实%d）"%sim.bag.money)
	check(sim.people[1].zone==0 and sim.people[1].tasks.is_empty(),"R3 住宅楼梯在途读档后应走完回家")
	check(positions_valid(sim),"C15 清空队列后全员坐标与待办均应合法")
	check(not sim.people.any(func(a):return a.zone in [19,29]),"C16 不得有人停留在已移除的19/29房")

## v1 旧档：无 days 字段，覆盖进店意图、未取货订单不结算与 29→19 下楼移除。
func case_legacy_v1_diner()->void:
	var people:=fresh_people([
		{},
		{},
		{},
		{"p":P_OLD_STAIRS,"zone":19,"tasks":[task(19,P_LANDING,"进 灯下大排档"),task(19,P_OLD_CHECKOUT,"购物 · 热汤面","购物","热汤面",1.1)]},
		{"p":P_UP_LANDING,"zone":29,"tasks":[task(19,P_LANDING,"下楼")]},
	])
	var path:=write_save("legacy_v1_diner.cfg",1,people)
	var sim:=make_sim()
	var loaded:=sim.read_at(path)
	check(loaded,"C17 v1旧档含19/29应可读入")
	if not loaded:return
	var p3:Dictionary=sim.people[3]
	check(p3.tasks.size()==1 and p3.tasks[0].z==0 and p3.tasks[0].kind!="购物" and sim.nav.street.allows(p3.tasks[0].goal),"C18 v1进店意图应改为到摊，未取货订单移除")
	check(sim.people[4].tasks.is_empty() and sim.people[4].zone==0,"C19 v1下楼意图随房移除，人落到摊前")
	drain(sim)
	check(not sim.bag.items(3).has("热汤面"),"C20 v1未取货不结算入包")
	check(sim.bag.money==150,"C21 v1不得按代购扣钱（实%d）"%sim.bag.money)
	check(positions_valid(sim),"C22 v1清空后全员合法")

## 新版字段：带 shop_plan=1 的合法新档应读入；新版内不得再出现旧房号 29。
func case_new_format()->void:
	var people:=fresh_people([{"p":Vector2(14,21.85),"zone":0,"tasks":[]}])
	var path:=write_save("new_with_shop_plan.cfg",2,people,{"shop_plan":1})
	var sim:=make_sim()
	check(sim.read_at(path),"C23 新档含shop_plan=1应可读入")
	var bad:=write_save("new_bad_zone29.cfg",2,fresh_people([{"p":P_UP_LANDING,"zone":29,"tasks":[]}]),{"shop_plan":1})
	var before:=bytes_hash(bad)
	var sim2:=make_sim()
	check(not sim2.read_at(bad),"C24 新档含已移除的29房应拒绝")
	check(bytes_hash(bad)==before,"R4 拒绝读档不得改写存档文件")

## 新档往返：现场状态存后读回逐字段一致，且 save_at 应写入 shop_plan=1。
func case_roundtrip()->void:
	var sim:=make_sim()
	sim.month=12
	sim.year=2026
	sim.date=24
	sim.minutes=640.
	sim.choose_preset(1)
	sim.select(0)
	sim.visit("便利店",false,"购物","牛奶",1.1)
	sim.select(1)
	sim.visit("圣诞树")
	sim.people[2].zone=2
	sim.people[2].stair=1.2
	sim.people[2].p=Vector2(17,8.85)
	sim.queue(2,0,Vector2(14,21.85),"回家","日常","",3.)
	sim.queue(3,1,Vector2(7.6,8.15),"歇一会儿","日常","",4.)
	sim.people[3].busy="歇一会儿"
	sim.people[3].remaining=2.5
	sim.people[4].zone=5
	sim.people[4].stair=.6
	sim.people[4].p=Vector2(-49,-53)
	sim.queue(4,4,Vector2(-49,-52),"去一层","日常","",2.)
	var path:=DIR+"roundtrip_new.cfg"
	check(sim.save_at(path),"R5 新档保存")
	var cfg:=ConfigFile.new()
	check(cfg.load(path)==OK,"R6 新档可解析")
	check(int(cfg.get_value("life","version",0))==2,"R7 新档版本为2")
	var plan:Variant=cfg.get_value("life","shop_plan",0)
	check(plan==2,"C25 新档应含 shop_plan=2（实为%s）"%[str(plan)])
	var snap:=snapshot(sim)
	check(sim.read_at(path),"R8 新档读回")
	check(snapshot(sim)==snap,"R9 往返逐字段保持")

func snapshot(sim:Sim)->Dictionary:
	var fields:={}
	for k in ["teams","saved_teams","selected","minutes","date","time","done","book","tree_on","dirt","dirty_dishes","story_seen","greetings","meeting","story","month","year","arcade"]:
		fields[k]=sim.get(k)
	var out:={"fields":fields,"people":[],"bag":sim.bag.dump(),"days":var_to_str(sim.days.save())}
	for a in sim.people:
		var entry:={}
		for k in a:entry[k]=a[k]
		out.people.append(entry)
	return out

## 坏坐标与坏字段必须拒绝，且不得改写文件、不得污染当前内存状态。
func case_bad_saves()->void:
	var bad_task:=task(19,Vector2(100,100),"购物 · 热汤面","购物","热汤面",1.1)
	bad_task.duration=1
	var cases:={
		"bad_old_blocked19.cfg":[fresh_people([{"p":P19_OLD_BLOCKED,"zone":19,"tasks":[]}]),"C26 旧家具内的19房坐标不得被迁移修复"],
		"bad_task_far.cfg":[fresh_people([{"tasks":[task(19,Vector2(100,100),"购物 · 热汤面","购物","热汤面",1.1)]}]),"C27 旧图不合法的任务坐标应拒绝"],
		"bad_people_size.cfg":[fresh_people([]).slice(0,4),"R10 人数不足五应拒绝"],
		"bad_duration_int.cfg":[fresh_people([{"tasks":[bad_task]}]),"R11 duration为整数的任务应拒绝"],
		"bad_stair.cfg":[fresh_people([{"stair":7.0,"tasks":[task(0,Vector2(14,21.85),"回家","日常","",3.0)]}]),"R12 stair超程应拒绝"],
		"bad_nonfinite.cfg":[fresh_people([{"p":Vector2(INF,20.0),"zone":0,"tasks":[]}]),"R14 非有限坐标应拒绝"],
	}
	for name in cases:
		var path:=write_save(name,2,cases[name][0])
		var before:=bytes_hash(path)
		var sim:=make_sim()
		check(not sim.read_at(path),cases[name][1])
		check(bytes_hash(path)==before,"R15 拒绝后文件不变 "+name)
		check(sim.bag.money==150 and sim.people[0].tasks.is_empty(),"R16 拒绝后内存状态不变 "+name)
	# 负时刻要改基础字段，存好后再手改样本。
	var path:=write_save("bad_minutes.cfg",2,fresh_people([]))
	var cfg:=ConfigFile.new()
	cfg.load(path)
	cfg.set_value("life","minutes",-5.0)
	cfg.save(path)
	var before:=bytes_hash(path)
	var sim:=make_sim()
	check(not sim.read_at(path),"R13 负时刻应拒绝")
	check(bytes_hash(path)==before,"R15 拒绝后文件不变 bad_minutes.cfg")
	check(sim.bag.money==150 and sim.people[0].tasks.is_empty(),"R16 拒绝后内存状态不变 bad_minutes.cfg")
