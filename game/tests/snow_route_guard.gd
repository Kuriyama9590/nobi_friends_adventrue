extends SceneTree
## R-03 七处入口逐一保行程 · 生产版独立复测。
## 固定 --free-life --isolated --touch-preview，先布置再拍基线，只经根视口 ScreenTouch 操作确认弹窗。
## 只读生产代码。独立工程与独立用户目录后台无头运行。
##
## 示例：
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64.exe" `
##     --headless --audio-driver Dummy --path .asset-local/night29/routecheck/game `
##     --script res://tests/snow_route_guard.gd -- --free-life --isolated --touch-preview

const Life=preload("res://snow_street/life.tscn")
const Sim=preload("res://snow_street/life_state.gd")
const Plan=preload("res://snow_street/home_plan.gd")
const River=preload("res://snow_street/river_days.gd")
const STEP:=.05
var game
var sim
var checks:=0
var faults:=0
var skips:=0
var cur_entry:=""
var base:Dictionary={}
var saved_stock:Dictionary={}

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var app:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var user_dir:=OS.get_user_data_dir().replace("\\","/").to_lower()
	for need in ["--free-life","--isolated","--touch-preview"]:
		if need not in flags:
			printerr("ABORT: 缺少 ",need)
			quit(2)
			return
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not user_dir.begins_with(app):
		printerr("ABORT: 只允许独立工程 builds/verify/ 下无头静音运行：",OS.get_user_data_dir())
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,title:String)->bool:
	checks+=1
	if not ok:
		faults+=1
		print("FAIL ",cur_entry," / ",title)
		if "变了，请重新查看" in title:print("DEFECT ",cur_entry," / ",title," :: 实际提示 ",str(sim.message))
	return ok

func fail(title:String,detail:String)->void:
	check(false,title)
	print("DEFECT ",cur_entry," / ",title," :: ",detail)

func skip_note(title:String,detail:String)->void:
	skips+=1
	print("FIXTURE-SKIP ",cur_entry," / ",title," :: ",detail)

func advance(sec:float)->void:
	pass

func frames(n:int)->void:
	for i in n:await process_frame

func settle(sec:=0.)->void:
	for n in 3:await process_frame

func snapshot()->Dictionary:
	var s:={"people":[],"bags":[],"money":sim.bag.money,"teams":sim.teams.duplicate(true),
		"ordered":[],"progress":[],"status":[],"speed":sim.pace,"guest":sim.days.guest,
		"date":[sim.year,sim.month,sim.date,sim.minutes],"night":sim.days.night.active,
		"meeting":sim.meeting,"story":sim.story,"packs":sim.days.kitchen.packs.duplicate(true),
		"manual":sim.manual,"history":sim.history.duplicate(true),"page":game.ui.page}
	for i in 5:
		var a:Dictionary=sim.people[i]
		s.people.append({"zone":a.zone,"p":a.p,"face":a.face,"round":a.get("round",0),"next_idle":a.next_idle})
		s.bags.append(sim.bag.items(i))
		s.ordered.append(a.tasks.duplicate(true))
		s.progress.append([a.tasks.size(),a.busy,a.remaining,a.waiting,a.moving,a.stair,a.path.duplicate(),a.trail,a.bath_wait,a.intent])
		s.status.append(sim.current(i))
	# 同意走精确白名单。保留整个人物字典，含未在 progress 中枚举的字段和任务内嵌数据。
	var d=sim.days
	s.exact={"actors":sim.people,"teams":sim.teams,"saved":sim.saved_teams,"selected":sim.selected,
		"pace":sim.pace,"manual":sim.manual,"history":sim.history,"page":game.ui.page,
		"date":s.date,"time":sim.time,"night":s.night,"meeting":sim.meeting,"story":sim.story,
		"inventory":sim.bag.dump(),"order":s.bags.map(func(b):return b.keys()),
		"packs":d.kitchen.packs,"entries":d.kitchen.entries,
		"host":[d.guest,d.visiting,d.shared,d.treats,d.visits],"ledger":d.ledger.dump(),
		"diary":d.diary.pages,"book":sim.book,"done":sim.done}.duplicate(true)
	return s

func exact(label:String,want:Dictionary)->void:
	var got:Dictionary=snapshot().exact
	for i in 5:
		var a:Dictionary=want.actors[i]
		var b:Dictionary=got.actors[i]
		if not check(a==b,label+" · "+Sim.HEROES[i]+" 完整快照"):
			for key in a.merged(b):
				if not a.has(key) or not b.has(key) or a[key]!=b[key]:
					print("DIFF ",i," ",key," want=",a.get(key)," got=",b.get(key))
	want=want.duplicate()
	want.erase("actors")
	got.erase("actors")
	if not check(want==got,label+" · 队形、物资、记账与全局状态"):
		for key in want:
			if want[key]!=got[key]:print("DIFF ",key," want=",want[key]," got=",got[key])

