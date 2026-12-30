extends SceneTree
## 只驱动隔离副本的菜单和模拟时钟，不启动窗口，不读玩家档。
const Life=preload("res://snow_street/life.tscn")
const Sim=preload("res://snow_street/life_state.gd")
const Work=preload("res://snow_street/family_housework.gd")
const SAVE:="user://chores.cfg"
var game
var ui
var s:Sim
var checks:=0
var errors:=0

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").simplify_path().to_lower().trim_suffix("/")+"/"
	var data:=ProjectSettings.globalize_path("user://").replace("\\","/").simplify_path().to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not data.begins_with(base):
		printerr("只在独立工程 builds/verify 下的隔离存档中无头静音运行")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	print("OK " if ok else "FAIL ",label)
	if not ok:errors+=1
	return ok

func button(title:String)->Button:
	for b:Button in ui.content.find_children("*","Button",true,false):
		if b.text==title:return b
	return null

func press(title:String)->bool:
	var b:=button(title)
	if not check(b!=null and not b.disabled,"按钮 · "+title):return false
	b.pressed.emit()
	return true

func summary(title:String)->String:
	var b:=button(title)
	return b.get_node("Summary").text if b and b.has_node("Summary") else ""

func icon(title:String)->String:
	var b:=button(title)
	return b.get_node("DailyIcon").kind if b and b.has_node("DailyIcon") else ""

func disabled(title:String)->bool:
	var b:=button(title)
	return b!=null and b.disabled

func chores()->void:
	if ui.page!="生活":ui.show_page("生活")
	if ui.daily.life_tab!="家务":press("家务")
	else:ui.rebuild()

func setup(place:String)->void:
	if ui.page!="":ui.show_page("")
	s.teams=[[0],[1],[2],[3],[4]]
	s.select(0)
	s.dirty_dishes=0
	s.dirt=true
	s.done.folded=false
	s.done.shared_bed=true
	s.minutes=540.
	s.book.clear()
	var point:Array=Sim.Plan.PLACES[place]
	for i in 5:
		s.clear(i)
		s.people[i].zone=point[0]
		s.people[i].p=Vector2(point[1],point[2])
		s.people[i].auto=false

func step(n:=1)->void:
	for j in n:s.update(.1,Vector2.ZERO,true)

func reload_game()->bool:
	return check(s.save_at(SAVE) and s.read_at(SAVE),"隔离存档重读")

func wash()->void:
	setup("厨房")
	chores()
	check(disabled("洗碗") and "干净" in summary("洗碗"),"空水池不派工")
	ui.task("厨房","洗碗",3.)
	check(s.actor().tasks.is_empty() and "干净" in ui.notice_text,"绕过灰键仍拒绝")
	s.queue(0,1,s.actor().p,"原任务")
	check(not s.visit("厨房",false,"洗碗","",3.,true) and s.actor().tasks.front().label=="原任务","空池直接派工也不覆盖原行程")
	s.clear(0)
	s.dirty_dishes=1
	chores()
	var old:=button("洗碗")
	if not check(old!=null and "1 只" in summary("洗碗"),"单碗数量"):return
	s.dirty_dishes=0
	old.pressed.emit()
	check(s.actor().tasks.is_empty(),"点下前最后一只已洗完")
	s.dirty_dishes=1
	chores()
	var dirty_icon:=icon("洗碗")
	if not press("洗碗"):return
	ui.task("厨房","洗碗",3.)
	check(s.actor().tasks.size()==1 and disabled("洗碗") and "接下" in ui.notice_text,"连按只派一次")
	s.select(1)
	ui.task("厨房","洗碗",3.)
	check(s.actor().tasks.is_empty() and s.HEROES[0] in ui.notice_text,"换人不重复领同一池碗")
	s.select(0)
	step(12)
	check(s.actor().busy=="洗碗" and s.dirty_dishes==1,"执行中不预扣")
	s.clear(0)
	check(s.dirty_dishes==1 and s.book.is_empty(),"中断不扣不报完成")
	chores()
	if not press("洗碗"):return
	step(35)
	chores()
	check(s.dirty_dishes==0 and "洗净了 1 只碗" in s.message and s.book.size()==1,"单碗只结算一次")
	check(disabled("洗碗") and icon("洗碗")!=dirty_icon and "干净" in summary("洗碗"),"碗洗完后图标与状态一起变化")
	s.dirty_dishes=5
	chores()
	if not press("洗碗"):return
	step(35)
	check(s.dirty_dishes==0 and "洗净了 5 只碗" in s.message and s.book.size()==2,"五只碗一回洗完，只记一笔")
	s.dirty_dishes=5
	ui.task("厨房","洗碗",3.)
	step(8)
	s.dirty_dishes+=1
	if not reload_game():return
	step(28)
	check(s.dirty_dishes==1 and "洗净了 5 只" in s.message and "还剩 1 只" in s.message,"五碗中途添一只，读档后只洗原五只")
	ui.task("厨房","洗碗",3.)
	step(5)
	if not check(s.actor().busy=="洗碗","最后一只重新开洗"):return
	var invalid:=s.snapshot()
	var people:Array=invalid.get_value("life","people").duplicate(true)
	people[0].tasks[0].wash_count="5"
	invalid.set_value("life","people",people)
	check(not s.read_config(invalid) and s.actor().tasks[0].wash_count==1,"无效的开洗数量拒读，当前任务不变")
	s.actor().tasks.front().erase("wash_count")
	if not reload_game():return
	step(32)
	check(s.dirty_dishes==0 and "水池空了" in s.message,"旧档无开洗数量，仍可洗完")
	var before:=s.book.size()
	s.queue(1,1,s.people[1].p,"洗碗","洗碗","",3.)
	step()
	check(s.people[1].tasks.is_empty() and s.book.size()==before,"旧待办到达时无碗不空洗、不记功")

