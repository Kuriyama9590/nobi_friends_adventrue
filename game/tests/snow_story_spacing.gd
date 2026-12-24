extends SceneTree
## 三段正式故事真实同行间距独立验收（独立测试员 GLM-5.3 Flash，只写本脚本，不改产品代码）。
## 接手 HY4.1 snow-linecheck25 未完成的同一份测试，重写精简；产品代码只读。
##
## 被测对象：纯逻辑 life_state.gd（Sim）× tale_routes.gd 的 POS/foot/go/arrived/travelling 语义
## （district.scn 只取 paths 元数据，instantiate 后立即 free，不启动 life.tscn）。
##
## 三段（按正式故事顺序，每段每步长从干净 sim 重跑）：
##   S1 market→milk：区16 田野集 → 区24 雪灯便利店，途经家门口过街带 y∈(24.53,29.07)。
##      信号采用 cycle.gd 的真实 24 秒周期（walk 相位 [1,8) 为行人绿灯），起步相位取 8：
##      红灯先按时间给足 17 秒再放 7 秒绿灯，之后逐周期轮转；不按「停止线是否有人」锁灯。
##      sim.north_light 每帧照 life.gd 的做法随周期写入（本三段不经过北路，仅保持真实语义）。
##      验证：领头在停止线 waiting 遇红灯、红灯期间无人进入过街带、首次过街发生在绿灯相位、
##      排队同伴靠 story_follow_yield 让行停步且不置 waiting（waiting 只允许出现在停止线）、
##      五只全部过街、同行间距与到达。
##   S2 morning→hearth：区2 卧室（morning 别名 quilt）→ 区1 壁炉，走二楼走廊并下楼。
##   S3 meal（客厅围炉集合位，落位即 Sim.PARTY）→quilt：区1 → 区2，上楼到卧室床尾。
##   S2/S3 green 恒 true：室内不经过过街带，crossing() 在区0 之外直接短路。
##
## 判定要点（对齐派单，不为绿灯放宽断言）：
##   - 楼梯上 a.p 冻结在入口：所有重合一律用 sim.at(i) 的三维位置逐对判断；
##     区1↔区2 跨层对同样用三维位置（都是世界坐标），商店内部与街面坐标系不同不互比。
##   - 持续重合与瞬间交会分开统计：同一对 <1.0m 的连续时长在分开（≥1.0m）后清零；
##     期间至少一方在途（仍有 tale 任务）且连续 >1.2s 判「持续重合」失败，≤1.2s 计一次瞬间交会。
##     双方都已落位（无任务）的同点站立不计时：最终站位与门口进出本身允许 <1m。
##   - 死锁：全员连续 25 秒（超过一个完整信号周期）无位移且未到达。
##   - 楼梯单程 >6 秒、越界、失败提示（去不了这里/没有落脚处/待办已满/已停下）均为失败。
##
## 执行（仓库根目录 PowerShell，仅单进程、后台无窗无声、APPDATA 与日志隔离在 spacingverify25）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/spacingverify25/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/spacingverify25/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_story_spacing.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/spacingverify25').Path 'run.log') -- --isolated
## 退出码：0=全部通过；1=存在失败；2=环境不合（非隔离/非 headless/非 Dummy）。本脚本不写任何文件。

const Sim=preload("res://snow_street/life_state.gd")
const Routes=preload("res://snow_street/tale_routes.gd")
const Book=preload("res://snow_street/tale_script.gd")
const Story=preload("res://snow_street/tale_state.gd")
const Cycle=preload("res://snow_street/cycle.gd")

const STEPS:=[0.08,1.0/24.0,1.0/30.0,1.0/60.0,1.0/120.0]
const MAX_SECONDS:=120.0
const FAIL_WORDS:=["去不了这里","这里没有落脚处","待办已满","已停下"]
const CROWD_RADIUS:=1.0
const CROWD_HOLD:=1.2
const STAIR_LIMIT:=6.0
const STALL_LIMIT:=25.0
const SIGNAL_PERIOD:=24.0
const SIGNAL_T0:=8.0
const CROSS_MIN:=24.53
const CROSS_MAX:=29.07
const LINE_MARGIN:=1.0