func task(zone:int,goal:Vector2,label:String,kind:="",item:="",duration:=0.)->Dictionary:
	return {"z":zone,"goal":goal,"label":label,"kind":kind,"item":item,"duration":duration}

func expect_clap()->void:
	var want:Dictionary=base.exact.duplicate(true)
	var a:Dictionary=want.actors[0]
	var b:Dictionary=want.actors[1]
	var axis:Vector2=(b.p-a.p).normalized()
	var token:="0:1:"+str(want.time)
	b.face=atan2(-axis.x,-axis.y)
	a.face=b.face+PI
	a.tasks=[task(a.zone,a.p,"击掌","击掌",token,2.6)]
	b.tasks=[task(b.zone,a.p+axis*.82,"击掌","击掌",token,2.)]
	exact("仅双方改为同一对击掌任务",want)

func expect_meeting()->void:
	var want:Dictionary=base.exact.duplicate(true)
	want.meeting=true
	want.page=""
	for i in 5:want.actors[i].tasks=[task(1,Sim.PARTY[i],"围炉","围炉","",.2)]
	exact("五人各排自己的围炉位，未提前结算招待",want)

func expect_picnic()->void:
	var want:Dictionary=base.exact.duplicate(true)
	want.teams=[[0,1,2,3,4]]
	want.page=""
	want.actors[0].tasks=[]
	for i in range(1,5):
		want.actors[i].tasks=[task(0,sim.position_for(0,River.PAVILION,i),"集合")]
	exact("发起者留在亭内，另四人各排一项集合",want)

func expect_lift(group:Array,append:bool)->void:
	var want:Dictionary=base.exact.duplicate(true)
	var loc:Array=Plan.PLACES["二楼电梯"]
	var goal:=Vector2(loc[1],loc[2])
	for rank in group.size():
		var a:Dictionary=want.actors[group[rank]]
		if not append:
			a.zone=5
			a.p=goal
			a.tasks=[]
		var label:="二楼电梯" if rank==0 else "同行 · 二楼电梯"
		a.tasks.append(task(5,sim.position_for(5,goal,rank),label))
	exact("只在本队末尾各加一项" if append else "仅本队立即换层，各排一项",want)

func diff_keys(a:Dictionary,b:Dictionary)->PackedStringArray:
	var diffs:=PackedStringArray()
	for key in ["money","bags","teams","ordered","progress","status","speed","guest","date","night","meeting","story","packs","manual","history","page"]:
		if a[key]!=b[key]:diffs.append(key)
	for i in 5:
		if a.people[i].zone!=b.people[i].zone or a.people[i].p.distance_to(b.people[i].p)>.001:
			diffs.append("position[%d]"%i)
	return diffs

func compare(label:String,a:Dictionary=base,b:Variant=null)->bool:
	var after:Dictionary=snapshot() if b==null else b
	var diffs:=diff_keys(a,after)
	if diffs.is_empty():return true
	var changed:=[]
	for i in 5:
		if a.ordered[i]!=after.ordered[i]:changed.append(str(i)+":"+str(a.ordered[i].size())+"->"+str(after.ordered[i].size()))
	fail(label,"不一致 "+", ".join(diffs)+"；任务数 "+str(changed)+"；客人 "+str(a.guest)+"->"+str(after.guest)+"；提示 "+str(sim.message))
	return false

func compare_except(label:String,allow:Dictionary,a:Dictionary=base,b:Variant=null)->bool:
	var after:Dictionary=snapshot() if b==null else b
	var diffs:=diff_keys(a,after)
	var keep:=PackedStringArray()
	for d in diffs:
		if not allow.get(d,false):keep.append(d)
	if keep.is_empty():return true
	fail(label,"越界改动 "+", ".join(keep)+"；允许 "+str(allow.keys()))
	return false

func begin(name:String)->void:
	cur_entry=name
	game.routes.dismiss()
	base=snapshot()
	print("CASE ",name," tasks=",sim.people.map(func(a):return a.tasks.size())," money=",sim.bag.money," teams=",str(sim.teams)," guest=",sim.days.guest)

func end()->void:
	print("END ",cur_entry," checks=",checks," faults=",faults)

func buttons(node:Node)->Array:
	var out:Array[Button]=[]
	if node is Button:out.append(node)
	for c in node.get_children():out.append_array(buttons(c))
	return out

func find_button(text:String,prefix:=false)->Button:
	for b in buttons(game.routes):
		if b is Button and b.is_visible_in_tree() and not b.disabled:
			var words:String=b.text
			if (prefix and words.begins_with(text)) or (not prefix and words==text):return b
	return null

