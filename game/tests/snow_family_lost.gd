extends SceneTree
## 仅在隔离副本无头运行。用实际住宅寻路、生活存档、伙伴页回调，不接触玩家槽位。
const Sim=preload("res://snow_street/life_state.gd")
const Habits=preload("res://snow_street/friend_habits.gd")
const Lost=preload("res://snow_street/family_lost.gd")
const Menu=preload("res://snow_street/friend_habits_menu.gd")
const SLOT:="user://family_lost_test.cfg"
var sim:Sim
var paths:Array
var checks:=0
var failed:=0

class Page extends RefCounted:
	## 只替换容器和样式，按钮内容、绑定、确认和重建使用真实伙伴页。
	var sim
	var phone:=true
	var page:="伙伴心情"
	var badge:=Label.new()
	var content:=VBoxContainer.new()
	var menu:=Menu.new()

	func style(_color:String,_pad:int)->StyleBoxFlat:return StyleBoxFlat.new()
	func dress_page(_color:String)->void:pass
	func show_page(target:String)->void:page=target
	func label(parent:Node,words:String,_size:int,_color:String)->Label:
		var line:=Label.new()
		line.text=words
		parent.add_child(line)
		return line

	func bar(parent:Node)->HBoxContainer:
		var row:=HBoxContainer.new()
		parent.add_child(row)
		return row

	func button(parent:Node,words:String,action:Callable,_active:=false,_size:=16)->Button:
		var b:=Button.new()
		b.text=words
		for key in ["normal","hover","pressed"]:b.add_theme_stylebox_override(key,StyleBoxFlat.new())
		b.pressed.connect(action)
		parent.add_child(b)
		return b

	func rebuild()->void:
		for child in content.get_children():
			content.remove_child(child)
			child.queue_free()
		menu.page(self)

	func find(words:String)->Button:
		for b in content.find_children("*","Button",true,false):
			if b.text==words and not b.disabled:return b
		return null

	func press(words:String)->bool:
		var b:=find(words)
		if b==null:return false
		b.pressed.emit()
		return true

func _initialize()->void:
	var path:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "/builds/verify/" in path:
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)

func fresh()->void:
	sim=Sim.new(paths)
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.minutes=730.
	sim.date=25
	sim.teams=[[0],[1],[2],[3],[4]]
	for i in 5:
		sim.people[i].zone=1
		sim.people[i].p=Sim.PARTY[i]
		sim.people[i].look=12
	check(sim.days.ledger.purchase("globe",sim.bag) and sim.bag.take_drink(0,"草莓奶昔",20261225),"准备非空收藏、冰箱和随身包")

func inventory()->Array:
	return [sim.bag.dump(),sim.days.ledger.dump(),sim.days.purse.save(),sim.days.furniture.save(),sim.days.placed.duplicate()]

func walk(name:String)->void:
	var spot:Array=Sim.Plan.PLACES[name]
	var p:=Vector2(spot[1],spot[2])
	check(sim.order(spot[0],p,"走到"+name,true),"追加步行 "+name)
	for frame in 600:
		sim.update(.1,Vector2.ZERO,true)
		if sim.actor().tasks.is_empty() and not sim.actor().moving:break
	check(sim.actor().zone==spot[0] and sim.actor().p.distance_to(p)<.16 and sim.actor().tasks.is_empty(),"实际到达 "+name)