var checks:=0
var errors:=0
var paths:Array

func _initialize()->void:
	run.call_deferred()

func expect(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		errors+=1
		if errors<=300:printerr("FAIL ",label)
	return ok

func section(title:String)->void:
	print("== ",title," ==")

func run()->void:
	var flags:=OS.get_cmdline_user_args()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	if not user.begins_with(base) or not user.contains("spacingverify25") or not "--isolated" in flags \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("环境不符：需要 --headless --audio-driver Dummy -- --isolated，且 APPDATA 隔离到 game/builds/verify/spacingverify25/ 之下")
		quit(2)
		return
	var district:Node=load("res://snow_street/district.scn").instantiate()
	if not expect(district.has_meta("paths"),"district.scn 有 paths 元数据"):
		print("SUMMARY checks=",checks," errors=",errors)
		quit(1)
		return
	paths=district.get_meta("paths")
	district.free()
	section("纯逻辑初始化")
	var probe:=Sim.new(paths)
	expect(probe.people.size()==5,"五只齐备")
	expect(probe.nav.allows(0,Vector2(14,21.85)),"街区网格就绪")
	expect(probe.story<=0. and not probe.meeting and probe.days.night.active<0,"初始无剧情暂停")
	expect(absi(Story.ORDER.find("market")-Story.ORDER.find("milk"))==1,"正式故事 market 紧接 milk")
	expect(Story.ORDER.find("morning")<Story.ORDER.find("hearth"),"正式故事 morning 在 hearth 之前")
	expect(Story.ORDER.find("meal")<Story.ORDER.find("quilt"),"正式故事 meal 在 quilt 之前")
	for key in ["market","milk","morning","hearth","meal","quilt"]:
		var tgt:=Routes.target(key)
		if expect(tgt.size()==3,"目标就绪 "+key):
			for i in 5:
				var foot:Vector2=Routes.foot(probe,key,i)
				expect(foot.is_finite() and probe.nav.allows(int(tgt[0]),foot),"%s 第%d脚点可走 %s"%[key,i,str(foot)])
	for dt in STEPS:
		print("-- dt=%.5f --"%dt)
		leg_milk(dt,make_sim())
		leg_hearth(dt,make_sim())
		leg_quilt(dt,make_sim())
	print("SUMMARY checks=",checks," errors=",errors)
	quit(1 if errors>0 else 0)

func make_sim():
	return Sim.new(paths)

func set_scene(sim,key:String)->void:
	sim.days.tale.key=key
	sim.days.tale.line=0
	if Book.CAST.has(key):sim.select(int(Book.CAST[key]))
	sim.minutes=float(Book.CLOCK[key])

func place(sim,key:String)->bool:
	var ok:=Routes.go(sim,key,true)
	expect(ok,"起点瞬移定位 "+key)
	for i in 5:
		var a:Dictionary=sim.people[i]
		expect(a.tasks.is_empty() and a.busy=="" and a.stair<0. and not a.waiting,"%s 起点第%d只落位干净"%[key,i])
	return ok

## 真实 24 秒信号周期：t=0 取相位 8（行人绿灯刚结束），红灯按时间给足 17 秒再放行。
func walk_green(t:float)->bool:
	return bool(Cycle.sample(SIGNAL_T0+t)["walk"])

## 逐帧驱动真实步行并统计。signal_on=true 时按真实周期给红灯/绿灯（S1），否则恒绿（室内段）。
func drive(sim,dt:float,key:String,signal_on:bool)->Dictionary:
	var st:={"dt":dt,"seconds":0.0,"frames":0,"arrived":false,"leader":{},"first_entry":{},
		"red_wait":0.0,"red_wait_by":{},"wait_by":{},"wrong_wait":0,"red_entries":0,
		"cross_ids":[],"stair_frames":0,"stair_max":{},
		"pair_min":INF,"pair_min_at":0.0,"pair_min_ids":"",
		"gap_min":INF,"gap_at":0.0,"gap_ids":"",
		"crowd_worst":0.0,"crowd_ids":"","momentary":0,"sustained":0,
		"stall_worst":0.0,"stall_bad":false,"msg":sim.message}
	var prev_inside:=[false,false,false,false,false]
	var prev_zone:=[-1,-1,-1,-1,-1]
	var prev_stair:=[-2.,-2.,-2.,-2.,-2.]
	var prev_p:=[]
	var stair_t:=[0.,0.,0.,0.,0.]
	var stair_bad:={}
	var sustained_bad:={}
	var legal_bad:={}
	var hold:={}
	var stall:=0.0
	for i in 5:
		prev_p.append(sim.people[i]["p"] as Vector2)
	var frames:=int(ceil(MAX_SECONDS/dt))
	for n in frames:
		var green:=true
		var phase:=SIGNAL_T0
		if signal_on:
			phase=fposmod(SIGNAL_T0+dt*float(n),SIGNAL_PERIOD)
			green=walk_green(dt*float(n))
		sim.north_light=green
		sim.update(dt,Vector2.ZERO,green)
		st.frames=n+1
		st.seconds=dt*float(n+1)
		var red:=not green
		var moved_any:=false
		for i in 5:
			var a:Dictionary=sim.people[i]
			if not sim.nav.allows(a.zone,a.p) and not legal_bad.has(i):
				legal_bad[i]=true
				expect(false,"%s 第%d只越界 区%d %s"%[key,i,a.zone,str(a.p)])
			var inside:bool=a.zone==0 and a.p.y>CROSS_MIN and a.p.y<CROSS_MAX
			if inside and not prev_inside[i]:
				if not (i in st["cross_ids"]):st["cross_ids"].append(i)
				if st["first_entry"].is_empty():
					st["first_entry"]={"i":i,"t":st.seconds,"phase":phase,"red":red}
				if red:st["red_entries"]+=1
			prev_inside[i]=inside
			if a.waiting:
				st["wait_by"][i]=float(st["wait_by"].get(i,0.))+dt
				if red:
					# waiting 只允许出现在停止线（领头）；排队同伴靠让行停步，不置 waiting。
					if st["leader"].is_empty():
						st["leader"]={"i":i,"t":st.seconds-dt,"y":a.p.y,"zone":a.zone,"phase":phase}
					if a.zone!=0 or a.p.y<CROSS_MIN-LINE_MARGIN or a.p.y>CROSS_MIN+.01:
						st["wrong_wait"]+=1
					st["red_wait"]=float(st["red_wait"])+dt
					st["red_wait_by"][i]=float(st["red_wait_by"].get(i,0.))+dt
			if a.stair>=0.:
				stair_t[i]+=dt
				st["stair_frames"]+=1
				if stair_t[i]>float(st["stair_max"].get(i,0.)):st["stair_max"][i]=stair_t[i]
				if stair_t[i]>STAIR_LIMIT and not stair_bad.has(i):
					stair_bad[i]=true
					expect(false,"%s 第%d只楼梯单程超 %.1fs（已走 %.2fs）"%[key,i,STAIR_LIMIT,stair_t[i]])
			else:
				stair_t[i]=0.
			var moved:bool=a.zone!=int(prev_zone[i]) or absf(a.stair-float(prev_stair[i]))>1e-9 \
				or (a.p as Vector2).distance_to(prev_p[i])>1e-5
			if moved:moved_any=true
			prev_zone[i]=a.zone
			prev_stair[i]=a.stair
			prev_p[i]=a.p
		if Routes.arrived(sim,key) and not Routes.travelling(sim):
			st["arrived"]=true
			break
		if moved_any:
			stall=0.
		else:
			stall+=dt
			if stall>float(st["stall_worst"]):st["stall_worst"]=stall
			if stall>STALL_LIMIT and not st["stall_bad"]:
				st["stall_bad"]=true
				expect(false,"%s 疑似死锁：全员 %.1fs 无位移且未到达"%[key,stall])
				break
		# 重合统计：三维位置、同区（区1↔区2 跨层楼梯也计）；双方都落位则不计时。
		var transit:=[]
		for i in 5:transit.append(not sim.people[i].tasks.is_empty())
		for i in 5:
			for j in range(i+1,5):
				var a:Dictionary=sim.people[i]
				var b:Dictionary=sim.people[j]
				var stair_pair:bool=(a.zone==1 and b.zone==2) or (a.zone==2 and b.zone==1)
				if a.zone!=b.zone and not stair_pair:continue
				var d:float=sim.at(i).distance_to(sim.at(j))
				var ids:String="%d-%d"%[i,j]
				if d<float(st["pair_min"]):
					st["pair_min"]=d;st["pair_min_at"]=st.seconds;st["pair_min_ids"]=ids
				if d<CROWD_RADIUS:
					if transit[i] or transit[j]:
						if d<float(st["gap_min"]):
							st["gap_min"]=d;st["gap_at"]=st.seconds;st["gap_ids"]=ids
						if not hold.has(ids):hold[ids]=0.
						hold[ids]=float(hold[ids])+dt
						if float(hold[ids])>float(st["crowd_worst"]):
							st["crowd_worst"]=float(hold[ids]);st["crowd_ids"]=ids
					else:
						hold[ids]=0.
				else:
					if hold.has(ids) and float(hold[ids])>0.:
						if float(hold[ids])>CROWD_HOLD:
							st["sustained"]+=1
							if not sustained_bad.has(ids):
								sustained_bad[ids]=true
								expect(false,"%s %s 持续重合 %.2fs（>%.1fs）"%[key,ids,float(hold[ids]),CROWD_HOLD])
						else:
							st["momentary"]+=1
					hold[ids]=0.
		if sim.message!=String(st["msg"]):
			st["msg"]=sim.message
			for word in FAIL_WORDS:
				expect(not sim.message.contains(word),"%s 失败提示「%s」：%s"%[key,word,sim.message])
	# 收口仍未分开的连续重合（到达或停滞而中断的帧尾）。
	for ids in hold.keys():
		var v:=float(hold[ids])
		if v>CROWD_HOLD:
			st["sustained"]+=1
			if not sustained_bad.has(ids):
				sustained_bad[ids]=true
				expect(false,"%s %s 持续重合 %.2fs（>%.1fs）"%[key,String(ids),v,CROWD_HOLD])
		elif v>0.:
			st["momentary"]+=1
	expect(st["arrived"],"%s 五只真实步行到达（用时 %.2fs，帧数 %d，消息 %s）"%[key,st["seconds"],st["frames"],sim.message])
	if not st["arrived"]:
		for i in 5:
			var a:Dictionary=sim.people[i]
			printerr("  P%d zone=%d p=%s tasks=%d busy=%s stair=%.2f waiting=%s"%[
				i,a.zone,str(a.p),a.tasks.size(),a.busy,a.stair,str(a.waiting)])
	return st

func report(tag:String,leg:String,st:Dictionary)->void:
	var wait_by:=PackedStringArray()
	var stair_by:=PackedStringArray()
	for i in 5:
		wait_by.append("%s=%.2f"%[Sim.HEROES[i],float(st["wait_by"].get(i,0.))])
		stair_by.append("%s=%.2f"%[Sim.HEROES[i],float(st["stair_max"].get(i,0.))])
	var leader:="-" if st["leader"].is_empty() \
		else "P%d@%.2fs y=%.2f 相位%.2f"%[int(st["leader"]["i"]),float(st["leader"]["t"]),float(st["leader"]["y"]),float(st["leader"]["phase"])]
	var entry:="-" if st["first_entry"].is_empty() \
		else "P%d@%.2fs 相位%.2f 红%s"%[int(st["first_entry"]["i"]),float(st["first_entry"]["t"]),float(st["first_entry"]["phase"]),str(st["first_entry"]["red"])]
	print("LEG %s %s dt=%.5f t=%.2fs frames=%d arrived=%s leader[%s] redWait=%.2fs firstEntry[%s] cross=%s redEntries=%d transitGap=%.3f@%.2fs(%s) crowdWorst=%.2fs(%s) momentary=%d sustained=%d stallWorst=%.1fs"%[
		tag,leg,float(st["dt"]),st["seconds"],st["frames"],str(st["arrived"]),leader,
		float(st["red_wait"]),entry,str(st["cross_ids"]),int(st["red_entries"]),
		float(st["gap_min"]),float(st["gap_at"]),str(st["gap_ids"]),
		float(st["crowd_worst"]),str(st["crowd_ids"]),int(st["momentary"]),int(st["sustained"]),float(st["stall_worst"])])
	print("  DETAIL %s %s waitBy[%s] stairMax[%s] pairMin=%.3f@%.2fs(%s) wrongWait=%d"%[
		tag,leg," ".join(wait_by)," ".join(stair_by),
		float(st["pair_min"]),float(st["pair_min_at"]),str(st["pair_min_ids"]),int(st["wrong_wait"])])

func leg_milk(dt:float,sim)->void:
	if not place(sim,"market"):return
	set_scene(sim,"milk")
	if not expect(Routes.go(sim,"milk",false),"milk 真实步行出发"):return
	expect(Routes.travelling(sim),"milk 出发后 travelling=true")
	var st:=drive(sim,dt,"milk",true)
	report("S1","market->milk",st)
	expect(st["leader"].size()>0 and int(st["leader"]["zone"])==0 \
			and float(st["leader"]["y"])>=CROSS_MIN-LINE_MARGIN and float(st["leader"]["y"])<=CROSS_MIN+.01,
		"milk 领头在停止线遇红灯 waiting（记录 %s）"%[str(st["leader"])])
	expect(float(st["red_wait"])>0.5,"milk 停止线红灯等待时长 %.2fs 需>0.5"%float(st["red_wait"]))
	expect(int(st["red_entries"])==0,"milk 红灯期间无人进入过街带（%d 次）"%int(st["red_entries"]))
	if st["first_entry"].is_empty():
		expect(false,"milk 五只未过街")
	else:
		var ph:float=float(st["first_entry"]["phase"])
		expect(ph>=1.0 and ph<8.0,"milk 首次过街在行人绿灯相位（相位 %.2f）"%ph)
	expect(st["cross_ids"].size()==5,"milk 五只全部过街（%s）"%[str(st["cross_ids"])])
	expect(int(st["wrong_wait"])==0,"milk 排队同伴不置 waiting（违例 %d 帧）"%int(st["wrong_wait"]))
	expect(int(st["sustained"])==0,"milk 无持续重合（%d 次，最长 %.2fs）"%[int(st["sustained"]),float(st["crowd_worst"])])
	expect(not bool(st["stall_bad"]),"milk 无死锁")

func leg_hearth(dt:float,sim)->void:
	if not place(sim,"morning"):return
	set_scene(sim,"hearth")
	if not expect(Routes.go(sim,"hearth",false),"hearth 真实步行出发"):return
	expect(Routes.travelling(sim),"hearth 出发后 travelling=true")
	var st:=drive(sim,dt,"hearth",false)
	report("S2","morning->hearth",st)
	expect(st["stair_frames"]>0,"hearth 用到住宅楼梯（%d 帧下楼）"%int(st["stair_frames"]))
	expect(int(st["sustained"])==0,"hearth 走廊/楼梯无持续重合（%d 次，最长 %.2fs）"%[int(st["sustained"]),float(st["crowd_worst"])])
	expect(not bool(st["stall_bad"]),"hearth 无死锁")

func leg_quilt(dt:float,sim)->void:
	if not place(sim,"meal"):return
	for i in 5:
		var a:Dictionary=sim.people[i]
		expect(a.zone==1 and (a.p as Vector2).distance_to(Sim.PARTY[i])<=.01,"围炉集合位 第%d只即 Sim.PARTY"%i)
	set_scene(sim,"quilt")
	if not expect(Routes.go(sim,"quilt",false),"quilt 真实步行出发"):return
	expect(Routes.travelling(sim),"quilt 出发后 travelling=true")
	var st:=drive(sim,dt,"quilt",false)
	report("S3","meal->quilt",st)
	expect(st["stair_frames"]>0,"quilt 用到住宅楼梯（%d 帧上楼）"%int(st["stair_frames"]))
	expect(int(st["sustained"])==0,"quilt 走廊/楼梯无持续重合（%d 次，最长 %.2fs）"%[int(st["sustained"]),float(st["crowd_worst"])])
	expect(not bool(st["stall_bad"]),"quilt 无死锁")