func touch_button(exact:String,prefix:=false)->bool:
	var b:=find_button(exact,prefix)
	if b==null:return false
	# 真实 ScreenTouch 只由 life.gd::_input -> routes.intercept 处理，需先等根视口布局帧。
	var center:=b.get_global_transform_with_canvas()*(b.size*.5)
	var down:=InputEventScreenTouch.new()
	down.index=0
	down.pressed=true
	down.position=center
	root.push_input(down,true)
	var up:=InputEventScreenTouch.new()
	up.index=0
	up.pressed=false
	up.position=center
	root.push_input(up,true)
	return true

func touch_routes(text:String)->bool:
	await frames(3)
	if not touch_button(text,true):return false
	await frames(3)
	return true

func expect_list(group:Array)->void:
	# 只读本次滚动区实际显示的文字，不能拿回调参数或弹窗内部快照作证。
	var scroll:ScrollContainer=game.routes.get("_scroll")
	var rows:=PackedStringArray()
	if scroll!=null:
		for line in scroll.find_children("*","Label",true,false):
			if line.is_visible_in_tree():rows.append(line.text)
	var wanted:=PackedStringArray()
	for i in group:
		var jobs:Array=base.ordered[i]
		wanted.append(Sim.HEROES[i]+("　·　空闲" if jobs.is_empty() else "　·　%d 件待办"%jobs.size()))
		var steps:=PackedStringArray()
		for n in jobs.size():
			var job:Dictionary=jobs[n]
			var caption:String=Sim.Days.Ledger.caption(job.label) if job.kind=="街坊委托" else job.label
			steps.append("%d. %s"%[n+1,caption])
		if not steps.is_empty():wanted.append("　→　".join(steps))
	if not check(rows==wanted,"确认页逐人列全原待办，数量、内容与顺序一致 "+str(group)):
		print("LIST want=",wanted," got=",rows)
	else:print("LIST group=",group," counts=",group.map(func(i):return base.ordered[i].size()))

func expect_confirm(prefix:String,detail:String,group:Array,allow_quick:=false)->bool:
	if not game.routes.visible:
		if allow_quick and not sim.has_route(range(5)):
			check(true,"空闲安全直入（无弹窗）")
			return false
		fail("缺少二次确认",prefix+" 未弹出确认；提示="+str(sim.message))
		return false
	var panel:Variant=game.routes.get("_panel")
	var labels:Array=panel.find_children("*","Label",true,false) if panel!=null else []
	var heading:String=""
	for l in labels:
		if l is Label and not l.text.is_empty():heading=str(l.text);break
	check(heading.begins_with(prefix),"弹窗标题应以「"+prefix+"」开头（实际「"+heading+"」）")
	expect_list(group)
	var keep:=find_button("保留原行程")
	var go:=find_button("更改行程")
	check(keep!=null and go!=null,"确认按钮「保留原行程 / 更改行程」可见")
	if keep==null or go==null:return false
	print("DIALOG ",prefix," :: ",detail," :: ",heading)
	return true

func cancel_confirm(ignore:Dictionary={})->void:
	await touch_routes("保留原行程")
	check(not game.routes.visible,"取消后弹窗关闭")
	var after:=snapshot()
	if ignore.is_empty():compare("取消后行程不变",base,after)
	else:compare_except("取消后行程不变",ignore,base,after)
	exact("取消无损",base.exact)

func accept_confirm()->void:
	exact("确认前无损",base.exact)
	check(await touch_routes("更改行程"),"实点更改行程")
	check(not game.routes.visible,"确认后弹窗关闭")

func put(zone:int,pos:Vector2,which:Array)->void:
	sim.teams=[[0,1],[2,3],[4]]
	for i in 5:sim.clear(i)
	var origin:Vector2=pos
	for i in 5:
		sim.people[i].zone=zone
		sim.people[i].p=origin
		if i<4:origin+=Sim.LINE[i+1]-Sim.LINE[i]
	sim.selected=0
	sim.pace=1.
	sim.manual=false
	sim.history.clear()
	sim.days.using=""
	sim.days.guest=""
	sim.meeting=false
	sim.story=0.
	game.ui.page=""
	game.ui.rebuild()
	var stock:Dictionary=sim.bag.dump()
	for box in stock.boxes:box.clear()
	stock.boxes[0]["热可可"]=2
	stock.boxes[0]["苹果"]=1
	stock.boxes[1]["苹果"]=1
	stock.boxes[2]["橘子汽水"]=1
	stock.boxes[5]["热可可"]=1
	stock.boxes[6]["胡萝卜"]=2
	stock.boxes[6]["牛奶"]=1
	sim.bag.restore(stock)
	saved_stock=stock

func load_stock()->void:
	var stock:Dictionary=saved_stock.duplicate(true)
	var boxes:Array=[]
	for b in saved_stock.boxes:boxes.append(b.duplicate(true))
	stock.boxes=boxes
	stock.money=150
	check(sim.bag.restore(stock),"恢复基线背包与余额")

