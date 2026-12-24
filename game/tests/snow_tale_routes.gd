extends SceneTree
## 两天故事路线独立验收：tale_routes.gd × tale_script.gd（独立测试员 GLM-5.3 Flash，只写本脚本，不改产品代码）。
##
## 覆盖（对照派单）：
## 1. 只取 district.scn 的 paths 元数据（instantiate 后立即 free），用 life_state.gd 组装纯逻辑 sim，
##    不启动 life.tscn / 主场景；全程无窗、无声、无联网。
## 2. 扫 story.ORDER 从 paper 到 lunch 的每个节点：Book.spot 语义、Routes.spot 别名组合、
##    target/go/arrived/travelling/cancel，目标与五只脚点（脚点）可走、落位互相分散（分散）。
## 3. Book.STEPS 逐段真实步行：从前一个场景位置出发，正常速度（pace=1，3.35 米/秒）五人同行，
##    逐帧核对 nav.allows、同区 nav.clear、无同区瞬移、楼梯限时、失败提示不静默；
##    覆盖室内↔街面、商店进出、斑马线、北巷夜市、后院门、住宅楼梯双向。
## 4. 各摊识别（octopus/sweet/fish/candy 站进 Focus.stall 触发盒、摊名与 stage.CART_X 对齐）、
##    大排档（lunch/walk 落进 Shops.nearby==19 点单区、三道菜有价且可分食）、店号（田野集 16、雪灯便利店 24、
##    灯下大排档 19 与货架目录一致，故事时间营业中）。
## 5. 非主线任务不受干扰（有杂务时 go 拒绝且原待办原样）、分队不受干扰（preset1 三队一起走、
##    途中 cancel 不改编队）、存读档（步行途中 save_at→新 sim read_at，tale_route 任务与故事节点完整、
##    分身可走到达）、途中取消不丢其他任务（混合待办 cancel 只删 tale 段）。
## 6. 测试前按 tale.gd 的规则把 Book.CAST 对应的主角设为选中（_set_scene / 扫描内 select）。
##
## 执行（仓库根目录 PowerShell，纯后台隔离运行；APPDATA 与日志落 walkStory，不读写玩家进度）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/evening23/walkStory/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/evening23/walkStory/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_tale_routes.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/evening23/walkStory').Path 'run.log')
## 退出码：0=全部通过；1=存在失败。唯一落盘产物：walkStory/route_save.cfg（存读档用例）与引擎日志。

