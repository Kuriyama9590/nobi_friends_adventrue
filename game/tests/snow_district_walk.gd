extends SceneTree
## 07 雪灯电玩城 · 通行核验（纯逻辑实走，非图形）
## 本单仅有的两个产出：本脚本与 game/builds/verify/north-window/07通行核验.md。
##
## 覆盖（对照派单）：
## 1. 只取 district.scn 的 paths 元数据（不加载、不查看任何图片），确认新增广场矩形
##    [-63.55,-50.70,-34.45,-42.9] 已生效、原有可走范围保留（旧地点逐点可走）。
## 2. 逐逻辑帧调用 life_state.gd 的 sim.update，用 sim.visit 驱动五只：
##    初始家门直达双鼓舞台再返回 → 旧宅出来 → 家门口 → 商店街 → 北口(-49,-35) → 电玩城广场 →
##    南门传送 → 4 层（电玩城/抓娃娃/气垫球/合影亭/兑换台）→ 楼梯上 5 层（双鼓舞台/观景窗）→
##    楼梯下 4 层 → 电梯 visit("二楼电梯")/visit("一楼电梯") 双向 → 分队跨层 →
##    Plan.PLACES 全量独立实走（含便利店、街面各点）→ 玄关回家。
## 3. 逐帧校验：逐段不越界（nav.clear）、同区无瞬移、五只始终在合法位置（nav.allows）、
##    楼梯单程有限（>6 秒即失败）、失败提示不静默（扫 sim.message 关键词）、队列限时清空。
##
## 执行（PowerShell，仓库根目录；纯后台无窗无声，不读写玩家进度）：
##   [Console]::OutputEncoding=[System.Text.Encoding]::UTF8
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/userdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/snow_district_walk.gd
## 退出码：0=本轮所测全部通过；1=存在失败。
## 若 home_plan 尚未接线区 4/5（ready=false），主线与楼梯电梯段跳过并在 SUMMARY 输出
## PENDING；Plan.PLACES 全量实走对已接线区域照常执行，等另单接线后用同一命令复跑。

const Sim=preload("res://snow_street/life_state.gd")
const House=Sim.Plan
const Walk=preload("res://snow_street/walk.gd")

## 派单给定坐标契约：室内 (X,Z)=局部(u,v)+(-64,-73)，地面 Y 4层=0.06、5层=5.06；
## 外部三处与街同坐标系（出门落点/旧停靠点，见 docs/圣诞小屋/街区外景/07雪灯电玩城.md）。
const CONTRACT:={
	"电玩城广场":[0,-49.,-48.],"街角歇脚处":[0,-24.5,-37.],"静雪花园":[0,46.5,-37.],
	"电玩城":[4,-49.,-54.],"抓娃娃":[4,-60.18,-62.2],"气垫球":[4,-52.,-67.05],
	"合影亭":[4,-60.,-56.],"兑换台":[4,-60.,-67.85],"上楼":[4,-37.5,-58.9],"一楼电梯":[4,-38.,-56.55],
	"双鼓舞台":[5,-49.,-64.6],"练习鼓":[5,-59.55,-66.4],"选曲台":[5,-60.,-58.05],
	"观景窗":[5,-48.,-53.4],"下楼":[5,-35.4,-58.9],"二楼电梯":[5,-38.,-56.55]}
## 触发换层的地点：到达后所在区可以是本层或对面层，取决于接线的实现方式。
const TRIGGERS:={"上楼":[4,5],"下楼":[5,4],"一楼电梯":[4,5],"二楼电梯":[5,4],"楼梯":[1,2]}
const NEW_RECT:=[-63.55,-50.70,-34.45,-42.9]
const NORTH_GATE:=Vector2(-49,-35)
const GROUND_Y:={4:.06,5:5.06}
const FAIL_WORDS:=["去不了这里","没有落脚处","待办已满","已打烊","已停下"]

var checks:=0
var errors:=0
var sim:Sim
var teleports:PackedStringArray=[]
var sweep_lines:PackedStringArray=[]
var flips:Dictionary={}
var ready:=false

func _initialize()->void:
	_run.call_deferred()

func fail(label:String)->void:
	errors+=1
	if errors<=400:print("FAIL ",label)

func expect(cond:bool,label:String)->bool:
	checks+=1
	if not cond:fail(label)
	return cond

func _same_rect(r:Variant,ref:Array)->bool:
	if not r is Array or r.size()<4:return false
	for i in 4:
		if absf(float(r[i])-ref[i])>.005:return false
	return true