func full_load()->void:
	put(0,Vector2(10.,22.75),[])
	load_stock()
	check(sim.bag.money==150,"重置余额 150")
	print("FIXTURE stock=",str(sim.bag.dump().boxes[0])," money=",sim.bag.money)
	var jobs=sim.days.ledger
	check(sim.days.accept(sim,jobs.offers()[1].token),"接下真实委托（给赤狐送热可可）")
	sim.select(2)
	check(sim.bag.buy(2,"牛奶","商店街"),"真实采买牛奶扣款")
	sim.visit("便利店",false,"购物","苹果",1.1,true)
	for i in 5:
		var a:Dictionary=sim.people[i]
		var n:int=24-a.tasks.size()
		for k in n:a.tasks.append(task(a.zone,a.p,"占位 %d/%d"%[i,k],"占位"))
		a.pace=1.+i*.04
	sim.selected=0
	sim.pace=1.
	sim.manual=false
	sim.history.clear()
	print("FIXTURE tasks=",sim.people.map(func(a):return a.tasks.size())," money=",sim.bag.money," teams=",str(sim.teams))
	check(sim.people.all(func(a):return a.tasks.size()==24),"五人 24 项满载")

func arcade_load(zone:int)->void:
	full_load()
	relocate_load(zone,Vector2(-49.,-54.),"电梯满载")
	sim.selected=0
	sim.pace=1.
	sim.manual=false
	sim.history.clear()

func relocate_load(zone:int,origin:Vector2,label:String)->void:
	# 换站位不删真实送货和采买。占位也逐人区分，交换同长度队列不能蒙混过关。
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=zone
		a.p=origin+Sim.LINE[i]
		for k in a.tasks.size():
			if a.tasks[k].kind=="占位":a.tasks[k]=task(zone,a.p,"%s %d/%d"%[label,i,k],"占位")
	check(sim.people[0].tasks[0].kind=="街坊委托" and sim.people[2].tasks[0].kind=="购物","送货、别队采买仍在队首")

func check_unchanged_stop()->void:
	begin("模拟时间冻结")
	var t:=[sim.time,sim.minutes,sim.days.night.active]
	check(not game.routes.visible,"冻结期间不打开确认弹窗")
	await frames(4)
	check(t==[sim.time,sim.minutes,sim.days.night.active],"确认未开时模拟时间与换日不动")
	end()

func gift_picker()->void:
	full_load()
	sim.people[0].p=sim.people[1].p+Vector2(.4,0)
	sim.people[4].p=sim.people[0].p+Vector2(.5,0)
	sim.advance(2,STEP,true)
	var stock:Dictionary=sim.bag.dump()
	var empty:=stock.duplicate(true)
	empty.boxes[0].clear()
	if not check(sim.bag.restore(empty) and sim.bag.items(0).is_empty(),"清空发送人随身包"):return
	begin("050 空包、补货、取消与系统返回后换人")
	game.ui.give(1)
	check(not game.routes.visible and "先在随身包里放件礼物" in sim.message,"空包提示补货，不开弹窗")
	exact("空包不借用其他人的苹果",base.exact)
	if not check(sim.bag.restore(stock),"原地补回两种礼物"):return
	base=snapshot()
	game.ui.give(1)
	check(await touch_routes("取消送礼") and not game.routes.visible,"点取消直接退出选物")
	exact("取消选物",base.exact)
	game.ui.give(1)
	await frames(3)
	check(find_button("苹果    × 1")!=null and find_button("更改行程")==null,"取消后重开仍在选物页")
	game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(3)
	check(not game.routes.visible,"系统返回关闭选物页")
	exact("系统返回",base.exact)
	game.ui.give(4)
	check(await touch_routes("苹果    × 1"),"返回后改送单人队伙伴")
	if await expect_confirm("送一份苹果给 "+Sim.HEROES[4]+"？","不沿用上次的 Bobo",[0]):
		exact("换收件人只到确认页",base.exact)
		# 仍在身边，只换收件人的任务顺序，重验距离不足以发现变化。
		sim.people[4].tasks.reverse()
		var changed:Dictionary=snapshot().exact
		check(changed.actors[4].tasks!=base.ordered[4] and sim.nearby(0,4),"收件人仍在近处但行程已变")
		sim.say("")
		check(await touch_routes("更改行程") and not game.routes.visible and "变了，请重新查看" in sim.message,"收件人行程变化拒绝旧确认")
		exact("不覆盖收件人的新行程，也不排送礼",changed)
	end()

	for change in ["换序","变空","收件人离开"]:
		begin("050 选物页未点第二件时"+change)
		game.ui.give(1)
		await frames(3)
		var altered:=stock.duplicate(true)
		match change:
			"换序":
				altered.boxes[0]={"苹果":1,"热可可":2}
				check(sim.bag.restore(altered) and sim.bag.items(0).keys()==["苹果","热可可"],"只对调位置，数量不变")
			"变空":
				check(sim.bag.restore(empty) and sim.bag.items(0).is_empty(),"列表尚在，包已空")
			"收件人离开":
				sim.people[1].p+=Vector2(4.,0.)
				check(not sim.nearby(0,1),"原收件人已走远")
		var before:Dictionary=snapshot().exact
		sim.say("")
		check(await touch_routes("苹果    × 1"),"触碰旧列表的苹果")
		if change=="换序" and game.routes.visible:
			if await expect_confirm("送一份苹果给 Bobo？","按物名核对，不按旧位置改送热可可",[0]):
				exact("纯换序仍只到确认页",before)
				check(await touch_routes("保留原行程") and not game.routes.visible,"换序后取消确认")
		else:
			check(not game.routes.visible and "变了，请重新查看" in sim.message,"旧选择失效，不进入确认")
		exact(change+"后无额外改动",before)
		end()
		if change=="变空":check(sim.bag.restore(stock),"恢复物品供下一次选物")

