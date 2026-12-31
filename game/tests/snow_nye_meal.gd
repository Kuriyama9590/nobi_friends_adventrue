extends "res://tests/snow_first_meal_walk.gd"
## 沿用首餐的正式登记、根视口触屏和独立用户目录。每次运行只走一份新日常档。
var returns:=0

func _back(page:String,screen:="")->bool:
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await stage_view()
	returns+=1
	return check(ui.page==page and (screen=="" or km.screen==screen),"系统返回 "+page+" "+screen,[ui.page,km.screen])

func _resume_goal()->bool:
	if not await _menu("生活"):return false
	if not await tap_exact("接着做浓汤"):return false
	return check(Goal.status(sim)=="active" and find_exact(Goal.SOUP)!=null,"手动恢复目标")

func _refusals()->bool:
	var bag:Dictionary=sim.bag.dump()
	for attempt in 3:
		if not await _menu("生活") or not await tap_exact("先做别的"):return false
		if not await _close_page():return false
		for i in 12:game._process(.05)
		await stage_view()
		if not check(Goal.status(sim)=="later" and not ui.fold_goal.is_visible_in_tree() \
				and not ui.invite_button.is_visible_in_tree() and not Focus.read(ui).focus.has("step") \
				and sim.bag.dump()==bag and ui.page=="","拒绝后不自动接回 %d"%(attempt+1)):return false
		if attempt<2:
			if not await _resume_goal() or not await _close_page():return false
	if not await _primary("做饭","冰箱"):return false
	if not await _back("家庭厨房","首页"):return false
	await _frame("放下后厨房")
	check(find_prefix("看看做法    ·    "+Goal.SOUP)==null,"放下后不再把浓汤作为今日推荐")
	if not await tap_prefix("食谱    ·") or not await tap_prefix("只看能做的"):return false
	if not await _close_page() or not await _primary("做饭","菜谱"):return false
	if not check(find_exact(Goal.SOUP)!=null and sim.bag.dump()==bag and Goal.status(sim)=="later","菜谱收起重进保留筛选和选择"):return false
	if not await _close_page() or not await _resume_goal():return false
	if not await tap_exact(Goal.SOUP) or not await tap_exact("做法与配料"):return false
	if not await tap_exact("一起动手") or not await tap_exact("切好配菜"):return false
	if not check(km.screen=="合做" and km.stage==1,"切配后停手"):return false
	if not await _close_page() or not await _menu("生活") or not await tap_exact("先做别的"):return false
	if not await _close_page() or not await _travel("沙发"):return false
	if not await _hud(ui.touch.first,"沙发主键") or not await tap_exact("自己坐下"):return false
	for i in 900:
		sim.update(.05,Vector2.ZERO,true)
		if sim.days.furniture.seated(sim,0)>=0:break
	await stage_view()
	if not check(sim.days.furniture.seated(sim,0)>=0 and ui.page=="","实际落座"):return false
	for i in 900:
		sim.update(.05,Vector2.ZERO,true)
		if sim.actor().tasks.is_empty():break
	await stage_view()
	if not await _menu("生活") or not await tap_exact("家务") or not await tap_exact("五只一起小憩"):return false
	for i in 1400:
		sim.update(.05,Vector2.ZERO,true)
		if sim.actor().busy=="睡觉":break
	await stage_view()
	if not check(sim.actor().busy=="睡觉" and ui.page=="","小憩中"):return false
	if not await _menu("生活") or not await tap_exact("家务") or not await tap_exact("一起起床"):return false
	await stage_view()
	if not check(not sim.is_bedtime() and Goal.status(sim)=="later" and sim.bag.dump()==bag,"起床仍放下，原料没动"):return false
	if not await _travel("厨房") or not await _resume_goal() or not await tap_exact(Goal.SOUP):return false
	await _frame("接回草稿")
	if not check(km.screen=="合做" and km.stage==1 and km.draft==Recipes.recipe(Goal.SOUP) \
			and sim.bag.dump()==bag,"生活接回原切配步骤",[km.screen,km.stage]):return false
	if not await tap_exact("沿锅边搅拌") or not await _close_page() or not await _primary("做饭","合做"):return false
	if not check(km.stage==2 and sim.bag.dump()==bag,"主键仍保留进度"):return false
	if not await tap_prefix("舀一勺尝味"):return false
	return check(sim.days.kitchen.entries.size()==1 and _stock()==[0,0,0] and sim.bag.money==balance,"确认只做一锅")