const Sim=preload("res://snow_street/life_state.gd")
const Story=preload("res://snow_street/tale_state.gd")
const Book=preload("res://snow_street/tale_script.gd")
const Routes=preload("res://snow_street/tale_routes.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Focus=preload("res://snow_street/north_focus.gd")
const Stage=preload("res://snow_street/stage.gd")

## 可在 -- 后追加 --route-hz=60，按固定帧率重跑全程，限时仍按实际秒数算。
var step_seconds:=0.08
var walk_limit:=2600
const STALL_SPREAD:=.4
const ARRIVE_SPREAD:=.3
const FAIL_WORDS:=["去不了这里","这里没有落脚处","待办已满","已停下"]
## 产物目录（生成物落点，非工程资产；.gitignore 已忽略 game/builds/*）。
const OUT_DIR:="res://builds/verify/evening23/walkStory"
const SAVE_PATH:=OUT_DIR+"/route_save.cfg"

var checks:=0
var errors:=0
var sim
var paths:Array

func _initialize()->void:
	_run.call_deferred()

func expect(cond:bool,label:String)->bool:
	checks+=1
	if not cond:
		errors+=1
		if errors<=400:print("FAIL ",label)
		return false
	return true

func section(title:String)->void:
	print("== ",title," ==")

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--route-hz="):continue
		var speed:=arg.trim_prefix("--route-hz=")
		var hz:=speed.to_float()
		if not speed.is_valid_float() or not is_finite(hz) or hz<12.5 or hz>240.:
			printerr("请指定 12.5 到 240 之间的 --route-hz")
			quit(2)
			return
		step_seconds=1./hz
		walk_limit=ceili(208.*hz)
		print("ROUTE_HZ ",hz)
	expect(DisplayServer.get_name()=="headless","必须无头运行")
	expect(AudioServer.get_driver_name()=="Dummy","必须使用 Dummy 音频")
	var district:Node=load("res://snow_street/district.scn").instantiate()
	if not expect(district.has_meta("paths"),"district.scn 有 paths 元数据"):
		print("SUMMARY checks=",checks," errors=",errors)
		quit(1)
		return
	paths=district.get_meta("paths")
	district.free()
	sim=Sim.new(paths)
	expect(sim.people.size()==5,"五只齐备")
	expect(sim.nav.allows(0,Vector2(14,21.85)),"街区网格就绪（家门口可走）")
	expect(not sim.meeting and sim.story<=0. and sim.days.night.active<0,"初始无团聚无剧情暂停无邀约")
	var made:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	expect(made==OK,"产物目录就绪 "+OUT_DIR)
	phase_scan()
	phase_walks()
	phase_split_and_errand()
	phase_guards()
	print("SUMMARY checks=",checks," errors=",errors)
	quit(1 if errors>0 else 0)

## —— 阶段A：ORDER → lunch 逐节点静态扫描（target/go/arrived/travelling/cancel/Book.spot）——
func phase_scan()->void:
	section("阶段A ORDER→lunch 逐节点扫描")
	var upto:int=Story.ORDER.find("lunch")
	expect(upto>=0,"ORDER 含 lunch")
	for i in upto+1:
		var key:String=Story.ORDER[i]
		var st:=Story.new()
		st.key=key
		var spot0:String=Book.spot(st)
		var place:String=Routes.spot(key)
		expect(place==Routes.spot(spot0),"%s Book.spot 与 Routes.spot 组合一致 %s/%s"%[key,spot0,place])
		if not (Routes.POS.has(place) or Routes.CART.has(place)):
			expect(false,"%s 落点未知 %s"%[key,place])
			continue
		var tgt:=Routes.target(key)
		if not expect(tgt.size()==3,"%s target 三元 %s"%[key,str(tgt)]):continue
		var zone:int=tgt[0]
		var goal:Vector2=tgt[1]
		var title:String=tgt[2]
		expect(zone>=0 and zone<Sim.AREAS.size(),"%s 区号合法 %d"%[key,zone])
		expect(goal.is_finite(),"%s 目标坐标有限 %s"%[key,str(goal)])
		expect(title!="","%s 目的地名非空"%key)
		expect(sim.nav.allows(zone,goal),"%s 目标可走 区%d %s"%[key,zone,str(goal)])
		# 五只脚点：有限、可走、互相分散；主角脚点即 target。
		var feet:=[]
		for k in 5:
			var f:Vector2=Routes.foot(sim,key,k)
			if expect(f.is_finite(),"%s 第%d脚点有限 %s"%[key,k,str(f)]):
				expect(sim.nav.allows(zone,f),"%s 第%d脚点可走 区%d %s"%[key,k,zone,str(f)])
			feet.append(f)
		_spread_feet(key,feet)
		var cast_i:int=Book.CAST.get(key,Book.CAST.get(place,0))
		if feet[cast_i] is Vector2 and (feet[cast_i] as Vector2).is_finite():
			expect((feet[cast_i] as Vector2).distance_to(goal)<.01,"%s 主角脚点即目标 %s"%[key,str(feet[cast_i])])
		# 切换 Book.CAST 主角、设故事时间，再瞬移走一遍 go/arrived/travelling/cancel。
		expect(Book.CLOCK.has(key),"%s 在 CLOCK"%key)
		_set_scene(key)
		if expect(Routes.go(sim,key,true),"%s 瞬移 go"%key):
			expect(not Routes.travelling(sim),"%s 瞬移后 travelling=false"%key)
			expect(Routes.arrived(sim,key),"%s 瞬移后 arrived"%key)
			for k in 5:
				var a:Dictionary=sim.people[k]
				expect(a.zone==zone and a.p.distance_to(feet[k])<=.171,"%s 第%d落位 区%d %s 期望 %s"%[key,k,a.zone,str(a.p),str(feet[k])])
				expect(a.tasks.is_empty() and a.busy=="" and a.stair<0.,"%s 第%d落位后空闲 busy=%s"%[key,k,a.busy])
			_spread_here("扫描·"+key)
			Routes.cancel(sim)
			for k in 5:expect(sim.people[k].tasks.is_empty(),"%s cancel 后无任务 %d"%[key,k])
			_special(key,place,zone)
			print("SCAN ",key," -> ",place," 区",zone," ",str(goal)," ",title)
		else:
			expect(false,"%s 瞬移 go 失败（含脚点坐标见上）"%key)

## 摊位 / 大排档 / 店号 的专项识别。
func _special(key:String,place:String,zone:int)->void:
	match key:
		"octopus","sweet","fish","candy":
			var idx:int=Book.STALL[key]
			var item:String=Catalog.CART_ITEMS[idx]
			var shop:String=Catalog.CART_NAMES[idx]
			expect(Routes.CART[key]==Stage.CART_X[idx],"%s 摊位 x 与 CART_X 对齐 %s"%[key,str(Stage.CART_X[idx])])
			expect(Routes.CART_NAMES[key]==shop,"%s 摊名对齐 %s"%[key,shop])
			var a:Dictionary=sim.people[sim.selected]
			var seen:String=Focus.stall(a.p,Stage.CART_X)
			expect(seen==item,"%s 主角站位识别为「%s」，实际「%s」 %s"%[key,item,seen,str(a.p)])
			expect(sim.open(shop),"%s 摊位「%s」营业中"%[key,shop])
		"walk","lunch":
			var a:Dictionary=sim.people[sim.selected]
			expect(Shops.nearby(a.p)==Shops.DINER,"%s 主角站位在大排档点单区 %s nearby=%d"%[key,str(a.p),Shops.nearby(a.p)])
			var diner:=Shops.cashier(Shops.DINER)
			expect(diner=="灯下大排档","19 号店号 灯下大排档")
			for dish in Book.DISHES:
				expect(Catalog.price(diner,dish)>0,"大排档「%s」有价"%dish)
				expect(Catalog.can_serve(diner,dish),"大排档「%s」可同桌分食"%dish)
		"market":
			expect(zone==Shops.NAMES.find("田野集")+Shops.FIRST,"market 店号应为 %d 实得 %d"%[Shops.NAMES.find("田野集")+Shops.FIRST,zone])
			expect(Routes.POS[place][1]=="田野集","market 店名 田野集")
			expect(sim.open("田野集"),"故事时间 %s 田野集营业中"%sim.clock_text())
		"milk":
			expect(zone==Shops.NAMES.find("雪灯便利店")+Shops.FIRST,"milk 店号应为 %d 实得 %d"%[Shops.NAMES.find("雪灯便利店")+Shops.FIRST,zone])
			expect(Routes.POS[place][1]=="雪灯便利店","milk 店名 雪灯便利店")
			expect(sim.open("雪灯便利店"),"便利店全天营业")
		"street","night":
			for k in 5:
				var want:float=[.25,.61,-.25,-.46,-.09][k]+PI
				expect(absf(wrapf(sim.people[k].face-want,-PI,PI))<.01,"%s 第%d只背对镜头朝向 %.2f"%[key,k,sim.people[k].face])

## —— 阶段B：Book.STEPS 从前一场景位置真实步行 ——
func phase_walks()->void:
	section("阶段B Book.STEPS 真实步行")
	for key in Book.STEPS:
		real_walk(key)

func real_walk(key:String)->void:
	var at:int=Story.ORDER.find(key)
	var prev_key:String=Story.ORDER[at-1]
	_set_scene(prev_key)
	if not expect(Routes.go(sim,prev_key,true),"步行 %s 起点定位 %s 失败"%[key,prev_key]):return
	expect(Routes.arrived(sim,prev_key),"步行 %s 起点 arrived %s"%[key,prev_key])
	_set_scene(key)
	if not expect(Routes.go(sim,key,false),"步行 %s 出发失败（脚点见阶段A）"%key):
		Routes.go(sim,key,true)
		return
	expect(Routes.travelling(sim),"步行 %s 出发后 travelling=true"%key)
	for k in 5:
		expect(not sim.people[k].tasks.is_empty() and sim.people[k].tasks[0].get("tale_route","")==key,
			"步行 %s 第%d只带 tale_route 任务"%[key,k])
	var frames:=0
	if key=="milk":
		# 途中取消再续走：tale 段清空，故事仍可重新出发。
		run_walk("步行·milk 前段",sim,key,walk_limit,90)
		expect(Routes.travelling(sim),"milk 取消时仍在途中")
		Routes.cancel(sim)
		expect(not Routes.travelling(sim),"milk 中途 cancel 后 travelling=false")
		for k in 5:expect(sim.people[k].tasks.is_empty(),"milk cancel 清空第%d只"%k)
		expect(Routes.go(sim,"milk",false),"milk 取消后续走成功")
		frames+=run_walk("步行·milk 续走",sim,key)
	elif key=="octopus":
		# 途中存档→新 sim 读档→分身走完；本体也走完。
		run_walk("步行·octopus 前段",sim,key,walk_limit,60)
		expect(Routes.travelling(sim),"octopus 存档时仍在途中")
		if expect(sim.save_at(SAVE_PATH),"途中 save_at 成功"):
			var clone=Sim.new(paths)
			if expect(clone.read_at(SAVE_PATH),"途中存档 read_at 成功"):
				expect(Routes.travelling(clone),"读档后 travelling 仍 true")
				expect(clone.days.tale.key==sim.days.tale.key,"读档故事节点一致 %s"%clone.days.tale.key)
				for k in 5:
					expect(clone.people[k].tasks==sim.people[k].tasks,"读档任务一致 第%d只"%k)
					expect(clone.people[k].tasks.is_empty() or clone.people[k].tasks[0].get("tale_route","")=="octopus",
						"读档保留 tale_route 第%d只"%k)
				var f2:=run_walk("步行·octopus 读档分身",clone,key)
				expect(Routes.arrived(clone,key),"读档分身到达")
				print("WALK_CLONE octopus 帧数=",f2," arrived=",Routes.arrived(clone,key))
		frames+=run_walk("步行·octopus 本体续走",sim,key)
	else:
		frames=run_walk("步行·"+key,sim,key)
	expect(Routes.arrived(sim,key),"步行 %s 到达"%key)
	expect(not Routes.travelling(sim),"步行 %s 结束 travelling=false"%key)
	_spread_here("步行·"+key)
	print("WALK ",key," <- ",prev_key," 帧数=",frames," ",_pos_line())

## —— 阶段C：分队 + 非主线任务不受干扰 + 途中取消不丢其他任务 ——
func phase_split_and_errand()->void:
	section("阶段C 分队与非主线任务")
	# 三队编组下五只仍一起走，途中取消不改编队。
	sim.choose_preset(1)
	var groups:Array=sim.teams.duplicate(true)
	expect(sim.valid_groups(sim.teams),"分队编组合法 "+str(sim.teams))
	run_walk("street·编队集合",sim,"street")
	for k in 5:expect(sim.people[k].tasks.is_empty(),"集合就位后第%d只空闲"%k)
	var goal:Vector2=sim.nav.point(0,Vector2(8.2,-44.4),2.)
	expect(goal.is_finite() and sim.nav.allows(0,goal),"非主线任务落脚点可走 %s"%str(goal))
	# 有人带着非主线任务：go 必须拒绝，且任何人的位置与待办原样。
	sim.queue(4,0,goal,"看一会儿夜市灯","","",1.0)
	var before:=_people_snapshot()
	expect(not Routes.go(sim,"street",false),"有非主线任务时 go 拒绝")
	expect(_people_snapshot()==before,"go 拒绝不改位置与待办")
	sim.clear(4)
	expect(Routes.go(sim,"street",false),"分队状态下 go 接受")
	expect(Routes.travelling(sim),"street 出发 travelling")
	run_walk("street·分队前段",sim,"street",walk_limit,70)
	expect(sim.teams==groups,"street 途中编队未变")
	Routes.cancel(sim)
	expect(not Routes.travelling(sim),"street 中途 cancel travelling=false")
	expect(sim.teams==groups,"cancel 不改分队")
	expect(Routes.go(sim,"street",false),"street 取消后续走")
	run_walk("street·分队到达",sim,"street")
	expect(Routes.arrived(sim,"street"),"street 分队到达")
	expect(sim.teams==groups,"到达后编队仍未变")
	# 途中取消不丢其他任务：混合待办 cancel 只删 tale 段，杂务随后自己走完。
	sim.select(0)
	expect(Routes.go(sim,"night",false),"night 出发（混合用例）")
	run_walk("night·混合前段",sim,"night",walk_limit,60)
	sim.queue(1,0,goal,"再看一眼夜市灯","","",1.0)
	expect(sim.people[1].tasks.size()==2 and sim.people[1].tasks[0].has("tale_route"),"混入非主线任务成功")
	var kept:Dictionary=sim.people[1].tasks[1]
	Routes.cancel(sim)
	expect(not Routes.travelling(sim),"混合 cancel 后 travelling=false")
	expect(sim.people[1].tasks.size()==1 and sim.people[1].tasks[0]==kept,"cancel 只删 tale 段并保留非主线任务")
	for k in 5:
		if k!=1:expect(sim.people[k].tasks.is_empty(),"cancel 清掉第%d只 tale 任务"%k)
	run_walk("非主线任务收尾",sim,"night")
	expect(sim.people[1].tasks.is_empty(),"非主线任务自己走完")
	expect(Routes.go(sim,"night",false),"杂务走完后故事重新出发")
	run_walk("night·重新出发",sim,"night")
	expect(Routes.arrived(sim,"night"),"night 重新到达")

## —— 阶段D：拒绝路径与台账一致性 ——
func phase_guards()->void:
	section("阶段D 拒绝路径与台账")
	var before:=_people_snapshot()
	sim.story=2.
	expect(not Routes.go(sim,"paper",true),"story>0 时 go 拒绝")
	sim.story=0.
	sim.meeting=true
	expect(not Routes.go(sim,"paper",true),"meeting 时 go 拒绝")
	sim.meeting=false
	sim.days.night.active=3
	expect(not Routes.go(sim,"paper",true),"夜间邀约进行时 go 拒绝")
	sim.days.night.active=-1
	sim.people[2]["busy"]="试摆姿势"
	expect(not Routes.go(sim,"paper",true),"有人 busy 时 go 拒绝")
	sim.people[2]["busy"]=""
	sim.people[3]["stair"]=1.
	expect(not Routes.go(sim,"paper",true),"有人上楼梯且无任务时 go 拒绝")
	sim.people[3]["stair"]=-1.
	expect(_people_snapshot()==before,"拒绝路径不动任何人")
	expect(Routes.target("没有这个节点").is_empty(),"未知节点无目标")
	expect(not Routes.arrived(sim,"没有这个节点"),"未知节点 arrived=false")
	# 台账：CLOCK 全覆盖、别名与 LOCATION 落到已知地点、小节目都是真实节点。
	var upto:int=Story.ORDER.find("lunch")
	for i in upto+1:
		expect(Book.CLOCK.has(Story.ORDER[i]),"CLOCK 覆盖 %s"%Story.ORDER[i])
	for alias in Routes.ALIAS:
		var where:String=Routes.ALIAS[alias]
		expect(Routes.POS.has(where) or Routes.CART.has(where),"ALIAS %s → 已知地点 %s"%[alias,where])
	for loc in Book.LOCATION:
		expect(Routes.POS.has(Book.LOCATION[loc]),"LOCATION %s → 已知地点 %s"%[loc,Book.LOCATION[loc]])
	for ep in Book.EPISODES:expect(ep in Story.ORDER,"小节目 %s 是真实节点"%ep)
	for key in Book.STALL:
		expect(key in Story.ORDER,"摊位节点 %s 在 ORDER"%key)
		expect(Routes.CART[key]==Stage.CART_X[Book.STALL[key]],"%s 摊位 x 对齐 CART_X"%key)
	var diner:=Shops.cashier(Shops.DINER)
	for dish in Book.DISHES:
		expect(Catalog.sells(diner,dish),"大排档卖「%s」"%dish)
	expect(Story.SHOPS["胡萝卜"]=="田野集" and Story.SHOPS["牛奶"]=="雪灯便利店","买菜指引店号正确")
	# 读档接口拒绝损坏文件：坏档不动当前 sim。
	var broken:=OUT_DIR+"/route_save_bad.cfg"
	var cfg:=ConfigFile.new()
	cfg.save(ProjectSettings.globalize_path(broken))
	var guard:=Sim.new(paths)
	expect(not guard.read_at(broken),"损坏存档被拒绝")
	expect(not sim.read_at(broken),"损坏存档被拒绝（主 sim）")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(broken))

