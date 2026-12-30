extends SceneTree
## 第七批 34。只在隔离的 life.tscn 中推进入口、走路和纸签，不申请图形帧。
## --headless --audio-driver Dummy --script res://tests/snow_yard_steps.gd -- --free-life --isolated [--touch-preview]
const Wishes = preload("res://snow_street/snow_wishes.gd")
const Search = preload("res://snow_street/family_diary_search.gd")
const SAVE := "user://snow-yard-steps.cfg"
var g
var sim
var y
var checks := 0
var failures := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "/builds/verify/" not in folder or "--free-life" not in args or "--isolated" not in args:
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", what)
	return ok

func menu(text: String) -> bool:
	for b in g.ui.content.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and text in b.text:
			b.pressed.emit()
			return true
	return false

func touch(at: Vector2, down: bool, cancelled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 4
	event.position = at
	event.pressed = down
	event.canceled = cancelled
	g._input(event)

func tap(button: Button) -> void:
	var center := button.get_global_transform_with_canvas() * (button.size * .5)
	touch(center,true)
	touch(center,false)
	y.frame(.04)

func interact() -> void:
	g._update_view(.05)
	g.ui.render()
	if g.ui.phone:
		print("HUD ",g.ui.touch.first.text," / ",g.ui.prompt.text if g.ui.prompt.visible else "")
		g.ui.touch.first.pressed.emit()
	else:
		g.interact()

func walk() -> void:
	# 使用生活层的寻路、过门与任务计时。此处路口绿灯固定，避免把等灯时长算进上限。
	for i in 1800:
		sim.update(.06,Vector2.ZERO,true)
		y.travel()
		if not y.walking and not g.tale.busy(): return
	check(false,"在步数上限内走完 " + str(sim.actor().p))

func field() -> void:
	var d = sim.days
	for i in 3:
		var offer: Dictionary = d.ledger.offers()[0]
		var pay: int = sim.bag.money
		if i == 2:
			check(offer.place == "雪场" and "照看雪场入口" in offer.label,"雪场是照看入口的委托")
			g.ui.show_page("手帐")
			g.ui.section("委托")
			check(menu("帮布丁照看雪场入口"),"街坊来信按名字接单")
			g.ui.show_page("")
		else:
			check(d.accept(sim,offer.token),"轮换免费委托 " + offer.place)
		check(d.reserve(sim,offer.token) == sim.selected,"接单只排给当前伙伴")
		walk()
		check(d.ledger.total == i+1 and sim.bag.money == pay + offer.pay,"到达后按来信报酬入账 " + offer.place)
		if i == 2:
			check(sim.actor().zone == 0 and sim.actor().p.distance_to(Vector2(-37,52.6)) < .25,"实走至街坊雪场")
			var balance: int = sim.bag.money
			check(not d.finish(sim,sim.selected,offer.token) and sim.bag.money == balance,"旧委托不重复入账")
			interact()
			check(not g.skiing.visible and not y.active and g.ui.page != "电视机","街坊雪场互动不进电视或前院")
			g.ui.show_page("")

func gather() -> void:
	g.ui.show_page("手帐")
	g.ui.section("约好了")
	for n in sim.TASK_LIMIT:
		sim.queue(3,0,Vector2(14,21.85),"留给伙伴的事"+str(n))
	var jobs:Array=sim.people.map(func(a):return a.tasks.duplicate(true))
	check(jobs[3].size()==24,"第四位确有 24 项待办")
	var speed:float=sim.pace
	sim.pace=0.
	check(menu("去前院") and not y.walking and not y.active and g.ui.page=="手帐" and sim.pace==0.,"满载保留原页、暂停与整队")
	check(sim.HEROES[3]+" 的待办已满" in sim.message,"点明满载伙伴 "+sim.message)
	for i in 5:check(sim.people[i].tasks==jobs[i],"保留整队原有任务 "+sim.HEROES[i])
	sim.people[3].tasks.pop_back()
	check(menu("去前院") and not y.walking and "忙完" in sim.message and sim.people[3].tasks.size()==23,"尚有空位也要先等伙伴忙完")
	sim.pace=speed
	sim.clear(3)
	check(menu("去前院") and y.walking,"从手帐邀请分队集合")
	if not y.walking: return
	sim.clear(0)
	sim.queue(1,0,Vector2(14,21.85),"稍后回家")
	sim.clear(2)
	sim.queue(2,0,Vector2(14,21.85),y.JOB)
	y.travel()
	check(not y.walking and not y.active and sim.people[3].tasks.is_empty(),"中途改道撤回其余邀约")
	check(sim.people[1].tasks.size() == 1 and sim.people[1].tasks[0].label == "稍后回家" \
			and sim.people[2].tasks.size() == 1 and sim.people[2].tasks[0].goal == Vector2(14,21.85),"保留后排待办和同名异地任务")
	for i in 5: sim.clear(i)
	y.visit()
	sim.clear(0)
	y.travel()
	check(not y.walking and not g.tale.busy(),"一人原地撤单可立即重约")
	for i in 5: sim.clear(i)
	y.visit()
	sim.people[1].auto = true
	g.ui.expanded = true
	for i in 1200:
		sim.update(.06,Vector2.ZERO,true)
		y.travel()
		if not g.tale.busy(): break
	sim.people[1].auto = false
	check(y.walking and not y.active and g.tale.Routes.arrived(sim,"front_yard"),"先到者等候远端分队，菜单展开时不抢操作")
	g.ui.expanded = false
	y.travel()
	check(y.active and y.phase == y.Step.INVITE,"收起菜单再开局")

func build() -> void:
	tap(y.paper.primary)
	for ball in 2:
		for i in 8:
			if y.phase != [y.Step.BODY,y.Step.HEAD][ball]: break
			tap(y.paper.primary)
	check(y.phase == y.Step.STACK and y.good == 2,"触屏滚出两颗好球")
	tap(y.paper.primary)
	for i in 6: tap(y.paper.primary)
	check(y.phase == y.Step.DRESS and not y.remake,"叠球和六步装配进入装扮")

func yard() -> void:
	if not y.active: return
	check("莓果红" in y.paper._wish and "3 枚" in y.paper._wish,"首轮展示心愿和基础奖励")
	tap(y.paper.primary)
	var pos:Vector2 = y.paper.primary.get_global_transform_with_canvas() * (y.paper.primary.size*.5)
	touch(pos,true)
	y.frame(3.)
	touch(Vector2.ZERO,false)
	check(y.phase == y.Step.BODY and y.good == 0,"未收到拖动帧也不能在推键外松手结球")
	touch(pos,true)
	g.get_window().focus_exited.emit()
	touch(pos,false)
	check(y.phase == y.Step.BODY and y._touches.is_empty(),"失焦后残留松手不结球")
	tap(y.paper.leave)
	check(not y.active and not y.rules._open and Wishes.current(sim).is_empty(),"退出不留半成品")
	interact()
	if not check(y.active and y.meter == 0. and y.good == 0,"落点重新互动从邀请开始"): return
	build()
	if g.ui.phone:
		check(not "Q " in y.paper.scarf.text and not "W " in y.paper.face.text and not "E " in y.paper.hat.text \
				and y.paper.extra.text == "上一步","手机装扮和回退无键盘提示")
	check("4 枚" in y.paper._wish,"好球加成与当前造型合计预告")
	var d = sim.days
	var day: int = d.diary.day(sim)
	var old: int = sim.bag.money
	sim.bag.money = Wishes.Purse.MAX_COINS-3
	tap(y.paper.primary)
	check(y.phase == y.Step.DRESS and "放不下" in y.paper._wish and Wishes.current(sim).is_empty() \
			and Wishes.rounds(sim) == 0 and sim.bag.money == Wishes.Purse.MAX_COINS-3,"差一枚时奖励、造型与轮次都不落地")
	tap(y.paper.scarf)
	check("没配上" in y.paper._wish and "放不下" not in y.paper._wish,"改为不匹配后清除钱包误提示")
	sim.bag.money = old
	for i in 3: tap(y.paper.scarf)
	tap(y.paper.primary)
	check(y.phase == y.Step.FINISH and "心愿达成" in y.result and "4 枚" in y.result and sim.bag.money == old+4 \
			and Wishes.rounds(sim) == 1,"原局重试只结算一次")
	var search := Search.new()
	search.category = "五只一起"
	var lines: Array = search.find(sim,day).get(day,{}).get("lines",[]).filter(func(row):return row.kind=="玩雪")
	if not check(lines.size() == 1 and d.diary.snowman(sim,day,lines[0]) == [0,1,-1],"日记五只一起仅一条且可还原裸头造型"): return
	var pages: Dictionary = d.diary.pages.duplicate(true)
	tap(y.paper.secondary)
	search.category = "合影"
	check(y.layer.visible and y.active and "图形试玩" in y.last_flash and search.find(sim,day).is_empty() \
			and d.photos.is_empty() and d.diary.pages == pages,"无头快门拒绝后恢复纸签，不伪造照片或日记")
	tap(y.paper.primary)
	interact()
	if not check(y.active and y.paper.secondary.text == "只换装扮","已有作品可只换装"): return
	tap(y.paper.secondary)
	tap(y.paper.face)
	check("日记" in y.paper._wish and "心愿" in y.paper._wish,"只换装先说明不改心愿和日记")
	g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not y.active and Wishes.current(sim) == [0,1,-1] and g.ui.visible,"系统返回撤销试穿")
	interact()
	tap(y.paper.secondary)
	tap(y.paper.face)
	tap(y.paper.hat)
	tap(y.paper.primary)
	check(Wishes.current(sim) == [0,2,0] and "只换" in y.result and Wishes.rounds(sim) == 1 \
			and sim.bag.money == old+4,"换成心愿表情也不发币或换题")
	check(d.diary.pages == pages and d.diary.snowman(sim,day,lines[0]) == [0,1,-1],"日记仍是原作，不借现在的帽子")
	tap(y.paper.primary)
	check(sim.save_at(SAVE),"保存换装、心愿和日记")
	interact()
	tap(y.paper.secondary)
	tap(y.paper.scarf)
	var old_session := Wishes.new()
	old_session.begin(sim,false,false)
	check(old_session.roll(1.) and old_session.roll(1.) and old_session.stack(),"并存局具备完整提交条件")
	check(sim.read_at(SAVE),"试穿期间重读同一进度")
	g.tale.loaded()
	check(not old_session.commit(sim,1,2,0).ok,"重读相同造型、相同轮次的旧局也不能提交")
	check(not y.active and not y.rules._open and Wishes.current(sim) == [0,2,0] and sim.days.diary.pages == pages \
			and sim.bag.money == old+4 and Wishes.rounds(sim) == 1,"重入作废旧纸签，恢复装扮且不补发")
	sim.days.tale.key = "spring"
	sim.days.tale.away = true
	interact()
	check(y.active and y.target.is_empty() and "枚" not in y.paper._wish,"钱包已开但故事未结束时不许诺奖励")
	if y.active:
		build()
		tap(y.paper.face)
		tap(y.paper.primary)
		check(y.phase == y.Step.FINISH and "心愿达成" not in y.result and sim.bag.money == old+4 \
				and Wishes.rounds(sim) == 1,"满足外观但零入账时不误报达成")
		tap(y.paper.primary)
	sim.days.tale.key = "end"
	sim.days.tale.away = false

