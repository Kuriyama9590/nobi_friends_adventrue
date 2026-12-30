extends SceneTree
## 独立工程内 --headless --audio-driver Dummy --script res://tests/snow_neighbor_visit.gd -- --isolated
## 正式日常入口。只推进场景时钟，接单、改待办、过夜、收信与招待走界面，不设坐标或伪造回信。
const Life=preload("res://snow_street/life.tscn")
const Mail=preload("res://snow_street/family_mail.gd")
const BEAR:="栗色小熊"
const FOX:="赤狐"
const SOUP:="胡萝卜浓汤"
const SWEEP:="帮阿栗扫净亭前积雪"
const COCOA:="热可可"
var app
var sim
var ui
var checks:=0
var failures:=0
var festive:=false
var keepsakes:Array

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or "--isolated" not in args or "--free-life" in args \
			or not OS.get_environment("APPDATA").replace("\\","/").to_lower().begins_with(base) \
			or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base):
		printerr("需要隔离工程 builds/verify 下的独立存档、无头静音和 --isolated")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if ok:print("PASS ",label)
	else:
		failures+=1
		printerr("FAIL ",label," / ",ui.page," / ",sim.message)
	return ok

func frames()->void:
	await process_frame
	await process_frame

func page(title:String)->void:
	if ui.page!=title:ui.show_page(title)
	await frames()
	check(ui.page==title,"页面 "+(title if title!="" else "回到场景"))

func button(words:String)->Button:
	var parent:Node=app.routes if app.routes.visible else ui.panel
	for b:Button in parent.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion() and words in b.text:return b
	return null

func route_text()->String:
	var shown:=""
	for l:Label in app.routes.find_children("*","Label",true,false):
		if l.is_visible_in_tree():shown+=l.text
	return shown

func tap(words:String)->bool:
	await frames()
	var b:=button(words)
	if not check(b!=null,"找到按钮 "+words):return false
	var parent:=b.get_parent()
	while parent:
		if parent is ScrollContainer:parent.ensure_control_visible(b)
		parent=parent.get_parent()
	await frames()
	var at:=b.get_global_transform_with_canvas()*(b.size*.5)
	if not check(root.get_visible_rect().has_point(at),"触点在视口内 "+words):return false
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=6
		e.position=at
		e.pressed=down
		root.push_input(e,true)
		await frames()
	return true

func journal(section:String)->void:
	await page("手帐")
	await tap("街坊来信" if section=="委托" else "拜访朋友")
	check(ui.page=="手帐" and ui.section_name==section,"切到手帐 "+section)

func advance_until(done:Callable,label:String,limit:=2400)->bool:
	for i in limit:
		app._process(.06)
		if sim.days.night.ending or app.eve.active or app.tale.guiding() or not sim.days.daily_home():festive=true
		if done.call():
			print("WALK ",label," steps=",i+1," zone=",sim.actor().zone," p=",sim.actor().p," time=",sim.clock_text())
			return check(not festive,label+"，全程日常")
	printerr("TIMEOUT ",sim.actor().p," ",sim.actor().tasks)
	return check(false,label)

func idle()->bool:
	return sim.people.all(func(a):return a.tasks.is_empty() and not a.moving)

func at(place:String)->bool:
	var p:Array=sim.Plan.PLACES[place]
	return sim.actor().zone==p[0] and sim.actor().p.distance_to(Vector2(p[1],p[2]))<=.25

func snapshot()->Dictionary:
	var d=sim.days
	return {
		"账目":[d.ledger.dump(),sim.bag.dump(),d.mail.save(),d.diary.pages],
		"待客":[d.guest,d.visiting,d.treats,d.shared,d.visits,d.savings.plates,sim.meeting,sim.dirty_dishes],
		"行程":[sim.selected,sim.teams,sim.saved_teams,sim.people.map(func(a):
			return [a.zone,a.p,a.tasks,a.busy,snappedf(a.remaining,.000001)])],
		"时间":[sim.year,sim.month,sim.date,snappedf(sim.minutes,.000001),snappedf(sim.time,.000001)],
		"故事":[d.tale.key,d.night.ending,snappedf(sim.story,.000001),sim.story_log,d.eve.save(),d.photos,sim.done]
	}.duplicate(true)

func reload_at(label:String)->void:
	var before:=snapshot()
	var instance:int=sim.days.get_instance_id()
	app.save_game()
	var cfg:=ConfigFile.new()
	if not check(sim.last_save_result==0 and not app.confirming_save() and cfg.load(app.user_save)==OK,label+" 写入磁盘"):return
	app.load_game(true)
	check(sim.days.get_instance_id()!=instance and app.autosave.loaded==app.user_save,label+" 重读独立手动档")
	var after:=snapshot()
	for key in before:
		check(before[key]==after[key],label+" 读档一致 "+key)