## —— 逐帧推进：合法位置、逐段可走、无瞬移、楼梯限时、失败提示不静默、停滞检测 ——
func run_walk(phase:String,target_sim,key:String,max_frames:=-1,stop_after:=-1)->int:
	var prev:=[]
	for k in 5:prev.append([target_sim.people[k].p,target_sim.people[k].zone])
	var stair_t:=[0.,0.,0.,0.,0.]
	var walked:=0.
	var last_msg:String=target_sim.message
	var stalled:=0
	var frames:=0
	if max_frames<0:max_frames=walk_limit
	for n in max_frames:
		frames=n+1
		target_sim.update(step_seconds,Vector2.ZERO,true)
		var active:=false
		for k in 5:
			var a:Dictionary=target_sim.people[k]
			var b:Array=prev[k]
			expect(target_sim.nav.allows(a.zone,a.p),"%s 第%d只越界 区%d %s"%[phase,k,a.zone,str(a.p)])
			if a.zone==b[1]:
				expect(target_sim.nav.clear(a.zone,b[0],a.p),"%s 第%d只逐段越界 区%d %s→%s"%[phase,k,a.zone,str(b[0]),str(a.p)])
				var jump:float=b[0].distance_to(a.p)
				expect(jump<=1.2,"%s 第%d只同区瞬移 %.2f米 %s→%s"%[phase,k,jump,str(b[0]),str(a.p)])
				walked+=jump
			else:
				expect(target_sim.nav.allows(b[1],b[0]),"%s 第%d只离区前位置非法 区%d %s"%[phase,k,b[1],str(b[0])])
			if a.stair>=0.:
				stair_t[k]+=step_seconds
				active=true
				expect(stair_t[k]<=6.,"%s 第%d只楼梯单程超时 %.1fs"%[phase,k,stair_t[k]])
			else:
				stair_t[k]=0.
			if a.zone!=b[1] or a.p.distance_to(b[0])>.0004:active=true
			if not a.tasks.is_empty() and (a.remaining>0. or a.busy!=""):active=true
			if a.waiting:active=true
			prev[k]=[a.p,a.zone]
		if target_sim.message!=last_msg:
			last_msg=target_sim.message
			for word in FAIL_WORDS:
				expect(not last_msg.contains(word),"%s 失败提示「%s」：%s"%[phase,word,last_msg])
		if active:stalled=0
		else:
			stalled+=1
			if stalled>150:
				expect(false,"%s 停滞超过150帧（队首任务见状态行）"%phase)
				break
		var idle:=true
		for a2 in target_sim.people:
			if not a2.tasks.is_empty() or a2.busy!="" or a2.stair>=0. or a2.remaining>0.:
				idle=false
				break
		if idle and not Routes.travelling(target_sim):break
		if stop_after>0 and frames>=stop_after:break
	print("FRAMES ",phase," n=",frames," 路程=",snappedf(walked,.1),"米 消息=",target_sim.message)
	return frames

