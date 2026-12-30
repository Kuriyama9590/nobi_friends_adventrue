extends SceneTree
## 在独立工程中用同一份 09:00 存档分支。禁用场景自动帧，只由本脚本串行推进生活模拟。
const Life=preload("res://snow_street/life.tscn")
const Sim=preload("res://snow_street/life_state.gd")
const Night=Sim.Overnight
const Diary=Night.Diary
const Garden=Sim.Days.Garden
const Transfer=preload("res://snow_street/save_transfer.gd")
const BASE:="res://builds/verify/overnight_base.cfg"
const SAVE:="res://builds/verify/overnight_step.cfg"
var game
var ui
var sim:Sim
var checks:=0
var errors:=0
var order:int

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").simplify_path().to_lower().trim_suffix("/")+"/"
	var data:=ProjectSettings.globalize_path("user://").replace("\\","/").simplify_path().to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not data.begins_with(base):
		printerr("仅在独立工程 builds/verify 下的隔离存档中无头静音运行")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	print("OK " if ok else "FAIL ",label)
	if not ok:errors+=1
	return ok

func button(text:String,modal:=false)->Button:
	var parent:Node=game.routes._panel if modal else ui.content
	if parent:
		for b:Button in parent.find_children("*","Button",true,false):
			if b.text.begins_with(text) and not b.disabled:return b
	return null

func press(text:String,modal:=false)->bool:
	var b:=button(text,modal)
	if not check(b!=null,"按钮 "+text):return false
	b.pressed.emit()
	return true

func has_text(parent:Node,text:String)->bool:
	for label:Label in parent.find_children("*","Label",true,false):
		if text in label.text:return true
	return false

func at(i:int,place:String)->void:
	var p:Array=sim.Plan.PLACES[place]
	sim.people[i].zone=p[0]
	sim.people[i].p=Vector2(p[1],p[2])

func reload_step(label:String)->bool:
	var old:=sim.days.get_instance_id()
	return check(sim.save_at(SAVE) and sim.read_at(SAVE) and sim.days.get_instance_id()!=old,"整档重读 "+label)

func restore_base()->bool:
	game.routes.dismiss()
	ui.show_page("")
	return check(sim.read_at(BASE) and Diary.day(sim)==20261231 and sim.minutes==540.,"恢复年末 09:00 基线")

func advance_to(sleeping:bool)->bool:
	for n in 3000:
		sim.update(.06,Vector2.ZERO,true)
		if sleeping and sim.people.all(func(a):return a.busy=="睡觉"):return true
		if not sim.is_bedtime():return not sleeping
	return false

func setup_day()->bool:
	sim.days.tale.key=sim.Days.Tale.DAILY
	sim.days.purse.unlock()
	sim.teams=[[0,1],[2],[3,4]]
	sim.selected=0
	sim.year=2026
	sim.month=12
	sim.date=30
	sim.minutes=1439.98
	for i in 5:
		sim.clear(i)
		sim.people[i].auto=false
		at(i,"厨房")
	at(0,"后院菜园")
	var garden:=sim.days.garden
	check(garden.plant(sim,0,"胡萝卜") and garden.plant(sim,1,"胡萝卜") and garden.water(sim,0),"两箱同日种，第一箱浇水")
	sim.update(.06,Vector2.ZERO,true)
	check(Diary.day(sim)==20261231 and garden.water(sim,0),"自然换日至年末，第一箱浇第二次")
	at(0,"厨房")
	at(2,"后院菜园")
	sim.minutes=540.
	var k:=sim.days.kitchen
	var id:=k.cook(sim,k.Recipes.recipe("胡萝卜浓汤"))
	if not check(id>=0 and k.pack_meal(sim,[{"id":id,"slot":1}],2,"留饭","餐桌",1),"真实做汤，给外出的伙伴留在餐桌"):return false
	ui.show_page("家门信箱")
	if not press("订货") or not press("一锅暖汤"):return false
	check(has_text(ui.content,"2027 年 1 月 1 日"),"订货预览列明跨年到货日")
	var submit:=button("确认订购")
	if not press("确认订购"):return false
	submit.pressed.emit()
	var mail:=sim.days.mail
	if not check(mail.letters.size()==1,"旧按钮连按不重复下单"):return false
	order=mail.letters[0].id
	press("一锅暖汤")
	check(has_text(ui.content,"2027 年 1 月 1 日") and has_text(ui.content,"小憩"),"在途详情有到货日和小憩说明")
	ui.show_page("")
	return check(sim.save_at(BASE),"保存同一份订单、留饭和菜园")