func _run()->void:
	print("== 07 通行核验 开始 godot=",Engine.get_version_info()["string"]," ==")
	# —— 阶段 0：district.scn paths 元数据与步行层探针 ——
	var district:Node=load("res://snow_street/district.scn").instantiate()
	if not district.has_meta("paths"):
		fail("district.scn 缺少 paths 元数据")
		print("SUMMARY checks=",checks," errors=",errors," ready=false PENDING_paths")
		quit(1)
		return
	var paths:Array=district.get_meta("paths")
	district.free()
	expect(paths is Array and not paths.is_empty(),"paths 元数据非空")
	print("RECT_COUNT ",paths.size())
	for r in paths:print("RECT ",r[0]," ",r[1]," ",r[2]," ",r[3])
	var has_new:=false
	for r in paths:
		if _same_rect(r,NEW_RECT):has_new=true
	expect(has_new,"新增广场矩形 %s 已在 paths"%str(NEW_RECT))
	var walk=Walk.new(paths)
	var probes:=[[Vector2(-49,-48),"电玩城广场"],[Vector2(-49,-50.35),"南门街侧"],[NORTH_GATE,"商店街北口"],
		[Vector2(-49,12),"商店街"],[Vector2(-49,-9),"灯笼广场"],[Vector2(14,21.85),"家门口"],
		[Vector2(-51,33.2),"便利店"],[Vector2(-24.5,-37),"街角歇脚处"],[Vector2(46.5,-37),"静雪花园"],
		[Vector2(6,57.25),"听雪亭"],[Vector2(81,23),"雪灯桥"],[Vector2(47,33.8),"奶茶店"],[Vector2(-37,52.6),"雪场"]]
	for probe in probes:
		expect(walk.allows(probe[0]),"步行层可走 %s %s"%[str(probe[1]),str(probe[0])])
	# —— 组建纯逻辑 sim（不进主场景、不渲染）——
	sim=Sim.new(paths)
	expect(sim.people.size()==5,"五只齐备")
	verify_all_legal("初始")
	print("PLACES_COUNT ",House.PLACES.size())
	for key in House.PLACES:
		var loc:Array=House.PLACES[key]
		print("PLACE ",loc[0]," ",key," ",loc[1]," ",loc[2])
	# —— 就绪探针：home_plan 区 4/5 与外街路由是否已接线 ——
	ready=true
	for key in CONTRACT:
		if not House.PLACES.has(key):
			ready=false
			print("PROBE 缺地点 ",key)
	if House.BOUNDS.size()<6 or House.BLOCKS.size()<6:
		ready=false
		print("PROBE BOUNDS/BLOCKS 未扩到区4/5 size=",House.BOUNDS.size(),"/",House.BLOCKS.size())
	var route:PackedVector2Array=sim.nav.solve(0,Vector2(14,21.85),Vector2(-49,-48))
	if route.is_empty():
		ready=false
		print("PROBE 外街路由 家门口→广场 为空（寻路网格未覆盖新区或矩形未连通）")
	else:
		print("PROBE 外街路由 家门口→广场 节点=",route.size())
	if ready:
		for key in CONTRACT:
			var c:Array=CONTRACT[key]
			var loc:Array=House.PLACES[key]
			expect(loc[0]==c[0] and absf(loc[1]-c[1])<.01 and absf(loc[2]-c[2])<.01,
				"坐标契约 %s 期望区%d (%.2f, %.2f) 实得 %s"%[key,c[0],c[1],c[2],str(loc)])
			expect(sim.nav.allows(loc[0],Vector2(loc[1],loc[2])),"落点可走 "+key)
	print("PROBE ready=",ready)
	# —— 阶段 1：旧宅出来、分队旧区、集合（始终执行）——
	if ready:
		direct_stage()
	house_out()
	old_split()
	# —— 阶段 2~4：07 主线与分队跨层（接线就绪才执行）；全量实走始终执行，
	#    已接线区域逐点实走，未接线区域记录待复跑 ——
	if ready:
		main_line()
		split_cross_floor()
	else:
		print("PENDING home_plan 区4/5 未接线：主线、楼梯电梯与新区实走待复跑")
	sweep_all()
	# —— 阶段 5：回家 ——
	go_home()
	print("TELEPORT_LIST ",teleports.size())
	for t in teleports:print("TELEPORT ",t)
	print("SWEEP_LIST ",sweep_lines.size())
	for s in sweep_lines:print("SWEEP ",s)
	print("FINAL_POS ",_final_text())
	var tail:="" if ready else " PENDING_4_5"
	print("SUMMARY checks=",checks," errors=",errors," ready=",ready,tail)
	quit(1 if errors>0 else 0)

