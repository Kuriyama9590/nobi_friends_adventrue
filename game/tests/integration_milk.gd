extends "res://tests/snow_first_meal_walk.gd"
## 用真实新档登记和手机菜单。每条路线分五次独立启动，共用本条路线的临时用户目录。
const Late=preload("res://snow_street/kitchen_homecoming.gd")
var buyer:=0
var meal:=false
var phase:=""
var manual_slot:=false

func receipt()->Dictionary:
	var roster:=[]
	for a in sim.people:
		var jobs:=[]
		for t in a.tasks:jobs.append([t.z,t.goal,t.label,t.kind,t.item,t.duration])
		roster.append([a.zone,a.p,jobs])
	return {"team":sim.teams.duplicate(true),"who":sim.selected,"actors":roster,
		"bag":sim.bag.dump(),"kitchen":sim.days.kitchen.save(),"lost":sim.days.habits.lost.save(),
		"diary":sim.days.diary.save(),"purse":sim.days.purse.save()}

func checkpoint(name:String)->bool:
	var state:=receipt()
	if not await _menu("时光") or not await tap_exact("手动保存"):return false
	if game.confirming_save():
		if not check(name in ["paid","complete"] and not manual_slot,"只允许从自动槽续玩后明确覆盖本夹具旧槽"):return false
		var button:Button
		for b in game.save_prompt.find_children("*","Button",true,false):
			if b.text=="覆盖保存" and b.is_visible_in_tree():button=b
		if not await _hud(button,"覆盖本轮手动槽"):return false
	if not check(FileAccess.file_exists(game.user_save) and not game.confirming_save(),"写入手动槽"):return false
	if ui.page!="" and not await _close_page():return false
	game._notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game._notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	if not check(game.autosave.error=="" and game.autosave.auto_paths.any(func(p):return FileAccess.file_exists(p)),"后台自动写入",game.autosave.error):return false
	if not check(state==receipt(),"保存和失焦不改当前行程"):return false
	var f:=FileAccess.open("user://"+name+".proof",FileAccess.WRITE)
	f.store_var(state)
	f.close()
	print("SAVED ",name," ",state.actors," money=",sim.bag.money," stock=",_stock()," public=",sim.bag.quantity(5,"牛奶"))
	return true

func restore(name:String)->bool:
	if not await start_home():return false
	km=ui.kitchen_menu
	game.title.story_path="user://first_meal_2.cfg"
	game.title.daily_path="user://first_meal_2.daily.cfg"
	game.user_save=game.title.daily_path
	game.autosave.bind(game.user_save,true)
	game.load_game(manual_slot)
	await stage_view()
	var path:String=game.autosave.loaded
	if not check(path==game.user_save if manual_slot else path in game.autosave.auto_paths,"实际读入指定槽",path):return false
	var f:=FileAccess.open("user://"+name+".proof",FileAccess.READ)
	if not check(f!=null,"上次进程的独立凭据"):return false
	var prior:Dictionary=f.get_var()
	f.close()
	var now:=receipt()
	for k in prior:
		if k=="actors":
			for i in 5:
				var a:Array=prior.actors[i]
				var b:Array=now.actors[i]
				check(a[0]==b[0] and a[1].distance_to(b[1])<.0001 and a[2]==b[2],"位置和任务 "+str(i),[a,b])
		else:check(prior[k]==now[k],"重读 "+k,[prior[k],now[k]])
	print("LOADED ",path," ",now.actors," money=",sim.bag.money," stock=",_stock()," public=",sim.bag.quantity(5,"牛奶"))
	return failed==0

func reserve()->bool:
	var book=sim.days.kitchen
	var plan:=Recipes.recipe("煎蛋")
	if not check(sim.bag.receive_parcel(plan.items) and book.cook(sim,plan)==0,"备一份留饭",book.error):return false
	km.open_boxes(ui)
	km._open_entry(0)
	await settle(4)
	for choice in ["便当与留饭","换一位伙伴",sim.HEROES[buyer],"换饭盒或留饭","留饭"]:
		if not await tap_exact(choice):return false
	if not await tap_prefix("给晚归的你") or not await tap_exact("放在餐桌") or not await tap_exact(Late.PAPERS[2]):return false
	if not check(book.packs.is_empty() and book.left(0)==1,"预览未扣份"):return false
	if not await tap_exact("把饭留在餐桌"):return false
	if not check(book.packs.size()==1 and book.packs[0].who==buyer and book.packs[0].sender==1-buyer and book.left(0)==0,"只留给在外伙伴一份"):return false
	return await _close_page()

func seed_route()->bool:
	slot=2
	if not await _boot():return false
	for a in sim.people:a.auto=false
	if buyer==0:sim.detach(0)
	km.open_breakfast(ui)
	await settle(4)
	if not check(balance==150 and _stock()==[2,0,0],"新档缺奶"):return false
	if buyer==1:
		if not await tap_prefix("托伙伴买奶") or not await tap_exact("先不买"):return false
		if not check(sim.people[1].tasks.is_empty() and sim.bag.money==150,"拒绝不排队"):return false
		if not await tap_prefix("托伙伴买奶") or not await tap_prefix("确认托 Bobo 买奶"):return false
		if not check(sim.people[1].tasks.map(func(t):return t.label)==["托买 · 牛奶","回厨房"],"委托及返程排队"):return false
		if not await _close_page():return false
	elif not await tap_prefix("牛奶 ×1   ·   先去麦穗巷"):return false
	var runner:Dictionary=sim.people[buyer]
	for frame in 900:
		game._play_frame(.06)
		if runner.zone==0:break
	if not check(runner.zone==0 and not runner.tasks.is_empty() and sim.bag.money==150,"途中尚未到店"):return false
	var pending:Array=runner.tasks.duplicate(true)
	sim.select(1-buyer)
	await stage_view()
	if meal:
		if not await reserve():return false
	else:
		var lost=sim.days.habits.lost
		if not check(lost.act(sim,"start") and not lost.act(sim,"return") and lost.act(sim,"pause"),"寻物暂离且不能提前领奖",lost.blocked(sim)):return false
	if not check(pending==runner.tasks and sim.bag.money==150 and _stock()[1]==0,"插单未动行程和钱物"):return false
	return await checkpoint("road")