func _low_money()->bool:
	sim.bag.money=3
	var bag:Dictionary=sim.bag.dump()
	if not await _primary("做饭","冰箱"):return false
	await _frame("少一枚")
	if not check(_label_has("买一份牛奶还差 1 枚") and find_prefix("牛奶 ×")==null \
			and find_prefix("托伙伴买奶")==null and find_exact("只看能做的")!=null,"钱不够时只提供可行选项"):return false
	if not await tap_exact("只看能做的") or not await _back("家庭厨房","冰箱"):return false
	if not await tap_exact("做法与配料") or not await tap_exact("配料与采买"):return false
	if not check(find_prefix("牛奶 ×")==null and _label_has("还差 1 枚"),"配料页也不引导无钱出发"):return false
	if not await _back("家庭厨房","料理台") or not await _back("家庭厨房","首页"):return false
	if not await _close_page() or not await _primary("做饭","首页"):return false
	if not check(sim.bag.dump()==bag and km.pending and km.draft==Recipes.recipe(Goal.SOUP),"返回保留配方和余额"):return false
	return _daily("低余额退出","冰箱")

func _send_milk()->bool:
	if not await tap_prefix("托伙伴买奶"):return false
	return await tap_prefix("确认托 Bobo")

func _switch_to(who:String)->bool:
	if not await _menu("编队") or not await tap_exact("领队") or not await tap_exact(who):return false
	return await _close_page()

func _wait_runner()->bool:
	for frame in 4000:
		game.tick(.07)
		sim.update(.07,Vector2.ZERO,true)
		if sim.people[1].tasks.is_empty() and not sim.people[1].moving:break
	await stage_view()
	return check(sim.people[1].tasks.is_empty() and sim.nearby(0,1),"伙伴走回原厨房",locations_snapshot())

func _errand(flags:PackedStringArray)->bool:
	if not await _primary("做饭","冰箱"):return false
	var bag:Dictionary=sim.bag.dump()
	var tasks:=tasks_snapshot()
	if not await tap_prefix("托伙伴买奶"):return false
	await _frame("选择伙伴")
	if not await _back("家庭厨房","冰箱"):return false
	if not check(sim.bag.dump()==bag and tasks_snapshot()==tasks,"取消托人不派单不扣款"):return false
	if not await _send_milk():return false
	if not check(sim.bag.dump()==bag and sim.people[1].tasks.size()==2 and sim.people[1].tasks[0].kind=="购物" \
			and sim.people[1].tasks[1].label=="回厨房" and sim.selected==0 and sim.teams==[FAMILY],"只排买奶和回家"):return false
	for i in [0,2,3,4]:
		if not check(sim.people[i].tasks.is_empty(),"其余伙伴没有新行程"):return false
	if not check(find_prefix("托伙伴买奶")==null and find_prefix("牛奶 ×")==null,"在途禁止再派或重复引导"):return false
	await _frame("在途")
	if not await _close_page():return false
	for i in 80:sim.update(.07,Vector2.ZERO,true)
	await stage_view()
	if "--short" in flags:sim.bag.money=3
	if "--closed" in flags:sim.minutes=20*60.
	if "--full" in flags:sim.bag._boxes[1]["牛奶"]=sim.bag.MAX_AMOUNT
	if "--cancel" in flags:
		if not await _switch_to("Bobo") or not await _menu("待办"):return false
		if not await tap_exact("托买 · 牛奶") or not await tap_exact("删除"):return false
		if not check(sim.people[1].tasks.size()==1 and sim.people[1].tasks[0].label=="回厨房","只删买奶，保留返程"):return false
		if not await _close_page() or not await _switch_to("Nobi") or not await _wait_runner():return false
		return check(sim.bag.dump()==bag and _stock()==[2,0,0],"取消在途购物不付款")
	if "--gift" in flags:
		# 夹具代表另一队已买好牛奶并交给公共包。核查原有购物在结算时的真实规则。
		sim.detach(2)
		if not check(sim.bag.buy(2,"牛奶","麦穗巷") and sim.bag.transfer(2,5,"牛奶"),"另一队先补到公共包"):return false
		if not await _primary("做饭","冰箱"):return false
		if not check(find_prefix("托伙伴买奶")==null and find_prefix("牛奶 ×")==null,"已有奶时不再推荐采购"):return false
		if not await _close_page() or not await _wait_runner():return false
		print("GIFT ",_stock()," balance=",sim.bag.money," Bobo=",sim.bag.quantity(1,"牛奶"))
		return check(sim.bag.quantity(5,"牛奶")==1 and sim.bag.quantity(1,"牛奶")==1 and sim.bag.money==balance-8,"已确认的购物仍独立结算一次")
	if "--short" in flags or "--closed" in flags or "--full" in flags:
		bag=sim.bag.dump()
		if not await _wait_runner():return false
		return check(bag==sim.bag.dump(),"资金、营业或容量变化时不扣款")
	if "--wait" in flags:
		if not await _primary("做饭","冰箱") or not await _wait_runner():return false
		await settle(8)
		return check(find_prefix("请 Bobo 转交")!=null and not find_prefix("请 Bobo 转交").disabled \
			and find_prefix("托伙伴买奶")==null and sim.bag.money==balance-4,"原页等候后可直接转交")
	if not await _switch_to("Bobo") or not await _switch_to("Nobi"):return false
	if not check(sim.selected==0 and sim.teams==[FAMILY] and sim.people[1].tasks.size()==2,"换人不动买奶行程"):return false
	if not await _menu("时光") or not await tap_exact("手动保存"):return false
	var old=sim.days
	if not await tap_exact("读手动存档"):return false
	await stage_view()
	if not check(sim.days!=old and sim.people[1].tasks.size()==2 and sim.bag.dump()==bag,"途中存读不重排不扣钱"):return false
	if not await _menu("生活") or not await tap_exact(Goal.SOUP) or not _fridge():return false
	if not check(find_prefix("托伙伴买奶")==null and find_prefix("牛奶 ×")==null,"重读后仍然禁止重复派出"):return false
	if not await _close_page() or not await _wait_runner():return false
	balance-=4
	if not check(sim.bag.money==balance and _stock()==[2,1,0] and sim.bag.quantity(1,"牛奶")==1,"一次付费，奶在伙伴包内"):return false
	if not await _travel("冰箱") or not await _primary("查看食材","冰箱") or not await _pass_milk():return false
	if not check(find_prefix("托伙伴买奶")==null and find_prefix("牛奶 ×")==null,"交接后不再采购"):return false
	if not await tap_prefix("煮浓汤    ·    先去料理台"):return false
	if not await _arrive("厨房") or not await _primary("做饭","冰箱"):return false
	if not await tap_prefix("煮浓汤    ·    确认用料"):return false
	return check(_stock()==[0,0,0] and sim.bag.money==balance and sim.days.kitchen.entries.size()==1,"原菜谱只做一次")