## 直达用例：不设中途点，从游戏初始出生点（家门，区0）一次性实走到双鼓舞台（区5），再返回家门。
func direct_stage()->void:
	for k in 5:
		expect(sim.people[k].zone==0 and sim.people[k].p.distance_to(Vector2(10,22.75))<2.6,
			"直达用例起点 %d 应在初始出生点 区%d %s"%[k,sim.people[k].zone,str(sim.people[k].p)])
	sim.visit("双鼓舞台")
	run_frames("直达·去双鼓舞台")
	verify_zone_all(5,"直达·去双鼓舞台")
	_expect_leader_at("双鼓舞台","直达·去双鼓舞台")
	expect(int(flips.get("0>4",0))>=1,"直达去程应经南门区0→区4 实得 %s"%str(flips))
	expect(int(flips.get("4>5",0))>=1,"直达去程应经楼梯区4→区5 实得 %s"%str(flips))
	sim.visit("家门口")
	run_frames("直达·返回家门")
	verify_zone_all(0,"直达·返回家门")
	_expect_leader_at("家门口","直达·返回家门")
	expect(int(flips.get("5>4",0))>=1,"直达返程应经楼梯区5→区4 实得 %s"%str(flips))
	expect(int(flips.get("4>0",0))>=1,"直达返程应经南门区4→区0 实得 %s"%str(flips))

## 旧家里出来：全体先进玄关（屋内），再全体回到家门口（街面）。
func house_out()->void:
	sim.select(0)
	sim.visit("玄关")
	run_frames("旧宅·进玄关")
	verify_zone_all(1,"旧宅·进玄关")
	sim.visit("家门口")
	run_frames("旧宅·出到家门口")
	verify_team_at("家门口","旧宅·出到家门口")

## 旧区分队：三队同时去便利店、听雪亭、雪场，再集合。
func old_split()->void:
	sim.choose_preset(1)
	expect(sim.valid_groups(sim.teams),"旧区分队编组合法")
	sim.select(0)
	sim.visit("便利店")
	sim.select(2)
	sim.visit("听雪亭")
	sim.select(4)
	sim.visit("雪场")
	run_frames("旧区·分队")
	_expect_leader_at("便利店","旧区·分队",0)
	_expect_leader_at("听雪亭","旧区·分队",2)
	_expect_leader_at("雪场","旧区·分队",4)
	verify_all_legal("旧区·分队")
	sim.select(0)
	sim.gather()
	run_frames("旧区·集合")
	for i in 5:expect(sim.nearby(i,sim.selected),"旧区集合 %d"%i)

## 07 主线：全体从家门口经商店街、北口、广场、南门进电玩城，4 层各点，
## 楼梯上 5 层、双鼓舞台、观景窗，楼梯下 4 层，电梯双向。
func main_line()->void:
	sim.visit("商店街")
	run_frames("主线·商店街")
	verify_team_at("商店街","主线·商店街")
	if House.PLACES.has("北口"):
		sim.visit("北口")
	else:
		sim.order(0,NORTH_GATE,"北口")
	run_frames("主线·北口")
	var lead:Dictionary=sim.actor()
	expect(lead.zone==0 and lead.p.distance_to(NORTH_GATE)<.6,"主线·北口落点 区%d %s"%[lead.zone,str(lead.p)])
	sim.visit("电玩城广场")
	run_frames("主线·广场")
	verify_team_at("电玩城广场","主线·广场")
	sim.visit("电玩城")
	run_frames("主线·南门进店")
	verify_zone_all(4,"主线·南门进店")
	for spot in ["抓娃娃","气垫球","合影亭","兑换台"]:
		sim.visit(spot)
		run_frames("主线·"+spot)
		verify_team_at(spot,"主线·"+spot)
	sim.visit("电玩城")
	run_frames("主线·回中庭")
	verify_team_at("电玩城","主线·回中庭")
	sim.visit("上楼")
	run_frames("主线·楼梯上5层")
	verify_zone_all(5,"主线·楼梯上5层")
	sim.visit("双鼓舞台")
	run_frames("主线·双鼓舞台")
	verify_team_at("双鼓舞台","主线·双鼓舞台")
	sim.visit("观景窗")
	run_frames("主线·观景窗")
	verify_team_at("观景窗","主线·观景窗")
	sim.visit("下楼")
	run_frames("主线·楼梯下4层")
	verify_zone_all(4,"主线·楼梯下4层")
	sim.visit("二楼电梯")
	run_frames("主线·电梯上5层")
	verify_zone_all(5,"主线·电梯上5层")
	sim.visit("一楼电梯")
	run_frames("主线·电梯下4层")
	verify_zone_all(4,"主线·电梯下4层")