func letter(who:String)->Dictionary:
	for row in sim.days.mail.letters:
		if row.type=="neighbour" and row.sender==who:return row
	return {}

func delivery()->void:
	var money:int=sim.bag.money
	var actor:int=sim.selected
	var other:int=(actor+1)%5
	await journal("委托")
	if not await tap("给小枫送热可可"):return
	var tasks:Array=sim.actor().tasks
	if not check(tasks.size()==2 and tasks[0].get("delivery")=="slot1:0" and tasks[1].item=="slot1:0","小枫委托先买后送"):return
	await page("")
	if not advance_until(func():return sim.bag.quantity(actor,COCOA)==1,"实走购买热可可"):return
	check(at("便利店") and sim.bag.money==money-5,"到店才扣 5 枚")
	check(sim.bag.transfer(actor,other,COCOA),"途中把可可交给另一位伙伴")
	var bag:Dictionary=sim.bag.dump()
	if not advance_until(idle,"送货人空手到灯笼广场"):return
	check(at("灯笼广场") and sim.days.ledger.total==0 and letter(FOX).is_empty() and sim.bag.dump()==bag,"不拿别人包里的货，不发报酬或信")
	print("NOTICE ",sim.message)
	check("小枫" in sim.message and "公共包" in sim.message and "街坊来信" in sim.message,"交货失败指明可用背包和重新接单入口")
	check(sim.bag.transfer(other,5,COCOA),"改由公共包供货")
	for i in 45:app._process(.06)
	check(idle() and sim.bag.quantity(5,COCOA)==1 and sim.days.ledger.total==0 and sim.days.reserve(sim,"slot1:0")==-1,"在原地补货再等一轮不会自动交付")
	await journal("委托")
	if not await tap("给小枫送热可可"):return
	check(sim.actor().tasks.size()==1 and sim.days.reserve(sim,"slot1:0")==actor,"重接仍为同一轮，不再采购")
	await page("")
	if not advance_until(idle,"重接后实际交货"):return
	check(sim.bag.quantity(5,COCOA)==0 and sim.bag.money==money-5+17 and sim.days.ledger.history.get(FOX)==1,"扣一杯，只付一次 14+3 枚")
	check(not letter(FOX).is_empty() and sim.days.ledger.offers()[1].token=="slot1:1","小枫寄信并轮换送货槽")

func sweep()->void:
	var money:int=sim.bag.money
	var before:Dictionary=sim.days.ledger.dump()
	await journal("委托")
	if not await tap(SWEEP):return
	check(sim.days.reserve(sim,"slot0:0")==sim.selected and button(SWEEP)==null,"阿栗已被接下，不能再接")
	await page("")
	var route_state:=snapshot()
	app.celebrate()
	if not check(app.routes.visible,"有街坊委托时集合先询问"):return
	var shown:=route_text()
	check(SWEEP in shown and BEAR not in shown,"集合确认框用阿栗的小名")
	print("ROUTE ",shown)
	check("扫净亭前积雪" in shown and sim.HEROES[sim.selected] in shown,"确认框列出接单伙伴和扫雪待办")
	if not await tap("保留原行程"):return
	check(not app.routes.visible and route_state==snapshot(),"取消集合保留待办和原委托")
	if not advance_until(func():return sim.actor().remaining>0. and sim.actor().remaining<1.8,"实走到听雪亭并开始扫雪"):return
	check(at("听雪亭") and sim.current(sim.selected)==SWEEP and sim.actor().tasks[0].duration==2.4 and sim.days.ledger.dump()==before,"到达后仍有 2.4 秒扫雪工序，未提前付钱")
	await page("待办")
	if not await tap(SWEEP) or not await tap("删除"):return
	await page("")
	for i in 45:app._process(.06)
	check(idle() and sim.actor().remaining==0.,"半途删单后超过原工时仍停工")
	check(sim.days.reserve(sim,"slot0:0")==-1 and sim.bag.money==money and sim.days.ledger.dump()==before and letter(BEAR).is_empty(),"中断不付钱、不寄信、不轮换")
	await journal("委托")
	if not await tap(SWEEP):return
	await page("")
	if not advance_until(func():return sim.actor().remaining>0. and sim.actor().remaining<1.5,"重新扫雪至中途"):return
	reload_at("扫雪中")
	if not advance_until(idle,"读档续扫完工"):return
	check(at("听雪亭") and sim.bag.money==money+11 and sim.days.ledger.history.get(BEAR)==1,"阿栗只结算一次 8+3 枚")
	check(sim.days.ledger.offers()[0].token=="slot0:1" and sim.days.ledger.total==2,"两个委托各轮换一次")
	check(sim.days.thanks.get(sim.selected,{}).get("name")==BEAR and "阿栗" in sim.message,"听雪亭现场道谢")
	check("明天到玄关收信" in sim.message,"首次寄信点明送达日和玄关")
	print("THANKS ",sim.message)
	check(sim.days.diary.pages[20261226].lines.any(func(l):return l.kind=="街坊" and sim.days.Ledger.caption(l.detail)==SWEEP),"家庭日记写入扫雪")
	check(not sim.days.accept(sim,"slot0:0") and sim.bag.money==money+11 and idle(),"过期接单不能重领")
	check("委托已经换了" in sim.message,"已轮换与在途占用分开提示")
	print("STALE ",sim.message)
	check(sim.days.mail.letters.filter(func(r):return r.type=="neighbour" and r.sender==BEAR).size()==1,"阿栗只寄一封")