func _busy_runner()->bool:
	if not await _primary("做饭","冰箱") or not await tap_prefix("托伙伴买奶"):return false
	# 模拟在确认页等待期间出现原有行程。旧按钮不能抢走这只伙伴。
	var spot:Array=sim.Plan.PLACES["沙发"]
	if not check(sim.queue(1,spot[0],Vector2(spot[1],spot[2]),"沙发"),"夹具已有行程"):return false
	var tasks:=tasks_snapshot()
	var bag:Dictionary=sim.bag.dump()
	if not await tap_prefix("确认托 Bobo"):return false
	if not check(tasks_snapshot()==tasks and sim.bag.dump()==bag,"旧按钮不改原行程或余额"):return false
	if not await tap_prefix("托伙伴买奶"):return false
	if not check(find_prefix("确认托 Bobo")==null and find_prefix("确认托 Bibi")!=null,"只列空闲伙伴"):return false
	if not await tap_prefix("确认托 Bibi"):return false
	return check(sim.people[1].tasks.size()==1 and sim.people[1].tasks[0].label=="沙发" \
		and sim.people[2].tasks.size()==2 and sim.bag.dump()==bag,"另一只出发，原任务保留")

func _other_cook(cancel:bool)->bool:
	# 另一队先到店等候。托买确认后才下单，沿原背包入口从该队交到公共包。
	sim.detach(2)
	sim.select(2)
	if not await _menu("出发") or not await tap_exact("店铺") or not await tap_exact("麦穗巷"):return false
	for frame in 4000:
		sim.update(.07,Vector2.ZERO,true)
		if sim.actor().tasks.is_empty() and not sim.actor().moving:break
	await stage_view()
	if not check(ui.local_counter()=="麦穗巷" and sim.bag.money==balance,"乙队已到店，未买奶"):return false
	sim.select(0)
	await stage_view()
	if not await _primary("做饭","冰箱") or not await _send_milk() or not await _close_page():return false
	for frame in 15:sim.update(.07,Vector2.ZERO,true)
	sim.select(2)
	await stage_view()
	if not await _hud(ui.touch.first,"点单") or not await _hud(locate("食材饮品"),"食材饮品"):return false
	var add:Button
	for b:Button in buttons():
		if b.tooltip_text.begins_with("加入购物车  牛奶 "):add=b
	if not await tap(add,"乙队选奶"):return false
	if not check(ui.orders.money()==4 and sim.bag.money==balance,"乙队明示四枚，未付款"):return false
	if not await _hud(ui.orders.checkout,"乙队确认付款"):return false
	for frame in 4000:
		sim.update(.07,Vector2.ZERO,true)
		if sim.people[2].tasks.is_empty():break
	await stage_view()
	if not check(sim.bag.money==balance-4 and sim.bag.quantity(2,"牛奶")==1 and sim.people[1].tasks.size()==2,"乙队付款一次，甲队仍在途"):return false
	if not await _menu("背包"):return false
	if not check(ui.origin==2 and ui.dest==5 and _label_has("牛奶 × 1"),"乙队从随身包交到公共包"):return false
	if not await tap_exact("转交") or not await _close_page():return false
	sim.select(0)
	await stage_view()
	if not await _primary("做饭","冰箱"):return false
	var cook:=find_prefix("煮浓汤    ·    确认用料")
	if not check(sim.bag.quantity(5,"牛奶")==1 and sim.bag.quantity(2,"牛奶")==0 and cook!=null and not cook.disabled,"补齐可做饭"):return false
	var hint:Label
	for label:Label in ui.content.find_children("*","Label",true,false):
		if label.is_visible_in_tree() and "Bobo" in label.text and "到店" in label.text and "待办" in label.text:hint=label
	if not check(hint!=null and "4" in hint.text and "牛奶" in hint.text,"明示本队在途、费用和撤单"):return false
	check(hint.get_line_count()==1 and visible_rect(cook).size.y>=cook.size.y-1.,"提示一行，做饭键完整可见",[hint.get_line_count(),visible_rect(cook)])
	await _frame("补齐仍在途")
	if not await tap(cook,"用乙队买的奶煮汤"):return false
	if not check(_stock()==[0,0,0] and sim.days.kitchen.entries.size()==1 and sim.bag.money==balance-4,"只煮一锅，托买未预扣"):return false
	if not await _close_page():return false
	if cancel:
		if not await _switch_to("Bobo") or not await _menu("待办"):return false
		if not await tap_exact("托买 · 牛奶") or not await tap_exact("删除"):return false
		if not check(sim.people[1].tasks.size()==1 and sim.people[1].tasks[0].label=="回厨房","只撤托买，保留返程"):return false
		if not await _close_page() or not await _switch_to("Nobi"):return false
	if not await _wait_runner():return false
	var expected:=0 if cancel else 1
	print("NC022 cancel=",cancel," price=",balance-sim.bag.money," stock=",_stock()," runner=",sim.bag.quantity(1,"牛奶"))
	if not check(sim.bag.money==balance-4-expected*4 and sim.bag.quantity(1,"牛奶")==expected and _stock()==[0,expected,0],"独立确认的订单各付一次，撤单零扣款"):return false
	if not await _menu("生活") or not await tap_exact(Goal.SOUP):return false
	if km.screen!="冰箱":
		if not await _close_page() or not await _menu("出发") or not await tap_exact("家里") or not await tap_exact("冰箱"):return false
		for frame in 4000:
			sim.update(.07,Vector2.ZERO,true)
			if sim.actor().tasks.is_empty() and not sim.actor().moving:break
		await stage_view()
		if not await _primary("查看食材","冰箱"):return false
	return check(km.screen=="冰箱" and not _label_has("在途") and sim.days.kitchen.entries.size()==1,"已结算或撤销后没有在途提示")