func cancel_and_nap()->void:
	if not restore_base():return
	ui.show_page("生活")
	if not press("家务"):return
	check(button("五只一起睡")==null and button("五只一起小憩")!=null,"日常家务将短睡和过夜分列")
	sim.pace=0.
	if not press("五只一起小憩"):return
	check(ui.page=="生活" and "暂停" in ui.notice_text and not sim.is_bedtime(),"暂停时小憩被拒绝，保留家务和原因")
	sim.pace=1.
	if not press("睡到明早"):return
	check(ui.page=="时光" and not sim.is_bedtime(),"家务先到时光页，未经确认不派行程")
	check(has_text(ui.content,"只调今天") and has_text(ui.content,"2027 年 1 月 1 日"),"时光列出调钟范围和到货日")
	var before:=sim.snapshot().encode_to_text()
	if not press("睡到明早"):return
	check(game.routes.visible and has_text(game.routes._panel,"2027 年 1 月 1 日 09:00"),"确认前显示目标日期和九点")
	var stale:=button("确认睡到明早",true)
	if not press("取消",true) or stale==null:return
	stale.pressed.emit()
	check(not game.routes.visible and sim.snapshot().encode_to_text()==before,"取消和过期确认无副作用")
	press("睡到明早")
	sim.queue(1,1,sim.people[1].p,"临时改道")
	press("确认睡到明早",true)
	check(not sim.is_bedtime() and sim.people[1].tasks[0].label=="临时改道","确认前行程已变则保留新任务、拒绝过夜")
	sim.clear(1)
	sim.meeting=true
	press("睡到明早")
	check(not game.routes.visible and "晚饭" in ui.notice_text,"晚饭集合时入口明确说明拒绝原因")
	sim.meeting=false
	var old:=button("睡到明早")
	press("睡到明早")
	if not reload_step("确认框内"):return
	press("确认睡到明早",true)
	old.pressed.emit()
	check(not sim.is_bedtime() and not game.routes.visible,"重读使旧确认与旧入口失效")
	ui.rebuild()
	press("21:00")
	check(sim.minutes==1260.,"只调今天傍晚")
	press("09:00")
	check(sim.minutes==540. and Diary.day(sim)==20261231,"回拨不换日")
	press("一起小憩")
	check(advance_to(true) and sim.actor().remaining==18.,"同床小憩仍为 18 秒")
	check(advance_to(false) and sim.minutes>558. and sim.minutes<700. and Diary.day(sim)==20261231,"小憩不快进")
	check(sim.days.garden.stage(sim,0)==Garden.FLOWER and sim.days.garden.stage(sim,1)==Garden.SPROUT,"小憩不催熟")
	check(sim.days.kitchen.homecoming.cards.is_empty() and sim.days.kitchen.packs.size()==1,"一起回家但没吃就没有回信")
	at(0,"家门信箱")
	check(not sim.days.mail.open(sim,order),"小憩和回拨后不提前到货")

func check_morning()->void:
	var garden:=sim.days.garden
	check(Diary.day(sim)==20270101 and garden.stage(sim,0)==Garden.READY and garden.stage(sim,1)==Garden.FLOWER,"只过一夜，浇过成熟、未浇长叶")
	at(0,"后院菜园")
	check(garden.harvest(sim,0) and not garden.harvest(sim,0) and not garden.harvest(sim,1),"只收成熟的一箱一次")
	at(0,"家门信箱")
	var before:=sim.bag.quantity(6,"胡萝卜")
	check(sim.days.mail.open(sim,order) and not sim.days.mail.open(sim,order) and sim.bag.quantity(6,"胡萝卜")==before+2,"拆包仅入库一次")
	if not reload_step("已拆已收"):return
	check(not sim.days.mail.open(sim,order) and sim.bag.quantity(6,"胡萝卜")==before+2 and sim.days.garden.stage(sim,0)==Garden.EMPTY,"重读无重复入库或收成")