func tidy()->void:
	setup("客厅")
	chores()
	var broom:=icon("扫地")
	if not press("扫地"):return
	step(12)
	check(s.dirt and s.actor().busy=="扫地","扫地未完成保留碎屑")
	step(35)
	chores()
	check(not s.dirt and "碎屑" in s.message and "干净" in summary("再扫一遍") and icon("再扫一遍")!=broom,"扫完地面与图标同步")
	if not press("再扫一遍"):return
	step(45)
	check("又扫了一遍" in s.message,"重扫不虚报碎屑")
	setup("卧室")
	chores()
	var quilt:=icon("叠被子")
	if not press("叠被子"):return
	step(34)
	chores()
	check(s.done.folded and "已叠好" in summary("铺被子") and icon("铺被子")!=quilt,"叠被后换为铺被入口")
	if not press("铺被子"):return
	step(35)
	chores()
	check(not s.done.folded and "铺平" in s.message and "已铺平" in summary("叠被子"),"铺平被子后可再叠")
	for j in Sim.TASK_LIMIT:s.queue(0,2,s.actor().p,"原任务")
	var before:Array=s.actor().tasks.duplicate(true)
	ui.task("客厅","扫地",4.)
	check(s.actor().tasks==before and "已满" in ui.notice_text,"满 24 项拒绝家务并保留队列")

func bath_queue()->void:
	setup("浴室")
	s.teams=[[0,1,2,3,4]]
	chores()
	if not press("双人浴缸"):return
	step(6)
	check(Work.bathing(s,"浴室")==2 and s.people[0].tasks[0].seat!=s.people[1].tasks[0].seat,"双人入浴，座号互斥")
	s.select(2)
	chores()
	check("2/2" in summary("双人浴缸"),"第三只看见满员")
	if not press("双人浴缸"):return
	check("排队" in s.message and "1 只" in s.message and s.people[0].tasks.size()==1 and s.people[3].tasks.is_empty(),"同队第三只单独排队，不重复派同伴")
	step(5)
	check(s.actor().bath_wait and s.current(2)=="等浴缸" and Work.bathing(s,"浴室")==2,"第三只排队不占座")
	ui.bath(false)
	check(s.actor().tasks.size()==1 and "已安排" in ui.notice_text,"不重复排队")
	ui.task("客厅","扫地",4.)
	check(s.actor().bath_wait and s.actor().tasks.size()==2,"追加不抹排队状态")
	chores()
	if not press("退出排队"):return
	check(not s.actor().bath_wait and s.actor().tasks.size()==1 and s.actor().tasks.front().kind=="扫地" and "退出排队" in ui.notice_text,"退出只撤排队项")
	s.clear(2)
	ui.bath(false)
	step(4)
	for i in 2:s.people[i].tasks[0].erase("seat")
	if not reload_game():return
	check(s.people[0].tasks[0].seat!=s.people[1].tasks[0].seat and s.people[2].bath_wait,"旧档已入水补座，候位不占座")
	s.select(0)
	chores()
	if not press("离开浴室"):return
	check("已上岸" in ui.notice_text and s.actor().busy=="" and s.actor().remaining==0.,"主动上岸即时释放")
	step()
	check(not s.people[2].bath_wait and s.people[2].busy.begins_with("泡澡") and s.people[2].tasks[0].seat==0,"排队者补空位")
	step(150)
	check(Work.bathing(s,"浴室")==0 and s.people.all(func(a):return a.tasks.is_empty()),"到时自动上岸")
	check("离开浴缸" in s.message,"自然结束也有上岸反馈")