func settle_route()->bool:
	if not await restore("road"):return false
	if not meal:
		var lost=sim.days.habits.lost
		if not check(lost.paused and lost.act(sim,"resume") and lost.finder==1-buyer,"寻物归原主人"):return false
	sim.select(buyer)
	for i in 3600:
		game._play_frame(.06)
		if sim.actor().tasks.is_empty() and not sim.actor().moving:break
	await stage_view()
	if buyer==0:
		balance=150
		if not check(sim.bag.money==150 and _stock()[1]==0,"本人到店未下单仍零扣"):return false
		if not await _order("麦穗巷","牛奶",1,4) or not await walk_to("厨房"):return false
	if not check(sim.actor().zone==1 and sim.actor().tasks.is_empty() and sim.bag.money==146 and sim.bag.quantity(buyer,"牛奶")==1 and _stock()[1]==1,"返家只结算一份"):return false
	sim.select(1-buyer)
	await stage_view()
	km.open_breakfast(ui)
	await settle(4)
	var request:="请 "+str(sim.HEROES[buyer])+" 转交"
	var bag:Dictionary=sim.bag.dump()
	if not await tap_prefix(request) or not await tap_exact("取消交接"):return false
	if not check(sim.bag.dump()==bag and find_prefix("确认转交")==null,"取消交接原物未动"):return false
	if not await tap_prefix(request) or not await tap_prefix("确认转交"):return false
	if not check(find_prefix(request)==null and sim.bag.quantity(5,"牛奶")==1 and _stock()[1]==1,"交接一次"):return false
	if not await _close_page():return false
	return await checkpoint("paid")

func final_read()->bool:
	if not await restore("paid"):return false
	var prior:=receipt()
	for i in 120:game._play_frame(.05)
	check(prior.bag==sim.bag.dump() and prior.purse==sim.days.purse.save() and prior.diary==sim.days.diary.save(),"继续生活不重复奖品或扣款")
	check(sim.bag.money==146 and _stock()[1]==1 and sim.bag.quantity(5,"牛奶")==1 and sim.people[buyer].tasks.is_empty(),"公共包一份，买奶任务已清")
	if meal:check(sim.days.kitchen.packs.size()==1 and sim.days.kitchen.packs[0].who==buyer,"仍只一份留饭")
	else:check(sim.days.habits.lost.active() and not sim.days.habits.lost.act(sim,"return"),"原招领仍可继续，不能凭空归还")
	return failed==0

func completed_once()->bool:
	var book=sim.days.kitchen
	if meal:
		return check(book.packs.is_empty() and book.entries[0].used==1 and book.homecoming.waiting.is_empty() and book.homecoming.cards.size()==1,"留饭只消耗一份，谢卡一张")
	var lost=sim.days.habits.lost
	var lines:Array=sim.days.diary.pages[Diary.day(sim)].lines
	return check(lost.step==lost.DONE and not lost.act(sim,"return") and lines.filter(func(row):return row.kind=="失物招领").size()==1,"书签已还，只记一次")

func finish_activity()->bool:
	if not await final_read():return false
	if meal:
		sim.select(buyer)
		if not await walk_to("餐桌") or not await click_control(ui.touch.first,"本人取留饭"):return false
		if not await tap_exact("亲手打开饭盒") or not await tap_exact("吃这一份"):return false
		if not check(find_prefix("吃这一份")==null,"旧入口不可再吃") or not await _close_page():return false
	else:
		var lost=sim.days.habits.lost
		if not await walk_to("冰箱") or not check(lost.act(sim,"冰箱") and lost.step==lost.FOUND,"原寻找者找回书签"):return false
		if not await walk_to("厨房") or not check(lost.act(sim,"return"),"当面归还",lost.blocked(sim)):return false
	if not completed_once():return false
	return await checkpoint("complete")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if rendered or not touch or not "--r03" in args or not "/builds/verify/" in ProjectSettings.globalize_path("res://").replace("\\","/").to_lower():
		quit(2)
		return
	buyer=int("--delegate" in args)
	meal="--meal" in args
	manual_slot="--manual" in args
	var ok:=false
	if "--seed" in args:
		phase="seed"
		ok=await seed_route()
	elif "--resume" in args:
		phase="resume"
		ok=await settle_route()
	elif "--readback" in args:
		phase="readback"
		ok=await final_read()
	elif "--complete" in args:
		phase="complete"
		ok=await finish_activity()
	elif "--post" in args:
		phase="post"
		ok=await restore("complete") and completed_once() and check(sim.bag.money==146 and sim.bag.quantity(5,"牛奶")==1 and _stock()[1]==1,"最终账目")
	check(ok and checks>0,"阶段完成 "+phase)
	print("R03 phase=",phase," buyer=",buyer," meal=",meal," manual=",manual_slot," pid=",OS.get_process_id()," checks=",checks," failures=",failed)
	await end_home()
	quit(int(failed>0))