func television() -> void:
	var coins:int = sim.bag.money
	var pages:Dictionary = sim.days.diary.pages.duplicate(true)
	check(sim.order(1,Vector2(2.61,11.4),"走到电视前"),"从前院步行回客厅")
	walk()
	var here: Vector2 = sim.actor().p
	interact()
	if not check(g.ui.page == "电视机" and not g.skiing.visible,"电视先选片或滑雪"): return
	if not check(menu("滑雪 · 雪夜下山") and g.skiing.visible and g.skiing.stage == "choose","主动选择才打开滑雪选角"): return
	var ski = g.skiing
	var go: Vector2 = ski.margin+ski.GO.get_center()*ski.scale_ui
	touch(go,true)
	touch(go,false)
	for i in 1600:
		if ski.stage != "running": break
		ski.advance(.08)
	check(ski.stage == "lost" and ski.run.distance > 0.,"电视滑雪实际开赛，未操作被雪浪追上")
	g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not ski.visible and g.ui.visible and sim.actor().p == here and sim.actor().zone == 1,"结算返回原位")
	check(sim.bag.money == coins and sim.days.diary.pages == pages,"滑雪不发街坊报酬，不记堆雪日记")

func run() -> void:
	g = load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	sim = g.sim
	y = g.yard
	g.ui.motion_off = true
	sim.days.tale.key = "end"
	sim.date = 25
	sim.minutes = 740.
	g.tale.complete()
	sim.teams = [[0],[1],[2],[3],[4]]
	sim.select(0)
	field()
	gather()
	# 集合失败已经计入失败数。重新从五人落点建局，继续定位独立的输入和结算问题。
	if not y.active:
		for i in 5:
			sim.clear(i)
			sim.people[i].zone = 0
			sim.people[i].p = y.LANDING[i]
		y.loaded()
		interact()
	yard()
	television()
	g.queue_free()
	await process_frame
	await process_frame
	print("SNOW_YARD_STEPS ",checks," checks ",failures," failures")
	quit(int(failures != 0))