func spring()->void:
	setup("温泉")
	s.teams=[[0,1,2,3,4]]
	s.select(4)
	for j in Sim.TASK_LIMIT:s.queue(3,3,s.people[3].p,"原任务")
	var before:=s.people.duplicate(true)
	ui.bath(true)
	check(s.people==before and "已满" in ui.notice_text and s.HEROES[3] in ui.notice_text,"同伴满载，全队不部分入列")
	s.clear(3)
	chores()
	if not press("一起泡温泉"):return
	check(s.actor().tasks.size()==1 and s.actor().tasks[0].seat==0 and "5 只" in s.message,"所选角色优先，五人同行")
	# 用实际抵达为准，计入最后一只从同一入口让行、绕到最远一席的路程。
	for n in 30:
		step()
		if Work.bathing(s,"温泉")==5:break
	var seats:={}
	for a in s.people:
		if a.busy.begins_with("泡澡"):seats[a.tasks[0].seat]=true
	check(Work.bathing(s,"温泉")==5 and seats.size()==5 and not s.people.any(func(a):return a.bath_wait),"五个温泉位互斥")
	chores()
	check("5/5" in summary("离开温泉"),"入水人数可见")
	if not press("离开温泉"):return
	check(s.actor().tasks.is_empty() and Work.bathing(s,"温泉")==4,"一人离开不清队友")
	ui.bath(true)
	step()
	check(Work.bathing(s,"温泉")==5 and s.people.all(func(a):return a.tasks.size()==1),"单独回来，四位在泡的同伴不重复入列")
	step(150)
	check(Work.bathing(s,"温泉")==0 and "泡完温泉" in s.message,"五人泡完反馈及释放")
	setup("客厅")
	ui.task("客厅","扫地",4.)
	step(9)
	var left:float=s.actor().remaining
	var first:Dictionary=s.actor().tasks[0]
	ui.bath(true)
	if not check("忙完" in s.message and "第2项" in s.message and s.actor().tasks.size()==2,"忙碌时排到第 2 项"):return
	var old:Dictionary=s.actor().tasks.back()
	chores()
	if not press("取消去温泉"):return
	check(s.actor().tasks.size()==1 and is_same(first,s.actor().tasks[0]) and s.actor().remaining==left and s.actor().busy=="扫地","取消后续泡澡保留队首进度")
	ui.bath(true)
	Work.leave_bath(ui,old)
	check(s.actor().tasks.size()==2 and not is_same(old,s.actor().tasks.back()),"旧退出回调不删新预约")

func sleep()->void:
	setup("卧室")
	ui.task("卧室","叠被子",3.)
	step(4)
	chores()
	if not press("五只一起小憩"):return
	check("正忙" in ui.notice_text and not s.is_bedtime() and s.actor().busy=="叠被子","忙碌拒绝睡眠，原任务继续")
	step(32)
	chores()
	if not press("五只一起小憩"):return
	var goals:={}
	for a in s.people:
		if not a.tasks.is_empty():goals[a.tasks.front().goal]=true
	check(goals.size()==5 and s.people.all(func(a):return a.tasks.size()==1 and a.tasks[0].duration==18. and not a.tasks[0].has("wake_day")),"五个独立床位，小憩 18 秒无过夜标识")
	chores()
	check(disabled("换成分床") and disabled("铺被子") and disabled("五只一起小憩"),"赴床时锁住床品和重复派单")
	step(13)
	chores()
	check(s.people.all(func(a):return a.busy=="睡觉") and "5/5" in summary("一起起床"),"到齐才睡，五位满员")
	if not press("一起起床"):return
	check(not s.is_bedtime() and "起床" in ui.notice_text and s.minutes<550.,"提前起床不跳时")
	chores()
	if not press("睡到明早"):return
	check(ui.page=="时光" and not s.is_bedtime(),"过夜仍转时光确认")

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.music.finish()
	ui=game.ui
	s=game.sim
	s.days.tale.key=Sim.Days.Tale.DAILY
	s.days.purse.unlock()
	wash()
	tidy()
	bath_queue()
	spring()
	sleep()
	game.free()
	print("SNOW_HOUSEWORK_FLOW checks=",checks," errors=",errors)
	quit(int(errors!=0 or checks<85))