## 分队跨层：两队进店（4 层、5 层），一只留在广场，随后集合。
func split_cross_floor()->void:
	sim.choose_preset(1)
	expect(sim.valid_groups(sim.teams),"跨层分队编组合法")
	sim.select(0)
	sim.visit("电玩城")
	sim.select(2)
	sim.visit("双鼓舞台")
	sim.select(4)
	sim.visit("电玩城广场")
	run_frames("跨层·分队")
	_expect_leader_at("电玩城","跨层·分队",0)
	_expect_leader_at("双鼓舞台","跨层·分队",2)
	_expect_leader_at("电玩城广场","跨层·分队",4)
	verify_all_legal("跨层·分队")
	sim.select(4)
	sim.gather()
	run_frames("跨层·集合")

## Plan.PLACES 全量独立实走：区号升序逐个 solo 实走，五只轮换领队。
func sweep_all()->void:
	sim.choose_preset(0)
	var order:Array=[]
	var ix:=0
	for key in House.PLACES:
		order.append([House.PLACES[key][0],ix,key])
		ix+=1
	order.sort_custom(func(x,y):return x[0]<y[0] or (x[0]==y[0] and x[1]<y[1]))
	var hero_ix:=0
	for entry in order:
		var key:String=entry[2]
		var zone:int=entry[0]
		if zone>=House.BOUNDS.size():
			expect(false,"实走跳过未接线区%d：%s"%[zone,key])
			continue
		var hero:int=hero_ix%5
		hero_ix+=1
		sim.select(hero)
		sim.cancel()
		var pre_zone:int=sim.people[hero].zone
		var loc:Array=House.PLACES[key]
		var goal:=Vector2(loc[1],loc[2])
		sim.visit(key,false,"","",0.,true)
		if sim.people[hero].tasks.is_empty():
			var near:bool=sim.people[hero].zone==zone and sim.people[hero].p.distance_to(goal)<.3
			if not near:
				expect(false,"实走未入队 %s %s"%[key,sim.message])
				sweep_lines.append("未入队 %s"%key)
				continue
		run_frames("实走·"+key)
		var a:Dictionary=sim.people[hero]
		var good:=true
		if TRIGGERS.has(key):
			var pair:Array=TRIGGERS[key]
			if a.zone!=pair[0] and a.zone!=pair[1]:good=false
		elif a.zone!=zone or a.p.distance_to(goal)>.6:
			good=false
		for other in 5:
			if not sim.nav.allows(sim.people[other].zone,sim.people[other].p):good=false
		expect(good,"实走落点 %s 区%d %s 期望区%d %s"%[key,a.zone,str(a.p),zone,str(goal)])
		sweep_lines.append("%s 区%d→区%d 距%.2f"%[key,pre_zone,a.zone,a.p.distance_to(goal)])

## 回家：集合后经玄关进屋，到客厅收尾（不读写任何存档）。
func go_home()->void:
	sim.select(0)
	sim.gather()
	run_frames("回家·集合")
	sim.visit("玄关")
	run_frames("回家·进玄关")
	verify_zone_all(1,"回家·进玄关")
	sim.visit("客厅")
	run_frames("回家·到客厅")
	verify_team_at("客厅","回家·到客厅")