func gift_success()->void:
	full_load()
	sim.people[0].p=sim.people[1].p+Vector2(.4,0)
	sim.advance(2,STEP,true)
	check(not sim.people[2].path.is_empty(),"别队采买已有寻路进度")
	var stock:Dictionary=sim.bag.dump()
	stock.boxes[0]={"热可可":2,"苹果":2,"橘子汽水":1}
	check(sim.bag.restore(stock),"第二种礼物有两件，可检出重复扣减")
	begin("050 第二种礼物·确认后换序与实际交付")
	game.ui.give(1)
	var choices:Array=buttons(game.routes).filter(func(b):return b.is_visible_in_tree() and "×" in b.text)
	if not check(choices.size()==3 and choices[0].text=="热可可    × 2" and choices[1].text=="苹果    × 2","选物页第二种是苹果"):return
	check(await touch_routes(choices[1].text),"点选第二种")
	if not await expect_confirm("送一份苹果给 Bobo？","仅发送人换任务",[0]):return
	await accept_confirm()
	var want:Dictionary=base.exact.duplicate(true)
	var a:Dictionary=want.actors[0]
	var gift:=task(a.zone,a.p,"送礼 · 苹果","送礼","1",1.5)
	gift.gift="苹果"
	a.tasks=[gift]
	exact("只排送礼，收件人照原计划，未扣物未记账",want)
	# 原第一种与原第二种都换位置，按首件或旧下标发放均会出错。
	stock.boxes[0]={"橘子汽水":1,"热可可":2,"苹果":2}
	check(sim.bag.restore(stock) and sim.bag.items(0).keys()==["橘子汽水","热可可","苹果"],"送出前苹果移至第三位")
	want.order[0]=["橘子汽水","热可可","苹果"]
	# 冻结其余四人，只通过正式寻路、起手、计时、完成分支走发送人。
	sim.advance(0,STEP,true)
	a.busy=gift.label
	a.remaining=gift.duration
	exact("起手后仍未扣物",want)
	for n in 29:sim.advance(0,STEP,true)
	check(sim.people[0].remaining>0. and is_equal_approx(sim.people[0].remaining,STEP),"交付前尚余一步")
	for n in 29:a.remaining-=STEP
	exact("最后一步前物品、日记与收件人仍不变",want)
	sim.advance(0,STEP,true)
	a.tasks=[]
	a.busy=""
	a.remaining=0.
	a.next_idle=want.time+10.
	want.inventory.boxes[0]["苹果"]-=1
	want.inventory.boxes[1]["苹果"]+=1
	want.done["送礼"]=true
	var day:int=sim.year*10000+sim.month*100+sim.date
	if not want.diary.has(day):want.diary[day]={"lines":[],"photos":[],"cover":"","sticker":0}
	want.diary[day].lines.append({"time":int(sim.minutes),"kind":"送礼","who":[0,1],"detail":"把苹果送给了Bobo。"})
	want.book.push_front(sim.clock_text()+"  Nobi · 把苹果送给了Bobo")
	exact("交付苹果一件，给 Bobo 只记一次",want)
	for n in 40:sim.advance(0,STEP,true)
	exact("再过两个模拟秒，不二次扣物或记账",want)
	print("GIFT apples=",sim.bag.quantity(0,"苹果"),"/",sim.bag.quantity(1,"苹果")," diary=",sim.days.diary.pages.get(day,{}).get("lines",[]))

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	game.user_save="user://route_guard_%d.cfg"%Time.get_ticks_usec()
	await settle(.1)
	sim=game.sim
	await check_unchanged_stop()

	# 049 / 111 击掌：满载两处与拥挤窄路反例
	full_load()
	begin("049 家中击掌")
	sim.select(0)
	sim.people[0].p=sim.people[1].p+Vector2(.5,0)
	sim.days.guest="赤狐"
	base=snapshot()
	game.ui.high_five(1)
	if await expect_confirm("和 Bobo 击掌？","两人待办与客人",[0,1]):
		await cancel_confirm()
		game.ui.high_five(1)
		if await expect_confirm("和 Bobo 击掌？","再次触发",[0,1]):
			await accept_confirm()
			check(sim.people[0].tasks.size()==1 and sim.people[1].tasks.size()==1,"确认只替换涉及两人")
			check([2,3,4].all(func(i):return sim.people[i].tasks.size()==24),"其余三人行程不动")
			expect_clap()
	end()

	full_load()
	relocate_load(1,Vector2(5.6,5.2),"客厅")
	begin("049 客厅室内击掌")
	game.ui.high_five(1)
	if await expect_confirm("和 Bobo 击掌？","客厅送货途中",[0,1]):
		await cancel_confirm()
		game.ui.high_five(1)
		if await expect_confirm("和 Bobo 击掌？","客厅再次触发",[0,1]):
			await accept_confirm()
			expect_clap()
	end()

	full_load()
	begin("111 街边击掌·广场")
	sim.teams=[[0,1],[2,3],[4]]
	relocate_load(0,Vector2(-49,-9),"广场")
	sim.selected=0
	base=snapshot()
	game.ui.high_five(1)
	if await expect_confirm("和 Bobo 击掌？","广场站位",[0,1]):
		await cancel_confirm()
		game.ui.high_five(1)
		if await expect_confirm("和 Bobo 击掌？","广场再次触发",[0,1]):
			await accept_confirm()
			expect_clap()
	end()

	full_load()
	begin("111 窄路拥挤反例")
	sim.teams=[[0,1],[2,3],[4]]
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=0
		sim.people[i].p=Vector2(-60.2,-40.5)+Vector2(.1*i,.08*i)
		for k in 24:sim.people[i].tasks.append({"z":0,"goal":sim.people[i].p,"label":"窄路 %d"%k,"kind":"占位","item":"","duration":0.})
	sim.selected=0
	sim.people[1].p=Vector2(-60.2,-40.5)
	base=snapshot()
	game.ui.high_five(1)
	if game.routes.visible:
		check(false,"窄路站位先安全拒绝，不应弹确认")
		await touch_routes("保留原行程")
	elif sim.message=="换个宽敞点的地方吧":
		check(true,"安全拒绝且不改行程")
		compare("窄路安全拒绝后行程不变")
		exact("窄路拒绝",base.exact)
	else:
		fail("窄路反例",str(sim.message))
	end()

	# 050 送礼：两种礼物选第二件，移走、换序、读档突变
	full_load()
	begin("050 送礼·选第二件与确认前突变")
	sim.select(0)
	sim.people[0].p=sim.people[1].p+Vector2(.4,0)
	base=snapshot()
	game.ui.give(1)
	var pick_panel:Variant=game.routes.get("_panel")
	var pick_labels:Array=pick_panel.find_children("*","Label",true,false) if pick_panel!=null else []
	var pick_title:String=""
	for l in pick_labels:
		if l is Label and not l.text.is_empty():pick_title=str(l.text);break
	check(game.routes.visible and "挑一件礼物" in pick_title,"先弹选物（实际 "+pick_title+"）")
	var items:Array=buttons(game.routes).filter(func(b):return b is Button and (b.text.begins_with("热可可") or b.text.begins_with("苹果") or b.text.begins_with("橘子汽水")))
	check(items.size()>=2,"随身包至少两种礼物可选")
	if items.size()>=2:
		var first:String=items[0].text.split("    ")[0]
		var second:String=items[1].text.split("    ")[0]
		if first==second:second=items[-1].text.split("    ")[0]
		await touch_routes(second)
		if await expect_confirm("送一份","确认第二件礼物",[0]):
			await cancel_confirm({"position[0]":true})
			game.ui.give(1)
			check(await touch_routes(second),"取消后再选同一种礼物")
			var before:=snapshot()
			var moved:bool=sim.bag.transfer(0,4,second)
			check(moved,"确认前移走所选 "+second)
			var altered:Dictionary=snapshot().exact
			if await expect_confirm("送一份","突变应退回",[0]):
				await touch_routes("更改行程")
				check(moved and before.bags!=snapshot().bags and "变了，请重新查看" in sim.message,"确认前突变被退回且不扣物")
				compare_except("确认前移走后行程不变",{"bags":true,"position[0]":true},before)
				exact("突变退回，除手动转移外无额外扣物",altered)
	end()

	full_load()
	begin("050 送礼·换顺序")
	sim.select(0)
	sim.people[0].p=sim.people[1].p+Vector2(.4,0)
	base=snapshot()
	game.ui.give(1)
	check(await touch_routes("热可可"),"选热可可")
	check(game.routes.visible,"进入送礼确认")
	await expect_confirm("送一份热可可给 Bobo？","确认页保持打开，移走热可可",[0])
	var stock:Dictionary=sim.bag.dump()
	stock.boxes[0].erase("热可可")
	stock.boxes[0]["苹果"]=1
	stock.boxes[0]["橘子汽水"]=1
	check(sim.bag.restore(stock),"确认前调换随身包顺序并移走热可可")
	var swapped:Dictionary=snapshot().exact
	check(await touch_routes("更改行程"),"换序后实点原确认")
	check(not game.routes.visible and "变了，请重新查看" in sim.message,"换序移走后退回")
	exact("换序移走后不改送苹果",swapped)
	var changed:bool=not sim.people[0].tasks.any(func(t):return t.kind=="送礼")
	if not changed:
		check(false,"换序突变不应排送礼；实际提示="+str(sim.message))
	else:
		check(true,"换序移走后旧礼物未排入任务")
		compare_except("换序突变后原行程不变",{"bags":true},base)
	end()

	full_load()
	begin("050 送礼·读档突变")
	sim.select(0)
	sim.people[0].p=sim.people[1].p+Vector2(.4,0)
	game.ui.give(1)
	check(await touch_routes("热可可"),"选热可可")
	game.routes.dismiss()
	check(not game.routes.visible,"模拟读档前先关弹窗")
	check(sim.save_at(game.user_save),"写入隔离档")
	var loaded:ConfigFile=ConfigFile.new()
	check(loaded.load(game.user_save)==OK,"隔离档可读")
	check(loaded.get_value("life","bag").boxes[0]["热可可"]==2,"读档后热可可仍在包内")
	sim.bag.restore(loaded.get_value("life","bag"))
	game.ui.give(1)
	check(game.routes.visible,"读档后可重新送礼")
	end()

	await gift_picker()
	await gift_success()
	end()

	# 120 招待
	full_load()
	begin("120 招待")
	game.celebrate()
	if await expect_confirm("叫大家回家团聚？","五人满载与客人",range(5)):
		await cancel_confirm()
		game.celebrate()
		if await expect_confirm("叫大家回家团聚？","再次触发",range(5)):
			await accept_confirm()
			check(sim.meeting or sim.people.all(func(a):return a.tasks.size()==1),"确认后五人集合")
			expect_meeting()
	end()

	full_load()
	sim.days.guest="赤狐"
	begin("120 邀客后集合")
	game.celebrate()
	if await expect_confirm("招待小枫 · 空手团聚","客人尚未入席",range(5)):
		await cancel_confirm()
		game.celebrate()
		if await expect_confirm("招待小枫 · 空手团聚","只安排回家",range(5)):
			await accept_confirm()
			expect_meeting()
	end()

	# 146 忙时拒绝与空闲进出
	full_load()
	for place in ["抱鼓熊","大灯笼"]:
		begin("146 忙时近景 "+place)
		game.north.toggle(sim,place)
		check(game.north.active=="" and "先停下脚步" in sim.message,"忙时安全拒绝 "+place)
		compare("忙时近景不变")
		end()
	put(0,Vector2(-58.7,-40.5),[])
	for place in ["抱鼓熊","大灯笼"]:
		begin("146 空闲进出 "+place)
		sim.selected=0
		sim.people[0].p=Vector2(-58.7,-40.5) if place=="抱鼓熊" else Vector2(-39.4,-40.5)
		sim.people[1].p=sim.people[0].p
		base=snapshot()
		game.north.toggle(sim,place)
		check(game.north.active==place,"空闲可进 "+place)
		game.north.toggle(sim,place)
		check(game.north.active=="","再次点可退出 "+place)
		compare_except("空闲进出不改行程",{"position[1]":true},base)
		end()

	# 171 保留 23 项，再测满载。用实际装盒的便当检出清空或换人。
	put(1,Vector2(14.55,2.05),[])
	var kitchen=sim.days.kitchen
	var dish:int=kitchen.cook(sim,kitchen.Recipes.recipe("胡萝卜浓汤"))
	check(dish>=0 and kitchen.pack(sim,dish,1,"竹编盒",0),"给 Bobo 装一份真实便当")
	await picnic(23)
	await picnic(24)
	await lifts()

