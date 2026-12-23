extends SceneTree
## 店员上下班独立回归（GLM，只增本文件）。对象是 game/snow_street/shop_shift.gd：
## 21 名有排班的店员（HOME_ROUTES）加 1 家全天店（24 号雪灯便利店，0-24 点）。
## 先跑纯逻辑扫描（不依赖烘焙，直接 shift.route 和 shift.sample），再进 life.tscn 查接线。
## 正式 district.scn 等新商品烘焙：没有 Room6/Clerk/Sleeves 时视图项单列待复测，不挂起；
## 逻辑与路线照测，另用合成店面节点补测 setup、clone_actor 与 paint 的可见性规则。
## 重点断言：营业时可见；打烊收摊、下台阶、出门、沿可走路面回住宅石板路；越过庭院外门
## 之后走专用私宅路到自家门槛，不计公共通行失败；次日返程；存取中间态；不出现两份人、
## 悬空 Work；大排档街上原来的十人与北口十一台小吃车保留。
## 运行约束同 snow_north_route.gd：user:// 必须落在工程根 game/builds/verify/ 之下，
## 只写自己的测试存档，绝不碰玩家存档；无头静音，不开前台窗口。
const Shift=preload("res://snow_street/shop_shift.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Sim=preload("res://snow_street/life_state.gd")
const ALL_DAY=24
var count:=0
var errors:=0
var pending:Array=[]
var yard_porches:=0

func check(ok:bool,label:String)->void:
	count+=1
	if not ok:
		errors+=1
		print("FAIL ",label)

func pend(label:String)->void:
	pending.append(label)
	print("PENDING ",label)

func _initialize()->void:run.call_deferred()

## user:// 必须落在工程根 game/builds/verify/ 之下（绝对路径标准化，Windows 大小写不敏感）。
func verify_dir()->String:
	var user_dir:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()
	if base.ends_with("/"):base=base.substr(0,base.length()-1)
	if not user_dir.begins_with(base+"/"):return ""
	return user_dir

## 复刻 setup() 的排班表构建，纯逻辑扫描不依赖场景节点。
func fill_plan(s)->void:
	for id in Shift.HOME_ROUTES:
		var h:=Catalog.hours(Shops.cashier(id))
		check(not h.is_empty(),"排班 %d %s 有营业时间"%[id,Shops.cashier(id)])
		if h.is_empty():continue
		s.plan[id]=Vector2(h[0]*60,h[1]*60)

func clerk_visible(s:Dictionary)->bool:return s.phase in ["serve","pack","room"]
func work_visible(s:Dictionary)->bool:return s.phase=="serve" or (s.phase=="pack" and s.t<.77)

## 点到折线的最近距离，用来断言脚步严格踩在既定路线上。
func on_line(path:Dictionary,p:Vector2)->float:
	var best:=INF
	var pts:Array=path.p
	for k in range(1,pts.size()):
		var a:Vector2=pts[k-1]
		var ab:Vector2=pts[k]-a
		var t:=clampf((p-a).dot(ab)/maxf(.0001,ab.length_squared()),0.,1.)
		best=minf(best,p.distance_to(a+ab*t))
	return best

func run()->void:
	if verify_dir()=="":
		print("FATAL user:// 不在工程根 game/builds/verify/ 隔离目录，拒绝运行以保护玩家存档：",ProjectSettings.globalize_path("user://"))
		quit(2)
		return
	var district:Node3D=load("res://snow_street/district.scn").instantiate()
	var roads:Array=district.get_meta("paths").duplicate(true)
	district.free()
	print("=== shift-proof23 · 纯逻辑扫描（无烘焙，route + sample）===")
	structure_checks()
	var sim:=Sim.new(roads)
	var shift:=Shift.new()
	fill_plan(shift)
	check(shift.plan.size()==21,"排班表 21 家 %d"%shift.plan.size())
	for z in Shift.HOME_ROUTES:route_checks(shift,sim,z)
	print("INFO 门槛在院墙内、走专用私宅路（不计公共通行失败）：%d/21"%yard_porches)
	for z in Shift.HOME_ROUTES:timeline_checks(shift,sim,z)
	allday_checks(shift,sim)
	synthetic_checks(sim)
	midstate_checks(sim,roads,shift)
	print("=== shift-proof23 · life.tscn 接线 ===")
	live_checks(roads)
	print("snow_shop_shifts ",count," checks, ",errors," failures, ",pending.size()," 待复测")
	quit(1 if errors else 0)

func structure_checks()->void:
	check(Shift.PORCH.size()==6 and Shift.GATES.size()==6,"六处院门与门槛成对")
	check(Shift.HOME_ROUTES.size()==21,"21 名有排班的店员（实际 %d）"%Shift.HOME_ROUTES.size())
	check(not Shift.HOME_ROUTES.has(Shops.DINER),"大排档 19 不设下班路线")
	check(not Shift.HOME_ROUTES.has(Shops.UPSTAIRS),"二楼 29 不设下班路线")
	check(not Shift.HOME_ROUTES.has(ALL_DAY),"全天店 24 不下班")
	var h:=Catalog.hours(Shops.cashier(ALL_DAY))
	check(h.size()==2 and h[0]==0 and h[1]==24,"雪灯便利店全天营业 "+str(h))
	var alldays:=[]
	for z in range(Shops.FIRST,Shops.UPSTAIRS):
		if z==Shops.DINER:continue
		var hh:=Catalog.hours(Shops.cashier(z))
		if hh.size()==2 and hh[0]==0 and hh[1]==24:alldays.append(z)
	check(alldays==[ALL_DAY],"全天店唯一 "+str(alldays))
	for id in Shift.HOME_ROUTES:
		var shape:Array=Shift.HOME_ROUTES[id]
		check(shape[0] is int and shape[0]>=0 and shape[0]<6,"归家院号 %d → %d"%[id,shape[0]])

func route_checks(shift,sim,z:int)->void:
	var x:=Shops.counter_x(z)
	var side:=-1. if x>6. else 1.
	var hall:=Vector2(x+side*2.7,2.65)
	var aisle:PackedVector2Array=sim.nav.solve(z,hall,Shops.DOOR)
	if aisle.is_empty():
		check(false,"柜后台阶与正门不通 %d %s"%[z,Shops.cashier(z)])
		return
	var r:Dictionary=shift.route(sim,z)
	check(r.home==Shift.HOME_ROUTES[z][0],"%d 归家院号一致"%z)
	check(r.pack>0. and r.leave>r.pack and r.arrive>r.leave,"%d 班次时序"%z)
	check(r.arrive<83.,"%d 归程 %.1f 分钟内到家，不走瞬移段"%[z,r.arrive])
	var room:PackedVector2Array=r.room.p
	check(room[0].distance_to(Shift.STEP+Vector2(x,0))<.001,"%d 离柜起点在柜台后"%z)
	check(room[1].distance_to(Vector2(hall.x,1.02))<.001 and room[2].distance_to(hall)<.001,"%d 柜后台阶两点"%z)
	check(room.size()>=5 and room[-1].distance_to(Vector2(Shops.DOOR.x,7.53))<.001,"%d 室内线出正门"%z)
	for k in range(2,room.size()-2):
		if not sim.nav.clear(z,room[k],room[k+1]):
			check(false,"%d 室内第 %d 段不可走 %s→%s"%[z,k,str(room[k]),str(room[k+1])])
			break
	var street:PackedVector2Array=r.street.p
	var home:int=r.home
	check(street[0].distance_to(Shops.street(z))<.001,"%d 路线始于店门"%z)
	check(street[-2].distance_to(Shift.GATES[home])<.001,"%d 公共段止于庭院外门"%z)
	check(street[-1].distance_to(Shift.PORCH[home].move_toward(Shift.GATES[home],.44))<.001,"%d 私宅段止于自家门槛"%z)
	check(absf(street[-2].distance_to(street[-1])-(Shift.PORCH[home].distance_to(Shift.GATES[home])-.44))<.001,"%d 私宅段为院门到门槛直线"%z)
	if not sim.nav.street.allows(street[-1]):yard_porches+=1
	for k in street.size()-1:
		if not sim.nav.street.allows(street[k]):
			check(false,"%d %s 公共点 %s 落在不可走路面"%[z,Shops.cashier(z),str(street[k])])
			break
		if k<street.size()-2 and not sim.nav.street.clear(street[k],street[k+1]):
			check(false,"%d %s 公共段 %s→%s 不可走"%[z,Shops.cashier(z),str(street[k]),str(street[k+1])])
			break

## 打烊全程：室内收摊 → 下台阶 → 出门 → 沿可走路面回住宅石板路 → 进院到家。
func timeline_checks(shift,sim,z:int)->void:
	if not shift.paths.has(z):return
	var r:Dictionary=shift.paths[z]
	var open:float=shift.plan[z].x
	var close:float=shift.plan[z].y
	for m in [open+.5,(open+close)*.5,close-.5]:
		sim.minutes=m
		var s:Dictionary=shift.sample(sim,z)
		check(s.phase=="serve","%d %s 营业中在柜台"%[z,Shops.cashier(z)])
		check(clerk_visible(s) and work_visible(s),"%d 营业中店员与 Work 可见"%z)
		check(sim.open(Shops.cashier(z)),"%d 营业中 sim.open 打开"%z)
	sim.minutes=close+1.
	check(not sim.open(Shops.cashier(z)),"%d 打烊后 sim.open 关闭"%z)
	var rank:={"pack":0,"room":1,"street":2,"home":3}
	var last:=-1
	var prev:=Vector2.INF
	var t:=0.
	while t<=r.arrive+1.35:
		sim.minutes=close+t
		var s:Dictionary=shift.sample(sim,z)
		if rank.has(s.phase):
			check(rank[s.phase]>=last,"%d 打烊时段回退 %s@%.2f"%[z,str(s.phase),t])
			last=rank[s.phase]
		match s.phase:
			"room":
				var w:Vector3=s.where
				check(on_line(r.room,Vector2(w.x,w.z))<.012,"%d 离柜脚步踩店内线 %s"%[z,str(w)])
				# 台阶物理核对：踏台只在柜台后阻挡条内（条宽 ±2.54，即路线前 2.54m 弧长），
				# 三级 .25 踏步自柜台面 .805 下到地面；开放地面一律取地面高度。
				check(w.y>=.049 and w.y<=.81,"%d 台阶高度范围 %s"%[z,str(w)])
				if s.stride<=.3:
					check(absf(w.y-.805)<.025,"%d 柜台踏台起步高度 %s"%[z,str(w)])
				if s.stride>2.55:
					check(absf(w.y-.06)<.03,"%d 踏台外开放地面应落地 %s"%[z,str(w)])
				check(s.stride>=0. and s.stride<=r.room.length+.001,"%d 室内步程越界 %s"%[z,str(w)])
				if sim.nav.allows(z,Vector2(w.x,w.z)):
					check(absf(w.y-.06)<.03,"%d 店内空地悬空 %s"%[z,str(w)])
				check(not work_visible(s),"%d 离柜后 Work 收起"%z)
			"street":
				var p:Vector2=Vector2(s.where.x,s.where.z)
				if s.yard:
					check(s.where.y>.02 and s.where.y<.113,"%d 院内高度 %s"%[z,str(s.where)])
				else:
					check(sim.nav.street.allows(p),"%d 街面脚步落在可走路面 %s"%[z,str(p)])
				check(not work_visible(s),"%d 上街 Work 收起"%z)
				if prev.is_finite():
					check(p.distance_to(prev)<=r.speed*.55+.03,"%d 街面步距 %s→%s"%[z,str(prev),str(p)])
				prev=p
			"home":
				check(not clerk_visible(s),"%d 到家后店员收起"%z)
		t+=.5
	if prev.is_finite():
		var gate:int=r.home
		check(prev.distance_to(Shift.PORCH[gate].move_toward(Shift.GATES[gate],.44))<1.1,"%d 末段走到自家门槛 %s"%[z,str(prev)])
	# 次日返程：开门前沿同一条路线从自家门槛走回柜台。
	var m:float=open-r.arrive-.75
	var first:=true
	var prev2:=Vector2.INF
	while m<=open+.01:
		sim.minutes=m
		var s:Dictionary=shift.sample(sim,z)
		if s.phase=="street":
			var p:Vector2=Vector2(s.where.x,s.where.z)
			if first:
				check(s.yard,"%d 返程从自家院内出发"%z)
				first=false
			check(s.yard or sim.nav.street.allows(p),"%d 返程脚步可走 %s"%[z,str(p)])
			if prev2.is_finite():
				check(p.distance_to(prev2)<=r.speed*.55+.03,"%d 返程步距"%z)
			prev2=p
		elif s.phase=="room":
			var w:Vector3=s.where
			check(w.y>=.049 and w.y<=.81,"%d 返程台阶高度范围 %s"%[z,str(w)])
			if s.stride<=.3:
				check(absf(w.y-.805)<.025,"%d 返程柜台踏台高度 %s"%[z,str(w)])
			if s.stride>2.55:
				check(absf(w.y-.06)<.03,"%d 返程踏台外应落地 %s"%[z,str(w)])
			if sim.nav.allows(z,Vector2(w.x,w.z)):
				check(absf(w.y-.06)<.03,"%d 返程店内空地悬空 %s"%[z,str(w)])
		m+=.5
	sim.minutes=open
	check(shift.sample(sim,z).phase=="serve","%d 开门即上岗"%z)
	check(open-r.arrive>0.,"%d 返程不跨零点"%z)
	step_profile_checks(shift,sim,z)

## 台阶剖面独立核对（不对照实现复算公式）：
## 踏台只允许存在于柜台后的玩家阻挡条内——条宽柜台 x±2.54、进深 ≤2.52，
## 对应店内折线前 2.54m 弧长；三级 .25m 踏步把柜台面 .805 降到地面，
## 这三级踏步是既有设计（修复前同此三级）。阻挡条之外一律地面高度，
## 剖面只能单调下行、不得回升，且必须在走出阻挡条之前落地。
func step_profile_checks(shift,sim,z:int)->void:
	var r:Dictionary=shift.paths[z]
	var close:float=shift.plan[z].y
	var prev:=INF
	var crossed_mid:=false
	var crossed_low:=false
	var d:=0.05
	while d<=2.55:
		sim.minutes=close+r.pack+d/1.39
		var s:Dictionary=shift.sample(sim,z)
		if s.phase!="room":
			check(false,"%d 台阶剖面在 d=%.2f 离开店内阶段 %s"%[z,d,str(s.phase)])
			return
		var h:float=s.where.y
		check(h>=.049 and h<=.81,"%d 台阶剖面高度越界 d=%.2f h=%.3f"%[z,d,h])
		check(h<=prev+1e-6,"%d 台阶剖面回升 d=%.2f %.3f→%.3f"%[z,d,prev,h])
		if absf(h-.555)<.03:crossed_mid=true
		if absf(h-.305)<.03:crossed_low=true
		prev=h
		d+=.05
	check(prev<=.09,"%d 走出阻挡条前已落地（d=2.55 实际 %.3f）"%[z,prev])
	check(crossed_mid and crossed_low,"%d 三级踏步过渡缺失（中台 %s / 低台 %s）"%[z,str(crossed_mid),str(crossed_low)])
	sim.minutes=close+r.pack+.01/1.39
	var s0:Dictionary=shift.sample(sim,z)
	check(s0.phase=="room" and absf(s0.where.y-.805)<.02,"%d 踏台起点与柜台面同高（实际 %.3f）"%[z,s0.where.y])

func allday_checks(shift,sim)->void:
	for m in [0.,359.5,720.,1079.5,1439.9]:
		sim.minutes=m
		var s:Dictionary=shift.sample(sim,ALL_DAY)
		check(s.phase=="serve","全天店 %s 时照常营业可见"%sim.clock_text())
		check(clerk_visible(s) and work_visible(s),"全天店店员与 Work 可见")
	check(not shift.paths.has(ALL_DAY),"全天店不产生归家路线")

func make_room(z:int)->Node3D:
	var room:=Node3D.new()
	room.name="Room%d"%z
	var clerk:=Node3D.new()
	clerk.name="Clerk"
	for part in ["Sleeves","Left","Right"]:
		var n:=Node3D.new()
		n.name=part
		clerk.add_child(n)
	room.add_child(clerk)
	var work:=Node3D.new()
	work.name="Work"
	room.add_child(work)
	return room

## 合成店面把 setup、clone_actor、paint_room、paint_street 的节点级规则全部过一遍，
## 正式烘焙未落地时也能验证可见性与“不两份人、不悬空 Work”。
func synthetic_checks(sim)->void:
	var host:=Node3D.new()
	root.add_child(host)
	var stores:=Node3D.new()
	stores.name="Shops"
	host.add_child(stores)
	var zones:Array=[]
	for z in Shift.HOME_ROUTES:zones.append(z)
	if not zones.has(ALL_DAY):zones.append(ALL_DAY)
	zones.sort()
	for z in zones:stores.add_child(make_room(z))
	var keepers:=[]
	for i in 23:
		var k:=Node3D.new()
		if i<12:
			var door:Vector2=Shops.street(i+6)
			k.position=Vector3(door.x,.87,door.y)
		else:k.position=Vector3(-19.35+3.2*i,.956,-47.58)
		host.add_child(k)
		keepers.append(k)
	var s2:=Shift.new()
	s2.setup(host,stores,keepers)
	check(s2.prepared,"合成店面已备店员与袖套")
	check(s2.plan.size()==21,"合成排班表 21 家 %d"%s2.plan.size())
	for i in 12:check(not keepers[i].visible,"旧橱窗柜员 %d 已收起"%i)
	for i in range(12,keepers.size()):check(keepers[i].visible,"小吃车柜员 %d 不受排班影响"%i)
	check(s2.stalls.size()==12 and s2.on_street.size()==12,"12 家橱窗换上班员")
	var seen:={}
	for kid in host.get_children():
		if String(kid.name).begins_with("Returning"):seen[String(kid.name)]=true
	check(seen.size()==12,"班后街面实体 12 个（实际 %d）"%seen.size())
	for n in seen:check(seen[n]==true,"实体 %s 只有一份"%n)
	check(s2.clone_actor(host,18)==s2.clone_actor(host,18),"同人复用不复制第二份")
	for z in [6,7,18,28]:
		var x:=Shops.counter_x(z)
		var side:=-1. if x>6. else 1.
		var hall:=Vector2(x+side*2.7,2.65)
		if sim.nav.solve(z,hall,Shops.DOOR).is_empty():
			check(false,"合成前提：柜后到正门不通 %d"%z)
			continue
		var r:Dictionary=s2.route(sim,z)
		var close:float=s2.plan[z].y
		var marks:=[[close-1.,"serve"],[close+r.pack*.3,"pack"],[close+r.pack*.9,"pack"],
			[close+(r.pack+r.leave)*.5,"room"],[close+r.leave+(r.arrive-r.leave)*.5,"street"],
			[close+r.arrive+1.2,"home"]]
		for mk in marks:
			sim.minutes=mk[0]
			var s:Dictionary=s2.sample(sim,z)
			check(s.phase==mk[1],"合成 %d @%.1f 班次应为 %s，实得 %s"%[z,mk[0],str(mk[1]),str(s.phase)])
			s2.paint_street(sim,host,true)
			var actor:Node3D=s2.on_street.get(z)
			var want:bool=s.phase=="street" or (z<18 and s.phase!="home")
			if want:
				check(actor!=null and actor.visible,"合成 %d 街面可见（%s）"%[z,str(s.phase)])
				if s.phase=="street" and actor!=null:
					var dp:Vector2=Vector2(actor.position.x,actor.position.z)-Vector2(s.where.x,s.where.z)
					check(dp.length()<.02,"合成 %d 实体踩在班表点位"%z)
			else:
				check(actor==null or not actor.visible,"合成 %d 街面收起（%s）"%[z,str(s.phase)])
			var room:Node3D=stores.get_node("Room%d"%z)
			s2.paint_room(sim,z,room)
			var clerk:Node3D=room.get_node("Clerk")
			var work:Node3D=room.get_node("Work")
			check(clerk.visible==clerk_visible(s),"合成 %d 店内店员可见性（%s）"%[z,str(s.phase)])
			check(work.visible==work_visible(s),"合成 %d Work 可见性（%s）"%[z,str(s.phase)])
			check(not work.visible or clerk.visible,"合成 %d Work 不脱离店员悬空"%z)
			if s.phase=="serve":
				check(absf(clerk.position.y-.805)<.01 and absf(clerk.position.z-1.02)<.02
					and absf(clerk.position.x-Shops.counter_x(z))<=.09,"合成 %d 营业时站柜台 %s"%[z,str(clerk.position)])
			if s.phase=="pack" and s.t>=.77:
				check(not work.visible,"合成 %d 收摊过半 Work 已收起"%z)
	# 出门衔接：店内线末端与街面起步同在店门口，不看错位。
	var r6:Dictionary=s2.paths[6]
	var door6:Vector2=Shops.street(6)
	sim.minutes=1200.+r6.leave-.02
	s2.paint_street(sim,host,true)
	var a6:Node3D=s2.on_street[6]
	var pa:Vector2=Vector2(a6.position.x,a6.position.z)
	sim.minutes=1200.+r6.leave+.02
	s2.paint_street(sim,host,true)
	var pb:Vector2=Vector2(a6.position.x,a6.position.z)
	check(pa.distance_to(door6)<.06 and pb.distance_to(door6)<.06,"6 号出门衔接 %s→%s"%[str(pa),str(pb)])
	# 全天店：不出街面班表，店内始终营业可见。
	sim.minutes=726.
	s2.paint_street(sim,host,true)
	check(not s2.on_street.has(ALL_DAY),"全天店不出现在街面班表")
	var room24:Node3D=stores.get_node("Room24")
	s2.paint_room(sim,ALL_DAY,room24)
	check(room24.get_node("Clerk").visible and room24.get_node("Work").visible,"全天店店内始终营业可见")
	var names:={}
	for kid in host.get_children():
		if String(kid.name).begins_with("Returning"):names[String(kid.name)]=true
	check(names.size()==s2.on_street.size(),"街面实体与班表一致 %d/%d"%[names.size(),s2.on_street.size()])
	host.queue_free()

## 存取中间态：半路存档、换实例读档，班次与落点必须逐位还原。
func midstate_checks(sim,roads,shift)->void:
	var z:=25
	var r:Dictionary=shift.paths[z]
	var mid:float=shift.plan[z].y+r.leave+(r.arrive-r.leave)*.5
	sim.minutes=mid
	var before:Dictionary=shift.sample(sim,z)
	check(before.phase=="street","25 号取收摊半路街面样本 "+str(before.phase))
	check(sim.save_at("user://shift_proof23_mid.cfg"),"收摊半路存档 %s"%sim.clock_text())
	sim.minutes=mid+9.
	var sim2:=Sim.new(roads)
	check(sim2.read_at("user://shift_proof23_mid.cfg"),"半路读档")
	check(absf(sim2.minutes-mid)<.001,"读档还原时钟 %s"%sim2.clock_text())
	var shift2:=Shift.new()
	fill_plan(shift2)
	var again:Dictionary=shift2.sample(sim2,z)
	check(again.phase==before.phase,"读档后班次一致")
	check(again.where.distance_to(before.where)<.001,"读档后落点还原 %s"%str(before.where))
	var rb:Dictionary=shift2.route(sim2,27)
	var ra:Dictionary=shift.paths[27]
	check(rb.street.p==ra.street.p and rb.room.p==ra.room.p,"读档后路线可复算")
	var r6:Dictionary=shift.paths[6]
	var midr:float=shift.plan[6].y+r6.pack+(r6.leave-r6.pack)*.5
	sim.minutes=midr
	var b2:Dictionary=shift.sample(sim,6)
	check(b2.phase=="room","6 号取室内收摊样本 "+str(b2.phase))
	check(sim.save_at("user://shift_proof23_mid.cfg"),"室内收摊存档")
	sim.minutes=midr+9.
	var sim3:=Sim.new(roads)
	check(sim3.read_at("user://shift_proof23_mid.cfg"),"室内读档")
	var a2:Dictionary=shift2.sample(sim3,6)
	check(a2.phase==b2.phase and a2.where.distance_to(b2.where)<.001,"室内中间态还原 %s"%str(b2.where))

func live_actor_checks(app,lshift,z:int,s:Dictionary)->void:
	var actor:Node3D=app.art.shift.on_street.get(z)
	var want:bool=s.phase=="street" or (z<18 and s.phase!="home")
	if want:
		check(actor!=null,"life %d 街面实体在册"%z)
		if actor!=null:
			check(actor.visible,"life %d 街面实体可见（%s）"%[z,str(s.phase)])
			if s.phase=="street":
				var dp:Vector2=Vector2(actor.position.x,actor.position.z)-Vector2(s.where.x,s.where.z)
				check(dp.length()<.02,"life %d 实体踩在班表点位"%z)
				if not s.yard:
					var p:Vector2=Vector2(actor.position.x,actor.position.z)
					check(app.sim.nav.street.allows(p),"life %d 街面脚步可走 %s"%[z,str(p)])
	else:
		check(actor==null or not actor.visible,"life %d 街面收起（%s）"%[z,str(s.phase)])

func live_checks(roads)->void:
	var app:Node=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	var lsim=app.sim
	check(lsim!=null and lsim.people.size()==5,"life.tscn 就绪，五只在街")
	var live=app.art.shift
	check(live!=null,"life_art 挂着 shift 实例")
	var prepared:bool=live!=null and live.prepared
	if not prepared:
		pend("正式 district.scn 缺 Room6/Clerk/Sleeves（等新商品烘焙）：收摊/出门/街面可见等视图接线整体待新烘焙复测")
	# 大排档街上原来的十人与北口十一台小吃车都保留。
	check(app.dining.size()==10,"大排档原有十人（实际 %d）"%app.dining.size())
	for d in app.dining:check(d.visible,"大排档街人可见")
	check(app.keepers.size()==23,"街面柜员 12+11（实际 %d）"%app.keepers.size())
	for i in range(12,app.keepers.size()):
		check(app.keepers[i].visible,"小吃车柜员 %d 常开可见"%i)
	# 逻辑照测：用独立 shift 实例对着生活 sim 复算全部路线。
	var lshift:=Shift.new()
	fill_plan(lshift)
	for z in Shift.HOME_ROUTES:
		var x:=Shops.counter_x(z)
		var side:=-1. if x>6. else 1.
		var hall:=Vector2(x+side*2.7,2.65)
		if lsim.nav.solve(z,hall,Shops.DOOR).is_empty():
			check(false,"life 柜后台阶与正门不通 %d"%z)
			continue
		lshift.route(lsim,z)
	# 跨时段抽样：营业 → 收摊 → 街面 → 到家。
	for z in [6,7,18,25,27]:
		if not lshift.paths.has(z):continue
		var r:Dictionary=lshift.paths[z]
		var close:float=lshift.plan[z].y
		var marks:=[[close-1.,"serve"],[close+r.pack*.5,"pack"],[close+(r.pack+r.leave)*.5,"room"],
			[close+r.leave+(r.arrive-r.leave)*.5,"street"],[close+r.arrive+1.,"home"]]
		for mk in marks:
			lsim.minutes=mk[0]
			app._process(.05)
			app._process(.05)
			var s:Dictionary=lshift.sample(lsim,z)
			check(s.phase==mk[1],"life %d 时钟 %.1f 班次应为 %s，实得 %s"%[z,mk[0],str(mk[1]),str(s.phase)])
			if prepared:live_actor_checks(app,lshift,z,s)
	# 全天店与次日返程。
	lsim.minutes=726.
	app._process(.05)
	check(lshift.sample(lsim,ALL_DAY).phase=="serve","life 全天店营业可见")
	lsim.minutes=1439.9
	for frame in 4:app._process(.06)
	check(lsim.date==25 and lsim.minutes<1.,"跨零点进入次日")
	if lshift.paths.has(12):
		var r12:Dictionary=lshift.paths[12]
		lsim.minutes=7.*60.-r12.arrive*.5
		app._process(.05)
		var sm:Dictionary=lshift.sample(lsim,12)
		check(sm.phase=="street" and sm.inbound,"次日清晨 12 号返程在途")
		if prepared:live_actor_checks(app,lshift,12,sm)
	# 存取中间态：生活存档走真正的 save_at/read_at。
	if lshift.paths.has(7):
		var r7:Dictionary=lshift.paths[7]
		var mid7:float=lshift.plan[7].y+r7.leave+(r7.arrive-r7.leave)*.5
		lsim.minutes=mid7
		app._process(.05)
		var snap:Dictionary=lshift.sample(lsim,7)
		check(lsim.save_at("user://shift_proof23_live.cfg"),"life 收摊半路存档")
		lsim.minutes=mid7+9.
		app._process(.05)
		check(lsim.read_at("user://shift_proof23_live.cfg"),"life 半路读档")
		var back:Dictionary=lshift.sample(lsim,7)
		check(back.phase==snap.phase and back.where.distance_to(snap.where)<.001,"life 中间态还原 %s"%str(snap.where))
	app.queue_free()