func _scope(flags:PackedStringArray)->bool:
	if not await _primary("做饭","冰箱"):return false
	if "--other" in flags:
		if not await _send_milk():return false
		sim.detach(2)
		sim.select(2)
		if not await _close_page() or not await _menu("生活") or not await tap_exact(Goal.SOUP):return false
		if not check(find_prefix("牛奶 ×1   ·   先去麦穗巷")!=null,"另一队仍可选择自己去买"):return false
		if not await tap_prefix("牛奶 ×1   ·   先去麦穗巷"):return false
		if not check(sim.people[1].tasks.size()==2 and sim.people[2].tasks.size()==1 and sim.bag.money==balance,"两队各自出发，原任务无覆盖"):return false
		for frame in 4000:
			sim.update(.07,Vector2.ZERO,true)
			if sim.people[2].tasks.is_empty():break
		await stage_view()
		if not check(ui.local_counter()=="麦穗巷" and sim.selected==2,"另一队抵达店铺"):return false
		if not await _hud(ui.touch.first,"点单") or not await _hud(locate("食材饮品"),"食材饮品"):return false
		var add:Button
		for b:Button in buttons():
			if b.tooltip_text.begins_with("加入购物车  牛奶 "):add=b
		if not await tap(add,"另一队选奶") or not await _hud(ui.orders.checkout,"另一队确认付款"):return false
		for frame in 4000:
			sim.update(.07,Vector2.ZERO,true)
			if sim.people[2].tasks.is_empty() and sim.people[1].tasks.is_empty():break
		await stage_view()
		return check(sim.bag.quantity(2,"牛奶")==1 and sim.bag.quantity(1,"牛奶")==1 \
			and sim.bag.money==balance-8,"两次主动确认，各付一次")
	if "--recipe" in flags:
		if not await _send_milk():return false
		km.draft=Recipes.recipe("南瓜汤")
		ui.rebuild()
		await settle()
		return check(find_prefix("牛奶 ×1   ·   先去麦穗巷")!=null and find_prefix("托伙伴买奶")==null,"其他菜谱保留自购")
	var shop:int=sim.AREAS.find("麦穗巷")
	var spot:Array=sim.Plan.PLACES["沙发"]
	if not check(sim.queue(1,spot[0],Vector2(spot[1],spot[2]),"沙发") \
			and sim.queue(1,shop,sim.Plan.Shops.checkout(shop),"购物 · 牛奶","购物","牛奶",1.1),"夹具普通购物排在沙发之后"):return false
	ui.rebuild()
	await settle()
	if not check(find_prefix("牛奶 ×1   ·   先去麦穗巷")!=null,"普通购物不隐藏自购"):return false
	var jobs:=tasks_snapshot()
	if not await tap_prefix("牛奶 ×1   ·   先去麦穗巷"):return false
	return check(tasks_snapshot()==jobs and sim.bag.money==balance and _label_has("还有待办"),"原行程保护仍生效")