func natural()->void:
	if not restore_base():return
	ui.show_page("时光")
	var stale:=button("睡到明早")
	sim.minutes=1439.99
	sim.update(.06,Vector2.ZERO,true)
	stale.pressed.emit()
	check(not game.routes.visible and not sim.is_bedtime() and sim.minutes<1.,"午夜前的入口不能再跳次日")
	check(sim.days.kitchen.homecoming.cards.is_empty() and sim.people[2].zone==3,"跨年未归无回信")
	check_morning()

func overnight(mode:String)->void:
	if not restore_base():return
	var k:=sim.days.kitchen
	if mode=="取回":
		check(k.reclaim(sim,0) and k.left(0)==1,"送者提前取回")
	elif mode in ["开盒","吃过"]:
		sim.select(2)
		at(2,"餐桌")
		check(k.open_leave(sim,k.packs[0]),"本人在餐桌开盒")
		if mode=="吃过":check(k.eat_pack(sim,0) and not k.eat_pack(sim,0),"本人确实吃一份")
		sim.select(0)
		check(k.homecoming.visible_cards(sim).is_empty(),"当天无可读回信")
	var teams:=sim.teams.duplicate(true)
	sim.queue(4,1,sim.people[4].p,"先扫地","扫地","",.6)
	var first:Dictionary=sim.people[4].tasks[0].duplicate(true)
	if mode=="未归":sim.minutes=1439.99
	ui.show_page("时光")
	if not press("睡到明早") or not game.routes.visible:return
	check(has_text(game.routes._panel,"先扫地") and has_text(game.routes._panel,"单独行动") and has_text(game.routes._panel,sim.HEROES[4]),"确认列出分队和既有待办")
	var confirm:=button("确认睡到明早",true)
	if not press("确认睡到明早",true):return
	confirm.pressed.emit()
	check(sim.teams==teams and sim.people[4].tasks.size()==2 and sim.people[4].tasks[0]==first and sim.people[0].tasks.size()==1,"重复确认只追加一次且保留前项")
	sim.update(.06,Vector2.ZERO,true)
	if mode=="未归":check(Diary.day(sim)==20270101 and sim.minutes<1.,"赴床途中先过自然午夜")
	if not reload_step("前往卧室 "+mode):return
	if not check(advance_to(true) and sim.done.get("扫地",false),"先做完前项再全员睡下"):return
	check(not sim.sleep_together(Night.tomorrow(sim)),"睡中拒绝重约")
	if not reload_step("全员睡中 "+mode):return
	if mode=="吃过":
		var transfer:=Transfer.new()
		check(transfer.decode_and_validate(FileAccess.get_file_as_bytes(SAVE),"daily").get("ok",false),"睡中存档通过本地导入校验")
	if not check(advance_to(false) and sim.minutes==540. and Diary.day(sim)==20270101 and sim.teams==teams,"只到目标日 09:00 "+mode):return
	check_morning()
	k=sim.days.kitchen
	var home:=k.homecoming
	if mode!="吃过":
		check(home.cards.is_empty() and k.packs.size()==int(mode!="取回") and k.entries[0].used==0,"不伪造用餐与回信 "+mode)
		return
	if not check(home.cards.size()==1 and home.cards[0].day==20261231 and home.cards[0].who==2 and home.cards[0].sender==0 and home.cards[0].slot==1,"次日一张，归属与格位正确"):return
	at(0,"后院菜园")
	check(home.visible_cards(sim).is_empty(),"送者不在家不能取信")
	at(0,"厨房")
	check(home.visible_cards(sim).size()==1 and home.open(sim,home.cards[0]),"送者次日回家读到回信")
	if not reload_step("已读回信"):return
	at(0,"后院菜园")
	sim.update(.06,Vector2.ZERO,true)
	at(0,"厨房")
	sim.update(.06,Vector2.ZERO,true)
	home=sim.days.kitchen.homecoming
	check(home.cards.size()==1 and home.cards[0].opened and not home.awaiting_open(sim),"重进屋无重复回信")