func reply()->void:
	var id:int=letter(BEAR).id
	check(letter(BEAR).date==20261226 and not letter(BEAR).opened and sim.days.mail.unread(sim)==0,"当天信在路上")
	await page("家门信箱")
	if not await tap("阿栗"):return
	check(button("拆信")==null and not sim.days.mail.respond(sim,id,1) and sim.days.guest=="","没收信不能回邀")
	await page("时光")
	if not await tap("睡到明早") or not await tap("确认睡到明早"):return
	if not check(sim.is_bedtime(),"全队排入过夜"):return
	if not advance_until(idle,"亭前回家上床，自然睡醒"):return
	check(sim.date==27 and sim.minutes>=540. and sim.minutes<541. and sim.days.mail.unread(sim)==2,"次晨九点，两封信送到")
	check(not Mail.near(sim) and not sim.days.mail.open(sim,id),"卧室不能隔空收件")
	await page("家门信箱")
	if not await tap("去玄关收件"):return
	if not advance_until(idle,"二楼走到玄关收件"):return
	check(Mail.near(sim),"本人到木信袋旁")
	await page("家门信箱")
	if button("拆信")==null and not await tap("阿栗"):return
	var apples:int=sim.bag.quantity(6,"苹果")
	if not await tap("拆信"):return
	check(letter(BEAR).opened and sim.bag.quantity(6,"苹果")==apples+1 and sim.bag.quantity(5,"苹果")==0,"信中苹果入冰箱，和招待回礼分开")
	check(ui.content.find_children("*","Label",true,false).any(func(l):return l.text==sim.days.REPLIES[BEAR] and l.is_visible_in_tree()),"回信正文对应听雪亭")
	if not await tap("回信请阿栗来吃饭"):return
	check(letter(BEAR).reply==1 and sim.days.guest==BEAR and sim.days.diary.pages[20261227].lines.any(func(l):return l.kind=="回信" and "阿栗" in l.detail),"写回信、邀请和日记同步")
	reload_at("回邀后")
	var before:=snapshot()
	check(not sim.days.mail.open(sim,id) and not sim.days.mail.respond(sim,id,1) and snapshot()==before,"重读不重收、不重复回邀")