func journey()->void:
	fresh()
	var before:=inventory()
	var lost:=sim.days.habits.lost
	sim.days.tale.key="lunch"
	check(not lost.act(sim,"start") and sim.days.habits.save().is_empty(),"午饭前不介入")
	sim.days.tale.key="end"
	sim.select(2)
	check(not lost.act(sim,"start"),"失主不自问自答")
	sim.select(0)
	check(lost.act(sim,"start") and lost.step==Lost.ASK and "沙发" in Lost.REQUEST,"从 Bibi 的最后一次使用场景开始")
	check(not lost.act(sim,"start") and not lost.act(sim,"冰箱") and not lost.act(sim,"return"),"原地连按不能结算")
	check(not lost.act(sim,"ask",0) and not lost.act(sim,"ask",2) and not lost.act(sim,"ask",5),"不能询问自己、失主或不存在的对象")
	sim.people[1].zone=2
	check(not lost.act(sim,"ask",1),"楼上同坐标不能问")
	sim.people[1].zone=1
	sim.queue(1,1,Vector2(5.1,4.4),"朋友自己的事")
	var queue:Array=sim.people[1].tasks.duplicate(true)
	check(not lost.act(sim,"ask",1) and sim.people[1].tasks==queue,"忙碌伙伴保留行程")
	check(lost.act(sim,"ask",3) and "餐桌" in lost.hint(sim) and "沙发" in lost.hint(sim),"伙伴给出两处线索")
	check(not lost.act(sim,"餐桌") and not lost.act(sim,"ask",4),"远程查找和重复询问无效")
	walk("沙发")
	check(lost.act(sim,"沙发") and "毯子" in lost.message and lost.step==Lost.TABLE,"错把毛毯当成兔耳，仍能继续")
	walk("冰箱")
	check(lost.act(sim,"冰箱") and lost.step==Lost.TABLE and "餐桌" in lost.message,"先猜中冰箱也要找依据")
	walk("餐桌")
	sim.pace=0.
	check(not lost.act(sim,"餐桌") and lost.step==Lost.TABLE,"游戏暂停不推进")
	sim.pace=1.
	check(lost.act(sim,"餐桌") and lost.step==Lost.FRIDGE and "冰箱" in lost.hint(sim),"桌上抄写痕迹指向冰箱")
	check(not lost.act(sim,"冰箱"),"原地不可跨家具")
	check(lost.act(sim,"pause") and not lost.act(sim,"餐桌"),"主动暂离")
	sim.teams=[[0,3],[1,2,4]]
	sim.detach(3)
	sim.select(3)
	sim.minutes=1439.99
	sim.update(.1,Vector2.ZERO,true)
	check(sim.date==26 and sim.save_at(SLOT) and sim.read_at(SLOT),"分队、换人、跨日保存后重进")
	check(not lost.act(sim,"resume") and sim.days.habits.lost.paused,"旧状态不能操作新档")
	lost=sim.days.habits.lost
	check(lost.act(sim,"resume") and lost.step==Lost.FRIDGE and lost.witness==3 and lost.finder==0,"同一个人接回同一条线索")
	check(not lost.act(sim,"餐桌") and "Nobi" in lost.blocked(sim),"换人不会转移临时物件")
	sim.select(0)
	walk("冰箱")
	check(lost.act(sim,"冰箱") and lost.step==Lost.FOUND and not lost.act(sim,"冰箱"),"到场只找回一次")
	check(not lost.act(sim,"return") and inventory()==before,"远程不能归还，实物不变")
	check(sim.save_at(SLOT) and sim.read_at(SLOT) and sim.days.habits.lost.step==Lost.FOUND,"找到未还可存取")
	lost=sim.days.habits.lost
	walk("客厅")
	sim.queue(2,1,Vector2(6.8,4.5),"Bibi 正在忙")
	queue=sim.people[2].tasks.duplicate(true)
	check(not lost.act(sim,"return") and sim.people[2].tasks==queue,"不打断失主任务")
	for frame in 30:sim.update(.1,Vector2.ZERO,true)
	check(lost.act(sim,"return") and "磁贴" in lost.hint(sim) and not lost.active(),"面对失主归还并解释去向")
	check(not lost.act(sim,"return") and not lost.act(sim,"start") and not lost.act(sim,"abandon"),"结局不重复、不清除")
	var lines:Array=sim.days.diary.pages.get(20261226,{}).get("lines",[])
	check(lines.size()==1 and lines[0].who==[0,2] and lines[0].kind=="失物招领","实际归还才记一条日记")
	check(sim.save_at(SLOT) and sim.read_at(SLOT) and sim.days.habits.lost.step==Lost.DONE and inventory()==before,"重进仍已归还，背包、收藏、钱包、家具均保留")