## 逐逻辑帧推进并逐帧校验。返回队列是否清空。
func run_frames(phase:String,max_frames:=2600)->bool:
	flips={}
	var prev:=[]
	for k in 5:prev.append([sim.people[k].p,sim.people[k].zone])
	var stair_t:=[0.,0.,0.,0.,0.]
	var last_msg:String=sim.message
	var stalled:=0
	var finished:=false
	for n in max_frames:
		sim.update(.08,Vector2.ZERO,true)
		var active:=false
		for k in 5:
			var a:Dictionary=sim.people[k]
			var b:Array=prev[k]
			checks+=1
			if not sim.nav.allows(a.zone,a.p):
				fail("%s 五只%d 越界落点 区%d %s"%[phase,k,a.zone,str(a.p)])
			elif a.zone==b[1]:
				checks+=1
				if not sim.nav.clear(a.zone,b[0],a.p):
					fail("%s 五只%d 逐段越界 区%d %s→%s"%[phase,k,a.zone,str(b[0]),str(a.p)])
				checks+=1
				var jump:float=b[0].distance_to(a.p)
				if jump>1.2:
					fail("%s 五只%d 同区瞬移 %.2f米 %s→%s"%[phase,k,jump,str(b[0]),str(a.p)])
			else:
				checks+=1
				if not sim.nav.allows(b[1],b[0]):
					fail("%s 五只%d 离区前位置非法 区%d %s"%[phase,k,b[1],str(b[0])])
				var flip_key:String="%d>%d"%[b[1],a.zone]
				flips[flip_key]=int(flips.get(flip_key,0))+1
				if teleports.size()<40:
					teleports.append("%s 五%d 区%d%s→区%d%s"%[phase,k,b[1],str(b[0]),a.zone,str(a.p)])
			if a.stair>=0.:
				stair_t[k]+=.08
				active=true
				checks+=1
				if stair_t[k]>6.0:
					fail("%s 五只%d 楼梯单程超过6秒"%[phase,k])
					stair_t[k]=0.
			else:
				stair_t[k]=0.
			if a.zone!=b[1] or a.p.distance_to(b[0])>.0004:active=true
			if not a.tasks.is_empty() and (a.remaining>0. or a.busy!=""):active=true
			prev[k]=[a.p,a.zone]
		if sim.message!=last_msg:
			last_msg=sim.message
			for word in FAIL_WORDS:
				checks+=1
				if sim.message.contains(word):
					fail("%s 失败提示「%s」：%s"%[phase,word,sim.message])
		if active:stalled=0
		else:
			stalled+=1
			if stalled>150:
				fail("%s 停滞超过150帧"%phase)
				break
		var idle:=true
		for a2 in sim.people:
			if not a2.tasks.is_empty():
				idle=false
				break
		if idle:
			finished=true
			break
	if not finished:fail(phase+" 队列在%d帧内未清空"%max_frames)
	var end_line:=PackedStringArray()
	for k in 5:
		var a:Dictionary=sim.people[k]
		end_line.append("%d:区%d%s任务%d"%[k,a.zone,str(a.p),a.tasks.size()])
	print("STATE ",phase," | "," ".join(end_line)," | 消息=",sim.message," | 区切换=",str(flips))
	return finished

## 五只全部处于指定区，且位置合法、4/5 层地面高程符合契约。
func verify_zone_all(zone:int,phase:String)->void:
	for k in 5:
		var a:Dictionary=sim.people[k]
		expect(a.zone==zone,"%s 五只%d 应在区%d 实在区%d"%[phase,k,zone,a.zone])
	verify_all_legal(phase)

## 领队落到地点原点，五只位置合法。
func verify_team_at(place:String,phase:String)->void:
	_expect_leader_at(place,phase)
	verify_all_legal(phase)

func _expect_leader_at(place:String,phase:String,hero:=-1)->void:
	var loc:Array=House.PLACES[place]
	var goal:=Vector2(loc[1],loc[2])
	var who:int=sim.selected if hero<0 else hero
	var lead:Dictionary=sim.people[who]
	expect(lead.zone==loc[0] and lead.p.distance_to(goal)<.6,
		"%s 领队未到位 %s %s 区%d %s 距%.2f"%[phase,place,Sim.HEROES[who],lead.zone,str(lead.p),lead.p.distance_to(goal)])

## 五只位置合法 + 区4/5 地面高程按契约（0.06 / 5.06）核对。
func verify_all_legal(phase:String)->void:
	for k in 5:
		var a:Dictionary=sim.people[k]
		expect(sim.nav.allows(a.zone,a.p),"%s 五只%d 位置越界 区%d %s"%[phase,k,a.zone,str(a.p)])
		if a.zone in GROUND_Y and a.stair<0.:
			var want:float=GROUND_Y[a.zone]
			var got:float=sim.at(k).y
			expect(absf(got-want)<.004,"%s 五只%d 区%d 地面高 %.3f 期望 %.2f"%[phase,k,a.zone,got,want])

func _final_text()->String:
	var parts:=PackedStringArray()
	for k in 5:
		var a:Dictionary=sim.people[k]
		parts.append("%s=区%d%s"%[Sim.HEROES[k],a.zone,str(a.p)])
	return " ".join(parts)