func boundaries()->void:
	for key in [20270430,20280228,20280229]:
		if not restore_base():return
		sim.year=key/10000
		sim.month=key/100%100
		sim.date=key%100
		var expected:int={20270430:20270501,20280228:20280229,20280229:20280301}[key]
		check(sim.sleep_together(expected) and advance_to(false) and Diary.day(sim)==expected and sim.minutes==540.,"月界 "+str(key))
	if not restore_base():return
	for state in ["故事","演出","赴约","晚饭","忙碌","楼梯","暂停","满队列","钓鱼","合奏"]:
		match state:
			"故事":sim.days.tale.key="quilt"
			"演出":sim.story=5.
			"赴约":sim.days.night.active=1
			"晚饭":sim.meeting=true
			"忙碌":sim.people[3].busy="正在吃饭"
			"楼梯":sim.people[1].stair=.4
			"暂停":sim.pace=0.
			"满队列":
				for n in sim.TASK_LIMIT:sim.queue(4,1,sim.people[4].p,"原待办")
			"钓鱼":sim.days.river.fisher=0
			"合奏":sim.days.duet.action="play"
		var before:=sim.people.duplicate(true)
		sim.message=""
		check(not sim.sleep_together(20270101) and sim.people==before and sim.message!="","明确拒绝且不改行程 "+state)
		sim.pace=1.
		if not restore_base():return
	sim.sleep_together(20270101)
	sim.clear(2)
	check(advance_to(false) and Diary.day(sim)==20261231,"途中撤走一人不跳时")
	sim.update(.06,Vector2.ZERO,true)
	sim.sleep_together(20270101)
	if not check(advance_to(true),"再约可睡"):return
	ui.bed_action()
	check(not sim.is_bedtime() and Diary.day(sim)==20261231,"提前起床取消跳时")
	sim.sleep_together()
	check(advance_to(false) and Diary.day(sim)==20261231,"再次小憩不继承旧意图")
	if not restore_base():return
	sim.minutes=1439.99
	if not check(sim.sleep_together(20270101) and advance_to(true),"临界午夜确认后入睡"):return
	sim.minutes=720.
	check(advance_to(false) and Diary.day(sim)==20270101 and sim.minutes>720.,"已过目标九点就不倒拨、不再跳天")
	if not restore_base():return
	check(not sim.sleep_together(20270102) and not sim.is_bedtime(),"拒绝超出次日的旧目标")
	sim.days.tale.key="quilt"
	game.tale.story_time()
	ui.show_page("时光")
	check(sim.days.tale.away and button("睡到明早")==null and button("一起小憩")==null,"开菜单暂离故事也不展示日常睡眠入口")
	check(not sim.sleep_together(20270101),"暂离仍不能主动过夜")
	# 暂离期间时钟本来就能走动。切回固定分场后，再触发原菜单里的调时回调。
	sim.days.tale.away=false
	game.tale.story_time()
	var clock:=sim.minutes
	press("21:00")
	check(sim.minutes==clock and "剧情" in ui.notice_text,"故事固定时钟不被手动改写")
	check(sim.sleep_together() and advance_to(false) and sim.minutes==clock,"原故事同床任务仍能执行且不推进日历")

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.music.finish()
	ui=game.ui
	sim=game.sim
	if setup_day():
		cancel_and_nap()
		natural()
		for mode in ["取回","未归","开盒","吃过"]:overnight(mode)
		boundaries()
	game.free()
	print("SNOW_OVERNIGHT checks=",checks," errors=",errors)
	quit(int(errors>0 or checks<100))