func saves()->void:
	fresh()
	var habits:=sim.days.habits
	var blank:=sim.snapshot()
	habits._roll_day(sim)
	var old:=habits.save()
	check(not old.has("lost") and not old.has("declined"),"未参与时保持旧习惯档格式")
	var lost:=habits.lost
	check(lost.act(sim,"start") and lost.act(sim,"ask",1),"建立存档样本")
	var state:=habits.save()
	for bad in [null,{},[],true,{"step":1}]:
		var data:=state.duplicate(true)
		data.lost=bad
		check(not habits.restore(data) and habits.save()==state,"拒绝非完整寻物记录 "+str(bad))
	for field in ["step","finder","witness","paused","extra"]:
		var data:=state.duplicate(true)
		data.lost[field]=null
		check(not habits.restore(data) and habits.save()==state,"异常字段原子拒绝 "+field)
	for edit in [{"step":Lost.IDLE},{"step":6},{"step":1.0},{"step":Lost.ASK},{"finder":5},{"finder":2},{"finder":false},{"witness":-1},{"witness":0},{"witness":2},{"witness":5},{"step":Lost.DONE,"paused":true}]:
		var data:=state.duplicate(true)
		data.lost.merge(edit,true)
		check(not habits.restore(data) and habits.save()==state,"越界或矛盾进度 "+str(edit))
	var slot:=sim.snapshot()
	var corrupt:=sim.snapshot()
	var days:Dictionary=corrupt.get_value("life","days")
	days.habits.lost.finder=2
	corrupt.set_value("life","days",days)
	check(not sim.read_config(corrupt) and sim.days.habits==habits and habits.save()==state,"整档拒绝失主兼任查找者")
	check(habits.restore(old) and habits.save()==old and not habits.lost.active(),"旧版习惯档清空新状态")
	check(sim.read_config(slot) and sim.days.habits.lost.active() and sim.read_config(blank) and not sim.days.habits.lost.active(),"反复切换不串档")
	days=blank.get_value("life","days")
	days.erase("habits")
	blank.set_value("life","days",days)
	check(sim.read_config(blank) and sim.days.habits.save().is_empty(),"无 habits 的更早旧档也能读取")

func callbacks()->void:
	fresh()
	var ui:=Page.new()
	ui.sim=sim
	ui.rebuild()
	var before:=inventory()
	var lost:=sim.days.habits.lost
	check(ui.press("帮 Bibi 找书签") and ui.press("问问 Bobo") and lost.step==Lost.TABLE,"伙伴页主动接下、询问")
	check(ui.find("查看餐桌")==null and ui.find("查看冰箱")==null,"没有远程查找按钮")
	check(ui.press("稍后再找") and lost.paused and ui.press("继续找") and not lost.paused,"暂停并恢复")
	walk("餐桌")
	ui.rebuild()
	check(ui.press("查看餐桌") and lost.step==Lost.FRIDGE,"现场按钮查到便签")
	walk("冰箱")
	ui.rebuild()
	check(ui.press("查看冰箱") and lost.step==Lost.FOUND,"现场按钮取到临时书签")
	var found:=sim.snapshot()
	sim.queue(0,1,Vector2(5.4,4.7),"正要去客厅")
	sim.queue(2,1,Vector2(5.5,4.3),"Bibi 出发")
	var tasks:Array=sim.people.map(func(a):return a.tasks.duplicate(true))
	check(ui.press("放弃寻物") and ui.press("保留线索") and lost.step==Lost.FOUND,"取消放弃不丢进度")
	check(ui.press("放弃寻物"),"放弃需要确认")
	var stale:=ui.find("确认放弃")
	var slot:=sim.snapshot()
	check(sim.read_config(slot),"确认期间切档")
	if stale:stale.pressed.emit()
	lost=sim.days.habits.lost
	check(stale!=null and lost.step==Lost.FOUND,"切档后旧确认回调无效")
	ui.rebuild()
	check(ui.find("确认放弃")==null and ui.press("放弃寻物") and ui.press("确认放弃"),"新档重新确认才放弃")
	check(not lost.active() and not sim.days.habits.save().has("lost") and sim.days.diary.pages.is_empty(),"放弃清除全部临时状态、不入册")
	check(inventory()==before and tasks==sim.people.map(func(a):return a.tasks),"放弃不扣真实物件、不清两人行程")
	check(sim.read_config(found),"恢复找回待还的另一份进度")
	ui.rebuild()
	check(ui.find("把书签交还给 Bibi")==null,"远离 Bibi 不显示交还按钮")
	walk("客厅")
	ui.rebuild()
	check(ui.press("把书签交还给 Bibi") and sim.days.habits.lost.step==Lost.DONE,"伙伴页亲手交还")
	var thanked:=false
	for line in ui.content.find_children("*","Label",true,false):
		if line.text==Lost.ENDING:thanked=true
	check(thanked and ui.find("帮 Bibi 找书签")==null and inventory()==before,"归还当场显示去向、无重复接取")
	ui.content.free()
	ui.badge.free()