func picnic(count:int)->void:
	full_load()
	relocate_load(0,River.PAVILION,"野餐")
	sim.pace=2.
	for a in sim.people:a.tasks.resize(count)
	begin("171 野餐等大家 %d 项"%count)
	check(sim.days.kitchen.packs.size()==1,"集合前便当非空")
	check(River.at_shelter(sim.actor()),"站位在真正河畔野餐亭")
	game.ui.river_menu.tab=2
	game.ui.river_menu.page(game.ui)
	game.ui.rebuild()
	var picnic_buttons:Array=buttons(game.ui).filter(func(b):return b is Button and b.text=="等大家一起")
	check(picnic_buttons.size()>0,"野餐亭可见「等大家一起」；页面="+str(game.ui.page))
	base=snapshot()
	game.ui.river_menu._invite()
	if await expect_confirm("等大家一起野餐？","分队合并",range(5)):
		await cancel_confirm()
		game.ui.river_menu._invite()
		if await expect_confirm("等大家一起野餐？","再次触发",range(5)):
			await accept_confirm()
			check(sim.teams==[[0,1,2,3,4]],"确认才合并五人一队")
			expect_picnic()
	end()

func lifts()->void:
	# 177 电梯：底层直调、追加满载、满员与不是队长
	arcade_load(4)
	begin("177 电梯底层直调")
	base=snapshot()
	check(not sim.visit("二楼电梯") and "还有行程" in sim.message,"忙时拒绝直调")
	compare("直调拒绝后行程不变")
	exact("直调无损",base.exact)
	end()

	arcade_load(4)
	begin("177 电梯追加满载")
	base=snapshot()
	check(not sim.visit("二楼电梯",true),"追加满载拒绝")
	compare("追加满载后原队列不变")
	exact("满载无损",base.exact)
	end()

	arcade_load(4)
	sim.people[0].tasks.pop_back()
	sim.pace=2.
	game.ui.append=true
	begin("177 菜单追加·仅跟队者满载")
	game.ui.travel("二楼电梯")
	check(not game.routes.visible and "Bobo 的待办已满" in sim.message,"指出真正满载者，不弹覆盖确认")
	exact("队首也不半追加",base.exact)
	end()

	sim.people[1].tasks.pop_back()
	sim.advance(0,STEP,true)
	check(not sim.people[0].path.is_empty(),"队首送货已有寻路进度")
	begin("177 菜单追加·各剩一格")
	game.ui.travel("二楼电梯")
	check(not game.routes.visible and sim.message=="二楼电梯 已排在本队待办末尾","说明追加到末尾")
	expect_lift([0,1],true)
	end()
	begin("177 菜单追加·再次满载")
	game.ui.travel("二楼电梯")
	check(not game.routes.visible and "Nobi 的待办已满" in sim.message,"追加后已满拒绝再加")
	exact("再次追加拒绝无损",base.exact)
	game.ui.append=false
	end()

	arcade_load(4)
	begin("177 菜单 travel 满员")
	game.ui.travel("二楼电梯")
	if await expect_confirm("本队现在去二楼电梯？","满员电梯",[0,1]):
		await cancel_confirm()
		game.ui.travel("二楼电梯")
		if await expect_confirm("本队现在去二楼电梯？","再次触发",[0,1]):
			await accept_confirm()
			check(sim.people[0].zone==5 and sim.people[1].zone==5,"确认后本队换层")
			check(sim.people[2].zone==4 and sim.people[3].zone==4 and sim.people[4].zone==4,"别队未动")
			expect_lift([0,1],false)
	end()

	arcade_load(4)
	begin("177 不是队长已满")
	sim.selected=2
	base=snapshot()
	game.ui.travel("二楼电梯")
	if await expect_confirm("本队现在去二楼电梯？","非队长已满",[2,3]):
		await cancel_confirm()
	end()

	arcade_load(4)
	sim.select(3)
	begin("177 第二队由跟队者发起")
	game.ui.travel("二楼电梯")
	if await expect_confirm("本队现在去二楼电梯？","按原队序列人，发起者先下梯",[2,3]):
		await accept_confirm()
		expect_lift([3,2],false)
	end()

	arcade_load(4)
	begin("177 空闲确认")
	for i in 5:sim.clear(i)
	base=snapshot()
	game.ui.travel("二楼电梯")
	if game.routes.visible:
		if await expect_confirm("本队现在去二楼电梯？","空闲电梯",[0,1]):
			await accept_confirm()
			check(sim.people[0].zone==5 and sim.people[1].zone==5,"空闲本队换层")
	else:
		check(sim.people[0].zone==5 and sim.people[1].zone==5,"空闲安全直入电梯")
	expect_lift([0,1],false)
	end()

	# 焦点与系统返回
	arcade_load(4)
	begin("焦点与系统返回")
	game.ui.travel("二楼电梯")
	check(game.routes.visible,"弹窗已开")
	game._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not game.routes.visible,"焦点移出关闭弹窗")
	compare("焦点移出不改行程")
	game.ui.travel("二楼电梯")
	check(game.routes.visible,"再次打开")
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if game.routes.visible:
		fail("系统返回关闭弹窗","NOTIFICATION_WM_GO_BACK_REQUEST 后弹窗仍开")
		await touch_routes("保留原行程")
	else:
		check(true,"系统返回关闭弹窗")
	compare("系统返回不改行程",base)
	end()

	print("ROUTE_GUARD checks=",checks," faults=",faults," skips=",skips)
	game.queue_free()
	quit(1 if faults else 0)
