extends "res://tests/snow_kitchen_ticket.gd"
## 沿用厨房用例的真实场景、按钮和寻路。仅限隔离无头副本。
const CYCLE_SAVE:="user://garden_cycle.cfg"

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	ui=app.ui
	km=ui.kitchen_menu
	sim.days.tale.key=sim.Days.Tale.DAILY
	sim.days.purse.unlock()
	sim.year=2026
	sim.month=12
	sim.date=30
	sim.minutes=540.
	garden_place()
	for a in sim.people:a.auto=false
	await garden_page()
	press_exact("种草莓")
	var stale:=find("自己浇水")
	press("2 号")
	press_exact("种胡萝卜")
	if stale!=null:stale.pressed.emit()
	check(stale!=null and not sim.days.garden.watered(sim,1),"第一箱旧按钮不能浇第二箱")
	press_exact("自己浇水")
	check(has_label("生长 1/6") and find("自己浇水")==null,"亲手浇水当日增加一格")
	press("1 号")
	press_exact("请 Yesbi 浇水")
	check(has_label("生长 1/6") and has_label("Yesbi") and not sim.days.garden.water(sim,0),"委托有回音，同日不能再浇")
	press("3 号")
	press_exact("种草莓")
	ui.show_page("")
	var cfg:ConfigFile=sim.snapshot()
	var days:Dictionary=cfg.get_value("life","days")
	days.garden.erase("grove")
	days.garden.version=1
	cfg.set_value("life","days",days)
	check(cfg.save(CYCLE_SAVE)==OK and sim.read_at(CYCLE_SAVE) and sim.days.garden.grove==[{},{}],"载入旧版四箱生活档")
	await garden_page()
	check(has_label("生长 1/6") and find("自己浇水")==null,"重读仍保留代浇进度")
	sunrise()
	await process_frame
	await process_frame
	check(sim.date==31 and has_label("生长 3/6") and not has_label("今天已浇水"),"面板自然跨日清除昨日提示")
	await garden_page()
	press_exact("自己浇水")
	check(has_label("生长 4/6") and not sim.days.garden.harvest(sim,0),"两次浇水尚未成熟")
	ui.show_page("")
	sim.minutes=540.
	check(sim.sleep_together(20270101),"年末主动过夜")
	for n in 3000:
		sim.update(.06,Vector2.ZERO,true)
		if not sim.is_bedtime():break
	var g:Garden=sim.days.garden
	check(sim.year==2027 and sim.month==1 and sim.date==1 and sim.minutes==540.,"过夜只进一天")
	check(g.stage(sim,0)==Garden.READY and g.stage(sim,1)==Garden.FLOWER and g.stage(sim,2)==Garden.FLOWER and fridge("草莓")==0,"两水成熟，一水和未浇继续生长，未摘不入库")
	garden_place()
	check(g.water(sim,1,1) and g.stage(sim,1)==Garden.READY,"晚一天补浇立即成熟")
	check(g.water(sim,2),"第三天首次浇水")
	await garden_page()
	press("3 号")
	check(has_label("明天就能收") and has_label("生长 5/6"),"第三天首次浇水次日也能收")
	ui.show_page("")
	kitchen_place()
	await kitchen_page()
	var plan:=R.recipe("草莓牛奶")
	plan.items["草莓"]=2
	km._open_plan(plan)
	press("配料与采买")
	press("去菜园看看")
	check(walk() and Garden.near(sim.actor()) and ui.garden_menu.selected==0,"原菜谱实走到缺料的成熟箱")
	await garden_page()
	check(has_label("生长 6/6"),"成熟显示满格")
	var pick:=find("自己摘草莓")
	press_exact("自己摘草莓")
	if pick!=null:pick.pressed.emit()
	check(ui.page=="" and fridge("草莓")==3 and sim.bag.harvested(6,"草莓")==3 and "草莓牛奶" in sim.message,"收获提示原菜名，连点只入库一次")
	await garden_page()
	check(has_label("回厨房继续做草莓牛奶"),"菜园回程标明自选菜")
	for n in sim.TASK_LIMIT:sim.queue(1,3,Garden.LANDING,"待办")
	press_exact("去厨房看看食谱")
	check(ui.page==Garden.PLACE and has_label("待办已满") and sim.actor().tasks.is_empty(),"队友满队列保留菜园，不报已出发")
	sim.clear(1)
	await garden_page()
	press_exact("去厨房看看食谱")
	check(walk() and sim.days.kitchen.at_counter(sim),"按原路线回到料理台")
	await kitchen_page()
	check(km.pending and km.draft==plan and km.screen=="配料" and fridge("草莓")==3,"回到原配方，保留自选两份和真实库存")
	press("回料理台")
	press("直接做好    ·    确认用料")
	check(fridge("草莓")==1 and sim.bag.harvested(6,"草莓")==1 and sim.days.kitchen.entries.size()==1,"原配方实际扣两份自产草莓")
	km._open_plan(plan)
	check(km.pending and km.has_draft(sim.days.kitchen),"换档前仍有一份新草稿")
	ui.show_page("")
	garden_place()
	check(sim.save_at(CYCLE_SAVE) and sim.read_at(CYCLE_SAVE) and not sim.days.garden.harvest(sim,0) and fridge("草莓")==1,"整档重读不能重复领取")
	await garden_page()
	check(not has_label("回厨房继续做"),"换档不显示旧厨房菜名")
	print("snow_garden_kitchen checks=",checks," failures=",failed)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