func invitations()->void:
	fresh()
	var h:=sim.days.habits
	for i in [2,4]:sim.people[i].auto=true
	h.schedule(sim,2)
	var first:=h.invite.duplicate(true)
	check(not first.is_empty() and first.index==0 and "读到" in h.Choices.activity(first.lead,first.index,true)[4],"Bibi 主动讲出想邀读的理由")
	if first.is_empty():return
	check(h.respond(sim,"later",first.id) and not h.respond(sim,"later",first.id) and not h.can_accept(sim),"稍后只延一次，不能连按")
	sim.time=h.invite.start
	check(h.can_accept(sim) and h.count==1 and h.respond(sim,"decline",first.id),"延时到点可婉拒，仍只占一个窗口")
	sim.time=h.next_offer
	h.schedule(sim,2)
	var second:=h.invite.duplicate(true)
	check(not second.is_empty() and second.index!=first.index and h.respond(sim,"accept",second.id),"后一次提议换活动")
	if second.is_empty():return
	sim.queue(4,1,Vector2(5.4,4.4),"已排在后面")
	var tail:Dictionary=sim.people[4].tasks.back().duplicate(true)
	check(h.cancel(sim,second.id) and sim.people[4].tasks==[tail] and h.runs.is_empty(),"中止仅移除邀约，保留后续行程")
	var state:=h.save()
	check(h.restore(state) and sim.days.diary.pages.is_empty(),"婉拒和中止可重读且不入册")
	for bad in [null,[],[{}],[state.declined[0],state.declined[0]]]:
		var data:=state.duplicate(true)
		data.declined=bad
		check(not h.restore(data) and h.save()==state,"无效婉拒记录整段回滚 "+str(bad))
	sim.date+=1
	h.update(sim,.1)
	check(h.count==0 and h._already_asked(2,4,first.index) and h._already_asked(2,4,second.index),"隔天不重发较早婉拒或中止的组合")
	sim.date+=1
	h.update(sim,.1)
	check(h.declined.is_empty() and not h._already_asked(2,4,first.index),"婉拒不永久封锁")
	fresh()
	h=sim.days.habits
	for i in [2,4]:sim.people[i].auto=true
	h.schedule(sim,2)
	sim.time+=Habits.OFFER_TIME
	check(not h.respond(sim,"later") and not h.respond(sim,"decline") and not h.respond(sim,"accept"),"过期同帧不能续期、婉拒或接单")
	h.update(sim,.1)
	check(h.invite.is_empty() and h.declined.is_empty(),"过期收起不伪造婉拒")

func run()->void:
	var district:Node=load("res://snow_street/district.scn").instantiate()
	paths=district.get_meta("paths")
	district.free()
	journey()
	saves()
	callbacks()
	invitations()
	print("SNOW_FAMILY_LOST checks=",checks," failures=",failed)
	quit(1 if failed else 0)
