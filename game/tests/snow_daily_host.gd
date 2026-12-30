extends SceneTree
## 正式日常 begin_daily 入口的独立无头复核。需独立工程和隔离存档。
## --headless --audio-driver Dummy --script res://tests/snow_daily_host.gd -- --isolated
const Life=preload("res://snow_street/life.tscn")
const Story=preload("res://snow_street/tale_state.gd")
const Breakfast=preload("res://snow_street/breakfast.gd")

var app
var sim
var checks:=0
var failures:=0
var old_log:Array=[]
var old_notes:Dictionary={}
var old_photos:Array=[]
var user_save:String=""

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var app_dir:=OS.get_environment("APPDATA").replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not "--isolated" in flags or "--free-life" in flags \
			or not app_dir.begins_with(base) or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base):
		printerr("需要无头静音、独立 builds/verify 存档和 --isolated，不能带 --free-life")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	else:
		print("PASS ",label)
	return ok

func _finalize()->void:
	var tree_root:=get_root()
	if tree_root==null or tree_root.has_meta("daily_host_done"):return
	tree_root.set_meta("daily_host_done",true)
	if app and is_instance_valid(app):
		app.queue_free()
		await frame(2)
	print("SNOW_DAILY_HOST checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func frame(n:=2)->void:
	for i in n:await process_frame

func buttons(text:String,exact:=true)->Array[Button]:
	return find_buttons(app.ui.content,text,exact)

func find_buttons(node:Node,text:String,exact:=true)->Array[Button]:
	var found:Array[Button]=[]
	if node is Button:
		var b:Button=node
		if not b.is_queued_for_deletion() and b.is_visible_in_tree() and not b.disabled \
				and (b.text==text if exact else (text in b.text)):found.append(b)
	for child in node.get_children():
		found+=find_buttons(child,text,exact)
	return found

func tap(b:Button,label:String)->bool:
	if not check(b!=null and b.is_visible_in_tree() and not b.disabled,"按钮可点 "+label):return false
	await frame(2)
	var at:=b.get_global_transform_with_canvas()*(b.size*.5)
	check(get_root().get_visible_rect().has_point(at),"按钮在视口内 "+label)
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=7
		e.position=at
		e.pressed=down
		get_root().push_input(e,true)
		await frame(2)
	return true

func tap_first(text:String,label:String,exact:=false)->bool:
	var found:=buttons(text,exact)
	if not check(not found.is_empty(),"找到 "+label+" / "+text):return false
	return await tap(found[0],label)

# 字典按键比较。读档后提示、自动保存状态和寻路缓存会重建，独立核对真实写入。
func snapshot(clear_legacy_ending:=false)->Dictionary:
	var day=sim.days
	return {
		"mode":[day.tale.key,day.daily_home(),day.ledger.history,day.ledger.total],
		"host":[day.visits,day.treats,day.shared,day.guest,day.visiting],
		"collection":[day.eve.save(),day.photos,sim.story_log,day.savings.plates],
		"status":[sim.done,0. if clear_legacy_ending else sim.story,sim.meeting,sim.dirty_dishes,
				false if clear_legacy_ending else day.night.ending,false if clear_legacy_ending else day.night.closer],
		"inventory":sim.bag.dump(),
		"teams":[sim.teams,sim.saved_teams,sim.selected],
		"people":sim.people.map(func(a):return [a.zone,a.p,a.tasks,a.busy,snappedf(a.remaining,.000001)]),
		"calendar":[sim.year,sim.month,sim.date,snappedf(sim.minutes,.000001),snappedf(sim.time,.000001)]
	}.duplicate(true)

func wait_for_departure()->void:
	check(sim.story>0. and sim.story<=11. and not sim.days.night.ending,"只播放普通聚餐")
	var clean:=true
	for i in 260:
		app._process(.06)
		if sim.days.night.ending or app.eve.active or app.tale.guiding():clean=false
		if sim.story<=0.:break
	check(clean and sim.story==0. and not sim.days.night.ending,"普通聚餐落幕，不接平安夜")

func walk()->bool:
	for i in 3000:
		app._process(.06)
		if sim.people.all(func(a):return a.tasks.is_empty() and not a.moving):return true
	return false

func place(place_name:String)->void:
	var target:Array=sim.Plan.PLACES[place_name]
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=target[0]
		sim.people[i].p=sim.position_for(target[0],Vector2(target[1],target[2]),i)
	app._update_view()

func daily_entry()->void:
	app=Life.instantiate()
	root.add_child(app)
	await frame(2)
	app.set_process(false)
	app.eve.audio=false
	app.ui.motion_off=true
	app.user_save="user://daily_host.cfg"
	user_save=app.user_save
	sim=app.sim
	app.save_guard.mark_current(user_save)
	app.autosave.bind(user_save)
	app.autosave.begin(app,true)
	app.tale.begin_daily()
	await frame(2)
	check(sim.days.tale.key==Story.DAILY and not app.tale.guiding(),"正式 begin_daily 进入日常")
	check(sim.date==26 and sim.minutes==540. and sim.year==2026,"日常开局 2026-12-26 09:00")
	check(not sim.days.night.ending and sim.story==0.,"日常开局不带午夜结算")
	check(app.story_log.entry.visible==false,"日常开局无演出总览常驻入口")
	check(sim.bag.kitchen_stock(0,"胡萝卜")==2 and sim.bag.kitchen_stock(0,"牛奶")==1,"开局冰箱有两根胡萝卜和一瓶牛奶")
	check(sim.bag.money==150,"开局萝卜币 150")
	check(sim.done.get(Breakfast.KEY,"")=="active","开局早餐目标 active")
	check(app.ui.notice_text=="","开局不闪限时提示")
	app.ui.render()
	await frame(2)
	check(app.ui.invite_button.is_visible_in_tree() and app.ui.fold_goal.is_visible_in_tree(),
			"开局目标与收起按钮可见")
	check("浓汤" in app.ui.invite_button.text and app.ui.fold_goal.text=="收起","开局只强调一锅浓汤并可收起")
	old_log=sim.story_log.duplicate(true)
	old_notes=sim.days.eve.save()
	old_photos=sim.days.photos.duplicate(true)

func menu_absent(page_name:String,words:Array,label:String)->void:
	app.ui.show_page("")
	await frame(1)
	app.ui.render()
	await frame(1)
	app.ui.show_page(page_name)
	await frame(2)
	if not check(app.ui.page==page_name,"打开页面 "+label):return
	var all:=""
	for b:Button in app.ui.content.find_children("*","Button",true,false):
		all+=" "+b.text
	for l:Label in app.ui.content.find_children("*","Label",true,false):
		all+=" "+l.text
	for word:String in words:
		check(not (word in all),label+" 无 "+word)
	app.ui.show_page("")
	await frame(1)
	app.ui.render()
	await frame(1)

func menu_pages()->void:
	await menu_absent("生活",["平安夜","过一次平安夜"],"生活页")
	await menu_absent("时光",["平安夜","过一次平安夜"],"时光页")
	app.ui.show_page("手帐")
	await frame(2)
	check(app.ui.page=="手帐","打开手帐页")
	var tabs:Array[String]=[]
	for b:Button in app.ui.content.find_children("*","Button",true,false):
		if b.is_visible_in_tree():tabs.append(b.text)
	if not check(not ("今晚，挤一挤" in tabs) and not ("平安夜" in tabs),"手帐无平安夜入口"):return
	check(app.story_log.entry.visible==false,"日常手帐也不常驻演出总览")
	var side_button:Button=null
	for b:Button in app.ui.panel.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.text=="拜访朋友":side_button=b
	if not check(side_button!=null,"手帐拜访朋友入口"):return
	await tap(side_button,"手帐拜访朋友")
	check(app.ui.section_name=="朋友","手帐切到朋友页")
	app.ui.render()
	await frame(2)
	app.ui.show_page("")
	await frame(2)
	app.ui.render()
	await frame(2)
	if not await tap(app.ui.fold_goal,"收起第一件事"):return
	check(sim.done.get(Breakfast.KEY,"")=="folded" and not app.ui.invite_button.is_visible_in_tree(),
			"点收起后常显目标消失")
	check(not app.ui.fold_goal.is_visible_in_tree(),"收起按钮自身也消失")
	app.ui.show_page("")
	await frame(1)
	app.ui.show_page("生活")
	await frame(2)
	check(app.ui.page=="生活" and Breakfast.status(sim)=="folded","收起后生活页可接回")
	var life_words:=""
	for b:Button in app.ui.content.find_children("*","Button",true,false):
		life_words+=" "+b.text
	check("胡萝卜浓汤" in life_words or "接着做浓汤" in life_words,"收起后生活页保留浓汤目标")

func fridge_positions()->void:
	var fridge:Array=sim.Plan.PLACES["冰箱"]
	var fz:int=fridge[0]
	var center:=Vector2(fridge[1],fridge[2])
	var offsets:=[Vector2.ZERO,Vector2(1.1,0.),Vector2(-1.1,0.)]
	for pos in offsets:
		for i in 5:
			sim.clear(i)
			sim.people[i].zone=fz
			sim.people[i].p=sim.position_for(fz,center+pos,i)
		app._update_view()
		check(app.near_name=="冰箱","冰箱站位 "+str(pos)+" 识别冰箱")
		app.interact()
		await frame(2)
		check(app.ui.page=="家庭厨房" and app.ui.kitchen_menu.screen=="冰箱" \
				and app.ui.kitchen_menu.stock.receipt=="","冰箱三站位不退回生活菜单 "+str(pos))
		app.ui.show_page("")
		await frame(1)
	app.ui.render()
	await frame(2)

func furniture_actions()->void:
	var targets:={}
	for name:String in ["沙发","客厅","餐桌","圣诞树"]:
		if sim.Plan.PLACES.has(name):targets[name]=sim.Plan.PLACES[name]
	for name:String in ["沙发","客厅","餐桌","圣诞树"]:
		if not targets.has(name):
			check(false,"缺少站位 "+name)
			continue
		var spot:Array=targets[name]
		var z:int=spot[0]
		var p:=Vector2(spot[1],spot[2])
		for i in 5:
			sim.clear(i)
			sim.people[i].zone=z
			sim.people[i].p=sim.position_for(z,p,i)
		app._update_view()
		check(app.near_name==name,"日常家具近名 "+name+" 实际 "+app.near_name)
		app.interact()
		await frame(2)
		match name:
			"沙发":
				check(app.ui.page=="家居布置" and app.ui.daily.home_tab=="在家","沙发进入落座布置")
			"客厅":
				check(app.ui.page=="家居布置" and app.ui.daily.home_tab=="在家" and sim.days.furniture.section=="",
						"客厅进入家居布置默认在家页")
			"餐桌":
				check(app.ui.page=="家庭厨房" and app.ui.kitchen_menu.screen=="餐桌","餐桌进入用餐页")
			"圣诞树":
				check(app.ui.page=="" and sim.actor().tasks.any(func(t):return t.kind=="点树灯"),"圣诞树优先点树灯")
				check(not app.eve.active and not sim.days.night.ending,"点树灯不进节日演出")
				sim.clear(0)
		await frame(1)
		if app.ui.page!="":
			app.ui.show_page("")
			await frame(1)
	check(not app.eve.active and sim.story==0. and not sim.days.night.ending,"四个家具动作都不进圣诞")
	place("厨房")

func original_story_control()->void:
	sim.bag.restore(sim.bag.dump())
	app.tale.st.key=""
	app.tale.begin()
	check(sim.days.tale.key=="paper" and app.tale.guiding(),"原故事 begin 正常开始")
	check(sim.story_log.is_empty() and sim.days.eve.count()==0,"原故事从干净对白和纸条开始")
	app.tale.leave()
	check(not app.tale.guiding() and app.tale.st.away,"原故事可暂离")
	app.tale.st.key=""
	app.tale.st.away=false
	app.tale.st.line=0
	app.tale.begin_daily()
	check(sim.days.tale.key==Story.DAILY and not app.tale.st.away,"从真实 begin_daily 恢复独立日常")
	check(not app.tale.guiding() and not sim.days.night.ending,"回日常后故事旁白退出")

func guest_invite_and_cook()->void:
	var fridge_stock:Dictionary=sim.bag.items(6)
	var need_carrot:int=maxi(0,2-int(fridge_stock.get("胡萝卜",0)))
	var need_milk:int=maxi(0,1-int(fridge_stock.get("牛奶",0)))
	check(need_carrot==2 and need_milk==1,"从故事转回日常，此时冰箱缺两根胡萝卜和一瓶牛奶")
	if not check(sim.bag.money>=3*need_carrot+4*need_milk,"萝卜币足够买齐欠缺食材"):return
	if not check(sim.days.ledger.finish("slot0:0",0,sim.bag),"真实委托记下阿栗回信"):return
	app.ui.show_page("")
	await frame(1)
	app.ui.render()
	await frame(1)
	app.ui.show_page("手帐")
	await frame(2)
	if not check(app.ui.page=="手帐","打开手帐邀请阿栗"):return
	var side_button:Button=null
	for b:Button in app.ui.panel.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.text=="拜访朋友":side_button=b
	if not check(side_button!=null,"手帐拜访朋友入口"):return
	await tap(side_button,"手帐拜访朋友")
	if not check(app.ui.page=="手帐" and app.ui.section_name=="朋友","停在手帐朋友页"):return
	if not await tap_first("邀请阿栗来家里","手帐邀请阿栗"):return
	check(sim.days.guest=="栗色小熊","通过真实菜单邀请阿栗")
	check(app.ui.page=="手帐" and app.ui.section_name=="朋友","邀请后留在手帐朋友页")
	app.ui.rebuild()
	await frame(2)
	var host_plan:Dictionary=sim.days.supper_plan(sim)
	check(not host_plan.is_empty() and not host_plan.ready and int(host_plan.cost)==10,
			"真实招待计划缺菜且需 10 枚萝卜币")
	var join:Button=null
	var prepare_button:Button=null
	for b:Button in app.ui.panel.find_children("*","Button",true,false):
		if not b.is_visible_in_tree() or b.disabled:continue
		if b.text=="空手团聚":join=b
		check(b.text!="一起开饭" and not b.text.begins_with("先喝"),"缺菜不开放带汤聚餐")
		if "准备胡萝卜浓汤" in b.text or "买齐再做" in b.text:prepare_button=b
	check(join!=null and not join.disabled,"缺菜时只开放空手团聚，一起开饭未误开放")
	if not check(prepare_button!=null,"找到准备阿栗爱吃的汤"):return
	await tap(prepare_button,"准备阿栗爱吃的汤")
	check(sim.actor().tasks.any(func(t):return t.get("supper","")=="胡萝卜浓汤"),"准备浓汤排入真实待办")
	check(walk(),"实走买齐并煮出待客的汤")
	check(sim.bag.quantity(7,"胡萝卜浓汤")==1,"阿栗的汤上桌一份")
	check(sim.days.supper_plan(sim).ready,"备齐后招待计划已可开饭")
	app.ui.show_page("")
	await frame(1)
	app.ui.render()
	await frame(1)

func roundtrip(tag:String)->void:
	if not check(not app.confirming_save() and not app.managing_saves(),tag+" 无待确认弹窗"):return
	var before_state:=snapshot()
	app.autosave.active=false
	app.save_game()
	var cfg:=ConfigFile.new()
	var written:bool=cfg.load(user_save)==OK
	check(written and sim.last_save_result==0 and not app.confirming_save(),
			"写入隔离存档 "+tag+" notice="+app.ui.notice_text+" result="+str(sim.last_save_result))
	if not written:return
	var before:int=int(cfg.get_value("life","dirty_dishes",-1))
	sim.dirty_dishes=before+11
	app.load_game(true)
	var actual:=snapshot()
	for key in before_state:
		check(actual[key]==before_state[key],tag+" 读档一致 "+key)
	check(sim.dirty_dishes==before and actual==before_state,
			"确实从磁盘读回 "+tag+" notice="+app.ui.notice_text+" loaded="+app.autosave.loaded)
	app.save_guard.mark_current(user_save)
	check(app.autosave.loaded==user_save and not app.confirming_save() and not app.managing_saves(),
			"读档后无待确认弹窗 "+tag)

func host_meal()->void:
	app.celebrate()
	if app.routes.visible:
		var confirm:Button=null
		for b:Button in app.routes.find_children("*","Button",true,false):
			if b.is_visible_in_tree() and b.text=="更改行程":confirm=b
		if not check(confirm!=null,"确认团聚替换行程按钮"):return
		await tap(confirm,"确认团聚替换行程")
	check(sim.meeting and sim.days.guest=="栗色小熊","日常招待阿栗开始集合")
	var mid_before:=snapshot()
	app.pause_game()
	check(sim.pace==0.,"暂停生效")
	for i in 12:app._process(.06)
	check(snapshot()==mid_before,"暂停期间集合不推进")
	app.pause_game()
	check(sim.pace>0.,"暂停恢复")
	roundtrip("集合中")
	check(snapshot()==mid_before and sim.meeting,"集合中途读档不改变行程")
	check(walk(),"五只实走到客厅完成团聚")
	check(not sim.meeting and sim.days.visits==1,"聚餐完成一次")
	check(sim.days.treats.get("栗色小熊",0)==1,"阿栗回礼记一次")
	check(sim.bag.quantity(5,"苹果")>=1,"苹果进公共包至少一份")
	check(sim.days.shared=="胡萝卜浓汤" and sim.days.guest=="","本次共食记录正确且邀请清空")
	roundtrip("用餐中")
	wait_for_departure()
	check(sim.story==0. and not sim.days.night.ending,"日常招待不进入午夜演出")
	check(not sim.done.get("tale_soup_shared",false),"日常招待不写主线分汤标记")
	check(not app.eve.active and not app.tale.guiding(),"散场不进入节日五幕")
	check(sim.story_log==old_log and sim.days.eve.save()==old_notes and sim.days.photos==old_photos,
			"不写平安夜对白、纸条和合影")
	var after_meal:=snapshot()
	roundtrip("散场后")
	check(snapshot()==after_meal and sim.days.visits==1 and sim.days.treats.get("栗色小熊",0)==1,
			"散场读档不重复结算")
	app.pause_game()
	check(sim.pace==0.,"散场后可暂停")
	for i in 10:app._process(.06)
	check(snapshot()==after_meal,"散场暂停不结算")
	app.pause_game()
	check(sim.pace>0.,"散场暂停恢复")
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await frame(2)
	check(sim.days.visits==1 and sim.days.treats.get("栗色小熊",0)==1 and not sim.days.night.ending,
			"切后台恢复不触发午夜")

func midnight_guards()->void:
	var last_date:int=sim.date
	sim.minutes=23.*60.+59.5
	for i in 120:app._process(.06)
	app.ui.render()
	await frame(2)
	check(not sim.days.night.ending and sim.story==0.,"跨午夜不结算演出")
	check(sim.story_log==old_log and sim.days.eve.save()==old_notes,"跨午夜不补纸条或对白")
	check(not app.eve.active and not app.story_log.entry.visible,"跨午夜不弹邀请也不回看")
	app.pause_game()
	for i in 30:app._process(.06)
	check(not sim.days.night.ending and sim.story==0.,"午夜暂停不结算")
	app.pause_game()
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await frame(2)
	check(not sim.days.night.ending and sim.story==0. and not app.eve.active,"午夜切后台恢复不结算")
	check(sim.date==last_date+1 and sim.minutes<10.,"确实跨过午夜")
	var before:=snapshot()
	roundtrip("午夜后")
	check(not sim.days.night.ending and sim.story==0. and snapshot()==before,"午夜后读档不补零点")
	check(sim.days.eve.save()==old_notes and sim.days.photos==old_photos,"午夜后收藏不变")

func second_gift_once()->void:
	var plates_before:int=sim.days.savings.plates.size()
	var apples_before:int=sim.bag.quantity(5,"苹果")
	var balance:int=sim.bag.money
	for ingredient in ["胡萝卜","胡萝卜","牛奶"]:
		if not check(sim.bag.buy(0,ingredient),"新买食材 "+ingredient):return
	check(sim.bag.money==balance-10,"第二锅按实扣款")
	check(sim.bag.cook(0,"胡萝卜浓汤"),"再做一份汤")
	check(sim.bag.quantity(7,"胡萝卜浓汤")==1,"第二份汤上桌")
	app.ui.show_page("")
	await frame(1)
	app.ui.show_page("手帐")
	await frame(2)
	var side_button:Button=null
	for b:Button in app.ui.panel.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.text=="拜访朋友":side_button=b
	if check(side_button!=null,"再次拜访朋友入口"):await tap(side_button,"再次拜访朋友")
	if not await tap_first("邀请阿栗来家里","再次邀请阿栗"):return
	app.celebrate()
	if app.routes.visible:
		var confirm:Button=null
		for b:Button in app.routes.find_children("*","Button",true,false):
			if b.is_visible_in_tree() and b.text=="更改行程":confirm=b
		if not check(confirm!=null,"第二次确认集合按钮"):return
		await tap(confirm,"第二次确认集合")
	check(walk(),"第二次实走完成招待")
	wait_for_departure()
	check(sim.days.treats.get("栗色小熊",0)==2,"阿栗回礼累计两次")
	check(sim.bag.quantity(5,"苹果")>=apples_before+1,"第二次至少加一份苹果回礼")
	check(sim.days.savings.plates.size()==plates_before,"第二次分餐无重复首次奖励")
	check(not sim.days.night.ending and sim.story==0.,"第二次招待仍不进午夜")
	check(sim.story_log==old_log and sim.days.eve.save()==old_notes,"两次招待均无节日记录")
	roundtrip("回礼后")
	check(sim.days.treats.get("栗色小熊",0)==2 and sim.bag.quantity(5,"苹果")==apples_before+1,
			"回礼读档不重发")

func old_story_ending_guard()->void:
	check(sim.days.eve.remember("midnight","cheek"),"旧档已有零点纸条")
	sim.days.add_print("1201","旧合影",false)
	check(sim.days.photos.size()==1,"旧档已有合影")
	check(sim.days.eve.count()==1 and sim.days.photos.size()==1,"旧档收藏就绪")
	sim.days.night.ending=true
	sim.days.night.closer=false
	sim.story=2.
	sim.done["tale_soup_shared"]=true
	sim.days.shared="胡萝卜浓汤"
	app.save_game()
	app.save_guard.mark_current(user_save)
	var cfg:=ConfigFile.new()
	if not check(cfg.load(user_save)==OK,"旧档写入成功"):return
	var before_hash:=snapshot(true)
	var dishes_before:int=int(cfg.get_value("life","dirty_dishes",-1))
	sim.dirty_dishes+=7
	app.load_game(true)
	check(sim.dirty_dishes==dishes_before and snapshot()==before_hash,"旧档确实从磁盘读回")
	app.save_guard.mark_current(user_save)
	check(not sim.days.night.ending and sim.story==0.,"误入 ending 的旧日常读档退出零点")
	check(sim.days.eve.count()==1 and sim.days.photos.size()==1,"保留已有纸条和旧合影")
	check(sim.days.eve.last("midnight")=="cheek","不补写新纸条结果")
	check(sim.days.shared=="胡萝卜浓汤" and sim.done.get("tale_soup_shared",false),"原有分食记录不被清空")
	check(sim.dirty_dishes==dishes_before,"误入 ending 读档不结算分餐")
	var story_before:Array=sim.story_log.duplicate(true)
	var treats_before:int=sim.days.treats.get("栗色小熊",0)
	var apples_before:int=sim.bag.quantity(5,"苹果")
	for i in 60:app._process(.06)
	check(not sim.days.night.ending and sim.story==0.,"清理后继续跑不重开零点")
	var photos_still:Array=sim.days.photos
	check(sim.days.eve.count()==1 and not photos_still.is_empty(),"不补纸条或合影")
	check(sim.story_log==story_before and sim.days.treats.get("栗色小熊",0)==treats_before
			and sim.bag.quantity(5,"苹果")==apples_before,"不清空收藏也不重复回礼")

# 明列预期，避免照抄运行时的 TASTES 让配错菜或回礼也通过。
const HOST_CASES={
	"栗色小熊":["胡萝卜浓汤","苹果"],"赤狐":["热可可","牛奶"],
	"三花猫":["草莓牛奶","鸡蛋"],"大熊猫":["姜饼","茶叶"],
	"垂耳犬":["胡萝卜浓汤","面粉"],"花栗鼠":["姜饼","草莓"]
}

func friends_page()->void:
	if app.ui.page!="手帐":app.ui.show_page("手帐")
	app.ui.section("朋友")
	await frame(3)

func invite_from_book(who:String)->bool:
	await friends_page()
	var caption:String="邀请"+sim.days.Ledger.name_of(who)+"来家里"
	var found:=buttons(caption,false)
	if not check(found.size()==1 and HOST_CASES[who][0] in found[0].text,caption+" 显示偏好"):return false
	app.ui.content.get_parent().ensure_control_visible(found[0])
	if not await tap(found[0],caption):return false
	return check(sim.days.guest==who,caption+" 邀请生效")

func route_state()->Array:
	return [snapshot(),sim.people,sim.pace,sim.manual,sim.history,sim.days.kitchen.packs].duplicate(true)

func route_choice(words:String)->bool:
	var found:=find_buttons(app.routes,words)
	if not check(app.routes.visible and found.size()==1,"行程弹窗 "+words):return false
	return await tap(found[0],words)

func host_limits()->void:
	# 延续阿栗两次回礼的日常档。仅余额、分队和补满队列用夹具。
	if not await invite_from_book("栗色小熊"):return
	var balance:int=sim.bag.money
	sim.bag.money=9
	var before:=route_state()
	if not await tap_first("买齐再做","差一枚萝卜币"):return
	check("萝卜币不够" in sim.message and route_state()==before,"缺料缺钱不排半单、不扣款、不撤邀请")
	sim.bag.money=balance
	sim.teams=[[0,1],[2,3],[4]]
	sim.select(0)
	check(sim.days.accept(sim,sim.days.ledger.offers()[1].token),"接送货委托")
	sim.select(2)
	check(sim.visit("便利店",true,"购物","苹果",1.1,true),"别队采买")
	sim.select(0)
	for i in 5:
		var a:Dictionary=sim.people[i]
		for n in range(a.tasks.size(),24):
			sim.queue(i,a.zone,a.p,"占位 %d/%d"%[i,n])
	check(sim.people.all(func(a):return a.tasks.size()==24),"两双一单五人各 24 项")
	before=route_state()
	if not await tap_first("买齐再做","满载备餐"):return
	check("放不下" in sim.message and route_state()==before,"24 项不挤掉送货或采买")
	if not await tap_first("空手团聚","满载缺菜集合"):return
	var detail:=""
	for l:Label in app.routes.find_children("*","Label",true,false):
		if l.is_visible_in_tree():detail+=l.text
	for i in 5:
		check(sim.HEROES[i] in detail and ("占位 %d/23"%i) in detail,"列明伙伴与末项 "+sim.HEROES[i])
	check("招待阿栗" in detail and "送热可可" in detail and "购物 · 苹果" in detail,"列明客人、送货和采买")
	if not await route_choice("保留原行程"):return
	check(not app.routes.visible and route_state()==before,"取消集合逐人保留任务、进度、速度、分队、物品和客人")
	if not await tap_first("取消邀请","收回邀请"):return
	before[0].host[3]=""
	check(route_state()==before,"收回邀请只清客人")
	for i in 5:sim.clear(i)
	if not await invite_from_book("栗色小熊"):return
	if not await tap_first("买齐再做","半途确认前采购"):return
	app.ui.show_page("")
	for n in 3000:
		app._process(.06)
		if sim.bag.money<balance:break
	if not check(sim.bag.money==balance-3 and sim.bag.quantity(0,"胡萝卜")==1 and sim.actor().tasks.size()==3,"刚买到第一根胡萝卜"):return
	await friends_page()
	before=route_state()
	if not await tap_first("空手团聚","采购中集合"):return
	if not await route_choice("保留原行程"):return
	check(route_state()==before,"半途保留已购材料和后续备餐")
	app.ui.show_page("")
	check(walk() and sim.bag.money==balance-10 and sim.bag.quantity(7,"胡萝卜浓汤")==1,"原行程续做一份汤")
	check(sim.visit("便利店",true,"购物","苹果",1.1,true),"足量时另排采买")
	await friends_page()
	before=route_state()
	if not await tap_first("一起开饭","足量集合"):return
	if not await route_choice("保留原行程"):return
	check(route_state()==before,"有汤取消不扣饭")
	if not await tap_first("一起开饭","再次集合"):return
	if not await route_choice("更改行程"):return
	check(sim.meeting and sim.people.all(func(a):return a.tasks.size()==1 and a.tasks[0].kind=="围炉") and sim.teams==before[0].teams[0],"同意才替换五人待办，保留分队")
	check(sim.bag.dump()==before[0].inventory and snapshot().host==before[0].host,"集合前不提前吃饭或发礼")

func check_letter(who:String,count:int,gift:String)->void:
	await friends_page()
	var caption:String="邀请"+sim.days.Ledger.name_of(who)+"来家里"
	var found:=buttons(caption,false)
	if not check(found.size()==1,who+" 饭后可再邀"):return
	var rows:=[]
	for l:Label in found[0].get_parent().find_children("*","Label",true,false):
		if l.is_visible_in_tree() and "招待 " in l.text:rows.append(l.text)
	check(rows==["招待 %d 次    ·    回礼是%s"%[count,gift]],who+" 本人手帐次数和回礼")

func finish_host(who:String)->void:
	var dish:String=HOST_CASES[who][0]
	var gift:String=HOST_CASES[who][1]
	var expected:Dictionary=sim.bag.dump()
	expected.boxes[7].erase(dish)
	expected.boxes[5][gift]=expected.boxes[5].get(gift,0)+1
	var treats:Dictionary=sim.days.treats.duplicate()
	treats[who]=treats.get(who,0)+1
	var visits:int=sim.days.visits
	var dirty:int=sim.dirty_dishes
	if not check(sim.meeting and sim.bag.quantity(7,dish)==1 and walk(),who+" 实走赴宴"):return
	check(sim.days.shared==dish and sim.days.visiting==who and sim.days.guest=="" and sim.dirty_dishes==dirty+1,who+" 分一份"+dish)
	check(sim.bag.dump()==expected and sim.days.treats==treats and sim.days.visits==visits+1,who+" 只入一份"+gift)
	roundtrip(who+" 入席")
	wait_for_departure()
	check(sim.bag.dump()==expected and sim.days.treats==treats and sim.days.visits==visits+1 and sim.dirty_dishes==dirty+1,who+" 读档散场不重领")
	await check_letter(who,treats[who],gift)
	app.ui.show_page("")

func host_matrix()->void:
	await host_limits()
	if failures:return
	await finish_host("栗色小熊")
	# 用账本结单作回信前置，后续从朋友页点邀约、采购和开饭。
	check(sim.bag.buy(0,"热可可"),"备齐送货物品")
	for token in ["slot1:0","slot0:1","slot0:2","slot2:0","slot2:1"]:
		check(sim.days.ledger.finish(token,0,sim.bag),"结单夹具 "+token)
	for who:String in HOST_CASES:
		if failures:return
		if who=="栗色小熊":continue
		if not await invite_from_book(who):return
		var plan:Dictionary=sim.days.supper_plan(sim)
		var dish:String=HOST_CASES[who][0]
		var balance:int=sim.bag.money
		check(plan.dish==dish and not plan.ready and plan.cost>0,who+" 缺料准备"+dish)
		if not await tap_first("带回热可可" if dish=="热可可" else "买齐再做",who+" 备餐"):return
		check(sim.days.supper_plan(sim).cook==0 and sim.bag.money==balance,who+" 排队未扣钱")
		app.ui.show_page("")
		if not check(walk() and sim.bag.money==balance-plan.cost and sim.days.supper_plan(sim).ready,who+" 实走按价上桌"):return
		await friends_page()
		if not await tap_first("一起开饭",who+" 开饭"):return
		await finish_host(who)

func wrong_meal()->void:
	check(sim.bag.buy(0,"热可可") and sim.bag.transfer(0,7,"热可可"),"错菜只摆热可可")
	if not await invite_from_book("三花猫"):return
	var treats:Dictionary=sim.days.treats.duplicate()
	var visits:int=sim.days.visits
	var expected:Dictionary=sim.bag.dump()
	expected.boxes[7].erase("热可可")
	if not await tap_first("先喝热可可","花卷改喝可可"):return
	check(walk() and sim.days.shared=="热可可" and sim.days.visiting=="三花猫","非偏好热饮也能聚餐")
	wait_for_departure()
	check(sim.days.visits==visits+1 and sim.days.treats==treats and sim.bag.dump()==expected,"错菜只扣可可，不领鸡蛋、不加招待次数")
	await check_letter("三花猫",1,"鸡蛋")
	app.ui.show_page("")

func gift_limit()->void:
	# 独立背包极端夹具，不表示正常玩法能积攒到上限。
	var bag=sim.Pantry.new()
	check(bag.cook(0,"胡萝卜浓汤"),"极限夹具上汤")
	var data:Dictionary=bag.dump()
	data.boxes[5]["苹果"]=bag.MAX_AMOUNT
	if not check(bag.restore(data),"公共包苹果达到 MAX_AMOUNT"):return
	check(not bag.share_meal("胡萝卜浓汤","苹果") and "放不下" in bag.error and bag.dump()==data,"回礼预检失败不扣饭")
	data.boxes[5]["苹果"]-=1
	check(bag.restore(data) and bag.share_meal("胡萝卜浓汤","苹果"),"剩一格可分饭")
	check(bag.quantity(7,"胡萝卜浓汤")==0 and bag.quantity(5,"苹果")==bag.MAX_AMOUNT,"恰好一份回礼不溢出")


func run()->void:
	await daily_entry()
	await menu_pages()
	await fridge_positions()
	await furniture_actions()
	await original_story_control()
	await guest_invite_and_cook()
	if failures:await _finalize();return
	await host_meal()
	if failures:await _finalize();return
	await midnight_guards()
	if failures:await _finalize();return
	await second_gift_once()
	if failures:await _finalize();return
	await old_story_ending_guard()
	if failures:await _finalize();return
	print("BASE checks=",checks)
	gift_limit()
	await host_matrix()
	if not failures:await wrong_meal()
	await _finalize()