func host(n:int)->void:
	var money:int=sim.bag.money
	var apples:int=sim.bag.quantity(5,"苹果")
	var plates:int=sim.days.savings.plates.size()
	await journal("朋友")
	if n==2 and not await tap("邀请阿栗来家里"):return
	var plan:Dictionary=sim.days.supper_plan(sim)
	var cost:=0 if n==1 else 10
	if not check(sim.days.guest==BEAR and not plan.is_empty() and not plan.ready and plan.cost==cost,"第 %d 次备餐预计 %d 枚"%[n,cost]):return
	check(button("一起开饭")==null and button("空手团聚")!=null,"没上桌时不能带汤开饭")
	if not await tap("准备"+SOUP if n==1 else "买齐再做"):return
	if not check(sim.actor().tasks.size()==(1 if n==1 else 4) and sim.actor().tasks.back().get("supper")==SOUP,"按缺料排购物和烹饪"):return
	await page("")
	if n==1:
		if not advance_until(func():return sim.actor().busy=="烹饪 · "+SOUP,"到厨房煮汤"):return
	else:
		if not advance_until(func():return sim.bag.money<money,"第二锅已买第一份材料"):return
		check(sim.bag.money==money-3 and sim.bag.quantity(sim.selected,"胡萝卜")==1,"已付款的胡萝卜在本人包里")
	await journal("朋友")
	var before:=snapshot()
	var people:Array=sim.people.duplicate(true)
	if not await tap("空手团聚"):return
	if not check(app.routes.visible,"备餐中提前集合先询问"):return
	var shown:=route_text()
	check(sim.HEROES.all(func(hero):return hero in shown) and "烹饪 · "+SOUP in shown and (n==1 or "购物 · 牛奶" in shown),"列全五人、备餐和未完成采购")
	if not await tap("保留原行程"):return
	check(not app.routes.visible and sim.people==people and before==snapshot(),"取消后五人状态、行程、分队、钱物、邀请及回礼不变")
	await page("")
	if not advance_until(idle,"完成本轮采购与烹饪"):return
	check(sim.bag.money==money-cost and sim.bag.quantity(7,SOUP)==1 and sim.days.supper_plan(sim).ready,"只扣缺料款，餐桌一份汤")
	check(sim.bag.kitchen_stock(sim.selected,"胡萝卜")==0 and sim.bag.kitchen_stock(sim.selected,"牛奶")==0,"两根胡萝卜和一瓶奶已用掉")
	await journal("朋友")
	if not await tap("一起开饭"):return
	if not check(sim.meeting and sim.days.guest==BEAR and sim.people.all(func(a):return a.tasks.size()==1 and a.tasks[0].kind=="围炉"),"五只实际排队回客厅"):return
	if n==1:
		if not advance_until(func():return sim.actor().moving and sim.meeting,"五只集合途中"):return
		var moving:=snapshot()
		app.pause_game()
		for i in 12:app._process(.06)
		check(sim.pace==0. and snapshot()==moving,"集合中暂停不走动或结算")
		app.pause_game()
		reload_at("集合中")
		# 日常没有单独的散队按钮。这里另测模拟层撤回，前面的确认框取消由实际触点覆盖。
		sim.leave_supper()
		check(not sim.meeting and idle() and sim.days.guest==BEAR and sim.bag.quantity(7,SOUP)==1 and sim.days.visits==0 and sim.days.treats.is_empty(),"中途撤回集合，客人与汤保留且无回礼")
		await journal("朋友")
		if not await tap("一起开饭"):return
	if not advance_until(func():return sim.story>0.,"实际集合开饭"):return
	check(sim.story<=11. and not sim.meeting and sim.days.visits==n and sim.days.guest=="" and sim.days.visiting==BEAR,"只进入日常聚餐并清空邀请")
	check(sim.days.shared==SOUP and sim.bag.quantity(7,SOUP)==0 and sim.days.treats.get(BEAR)==n and sim.bag.quantity(5,"苹果")==apples+1,"喝一锅汤，公共包只加一个苹果")
	check("苹果" in sim.days.last_moment and "阿栗" in sim.days.last_moment,"反馈写明阿栗与回礼")
	if n==2:check(sim.days.savings.plates.size()==plates,"第二次不重领首次奖励")
	reload_at("第 %d 次开饭"%n)
	if not advance_until(func():return sim.story==0.,"吃完散场",220):return
	reload_at("第 %d 次散场"%n)
	check(sim.date==27 and sim.days.visits==n and sim.days.treats.get(BEAR)==n and sim.bag.quantity(5,"苹果")==apples+1,"散场后不重复结算，不跳日")
	check(not festive and not sim.days.night.ending and not sim.done.get("tale_soup_shared",false) and keepsakes==[sim.story_log,sim.days.eve.save(),sim.days.photos],"无圣诞演出、分汤标记、节日对白、纸条或照片")

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	await frames()
	app.set_process(false)
	app.eve.audio=false
	ui=app.ui
	ui.motion_off=true
	sim=app.sim
	app.user_save="user://neighbor_visit_%d.cfg"%OS.get_process_id()
	app.save_guard.mark_current(app.user_save)
	app.autosave.bind(app.user_save)
	app.autosave.begin(app,true)
	app.tale.begin_daily()
	await frames()
	keepsakes=[sim.story_log,sim.days.eve.save(),sim.days.photos].duplicate(true)
	check(sim.days.daily_home() and Mail.Diary.day(sim)==20261226 and sim.bag.money==150 and sim.days.ledger.total==0 and sim.days.mail.letters.is_empty(),"正式日常开局，无历史委托和信件")
	if not failures:await delivery()
	if not failures:await sweep()
	if not failures:await reply()
	if not failures:await host(1)
	if not failures:await host(2)
	check(sim.days.visits==2 and sim.days.treats.get(BEAR)==2 and sim.days.ledger.total==2 and sim.bag.money==163 and sim.bag.quantity(5,"苹果")==2 and sim.bag.quantity(6,"苹果")==1,"两单、两餐、两份回礼和一份信件附件，余款 163 枚")
	app.queue_free()
	await frames()
	print("SNOW_NEIGHBOR_VISIT checks=",checks," failures=",failures)
	quit(1 if failures else 0)