## —— 辅助 ——
func _set_scene(key:String)->void:
	sim.days.tale.key=key
	sim.days.tale.line=0
	if Book.CAST.has(key):sim.select(int(Book.CAST[key]))
	sim.minutes=float(Book.CLOCK[key])

func _people_snapshot()->Array:
	var out:=[]
	for k in 5:
		var a:Dictionary=sim.people[k]
		out.append([a.zone,a.p,a.busy,a.stair,a.tasks.duplicate(true)])
	return out

func _spread_feet(key:String,feet:Array)->void:
	var best:=INF
	for a in 5:
		for b in range(a+1,5):
			if feet[a] is Vector2 and feet[b] is Vector2:
				best=minf(best,(feet[a] as Vector2).distance_to(feet[b] as Vector2))
	expect(best>=STALL_SPREAD,"%s 五脚点最小间距 %.2f 需≥%.2f"%[key,best,STALL_SPREAD])

func _spread_here(phase:String)->void:
	var best:=INF
	for a in 5:
		for b in range(a+1,5):
			best=minf(best,sim.people[a].p.distance_to(sim.people[b].p))
	expect(best>=ARRIVE_SPREAD,"%s 到场最小间距 %.2f 需≥%.2f"%[phase,best,ARRIVE_SPREAD])

func _pos_line()->String:
	var parts:=PackedStringArray()
	for k in 5:
		var a:Dictionary=sim.people[k]
		parts.append(Sim.HEROES[k]+"=区%d%s"%[a.zone,str(a.p)])
	return " ".join(parts)