func _interrupt()->bool:
	if not await _primary("做饭","冰箱") or not await tap_prefix("托伙伴买奶"):return false
	var bag:Dictionary=sim.bag.dump()
	for notice in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		var confirm:=find_prefix("确认托 Bobo")
		if not await scroll_to(confirm,"确认托人"):return false
		var point:=visible_rect(confirm).get_center()
		send_pointer(point,true,3)
		await settle()
		if not check(confirm.is_pressed(),"失焦前按住确认键"):return false
		root.propagate_notification(notice)
		send_pointer(point,false,3)
		await settle()
		if not check(sim.people[1].tasks.is_empty() and sim.bag.dump()==bag,"失焦后的旧松手不派单"):return false
	var old:=find_prefix("确认托 Bobo")
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if not check(is_instance_valid(old) and not old.is_inside_tree(),"旧抽屉同帧移出界面"):return false
	old.pressed.emit()
	await settle()
	if not await tap_prefix("托伙伴买奶"):return false
	if not check(sim.people[1].tasks.is_empty() and sim.bag.dump()==bag,"旧抽屉不能派单"):return false
	var confirm:=find_prefix("确认托 Bobo")
	if not await scroll_to(confirm,"确认托人"):return false
	var point:=visible_rect(confirm).get_center()
	send_pointer(point,true,3)
	await settle()
	send_pointer(point,false,3)
	if is_instance_valid(confirm):confirm.pressed.emit()
	await settle()
	if not check(sim.people[1].tasks.size()==2 and sim.bag.dump()==bag,"恢复后首按及同帧重按只派一次"):return false
	if not await _close_page() or not await _wait_runner():return false
	return check(sim.bag.quantity(1,"牛奶")==1 and sim.bag.money==balance-4,"同一笔只付一次")

func run()->void:
	var flags:=OS.get_cmdline_user_args()
	slot=2 if "--low" in flags or "--errand" in flags else 0
	if not touch or Array(DirAccess.get_files_at("user://")).any(func(f):return f.ends_with(".cfg")):
		quit(2)
		return
	var ok:=await _boot()
	if ok:
		if "--cook" in flags:ok=await _other_cook("--cancel" in flags)
		elif "--scope" in flags:ok=await _scope(flags)
		elif "--interrupt" in flags:ok=await _interrupt()
		elif "--busy" in flags:ok=await _busy_runner()
		elif "--errand" in flags:ok=await _errand(flags)
		elif slot==2:ok=await _low_money()
		else:ok=await _refusals()
	check(ok and not game.eve.active and sim.days.tale.key=="daily" and sim.story_log.is_empty() \
		and not FileAccess.file_exists(game.title.story_path),"完成日常路径，无圣诞进度")
	await end_home()
	print("NYE_MEAL ",checks," checks, ",failed," failures, ",returns," returns, ",taps," taps, ",swipes," swipes, ",snapshots," frames")
	quit(int(failed>0))
