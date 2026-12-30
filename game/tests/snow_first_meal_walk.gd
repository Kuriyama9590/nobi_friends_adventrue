extends "res://tests/family_touch_driver.gd"
## -- --free-life --isolated --touch-preview。沿用父类的隔离校验和根视口手势。
## --free-life 跳过的封面在这里补开。夹具只分隔档位、准备登记时的库存。
## 不直调菜单、寻路、交易、制作或存读档接口。只推进玩家已经点出的行程。
const Goal=preload("res://snow_street/breakfast.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const CASES:=["齐料","伙伴持奶","确实缺奶"]
const FAMILY:=[0,1,2,3,4]
const SHARED:="Nobi、Bobo、Bibi、Banban、Yesbi 分着吃了胡萝卜浓汤。"
var km
var slot:=0
var walks:=0
var reloads:=0
var completed:=0
var balance:=0
var snapshots:=0

func _frame(tag:String)->void:
	if not rendered:return
	await shot(CASES[slot]+"-"+tag)
	snapshots+=1

func _daily(tag:String,step:String)->bool:
	var focus:Dictionary=Focus.read(ui).focus
	var days=sim.days
	print("STATE ",CASES[slot]," ",tag," focus=",focus," page=",ui.page," near=",game.near_name,
		" primary=",ui.touch.first.text," money=",sim.bag.money," dishes=",sim.dirty_dishes)
	var safe:bool=days.daily_home() and days.tale.key=="daily" and not game.tale.guiding() \
		and not game.eve.active and days.eve.count()==0 and sim.story_log.is_empty() \
		and not days.night.ending and not sim.meeting and sim.story==0. and not game.yard.active
	if not check(safe,tag+" 没误入节日、第五幕或玩雪"):return false
	if not check(sim.selected==0 and sim.teams==[FAMILY],tag+" 五只仍同队",sim.teams):return false
	if step=="":
		return check(sim.done.get(Goal.KEY)=="done" and not focus.has("step"),tag+" 已结束首餐")
	return check(Goal.status(sim)=="active" and focus.place=="厨房" and focus.get("step")==step \
		and "浓汤" in focus.line,tag+" 仍指向浓汤 "+step,focus)

func _hud(button:Button,tag:String)->bool:
	if not check(is_instance_valid(button) and not button.disabled,tag+" 可用"):return false
	print("HUD ",tag," ",button.text," @",point_of(button))
	if button==ui.invite_button or button==ui.fold_goal:
		# 按压跨过完整逻辑帧，能检出刷新 HUD 时先隐藏再显示导致的丢触。
		var point:=point_of(button)
		if not check(button.is_visible_in_tree() and root.get_visible_rect().has_point(point),tag+" 落点可见"):return false
		send_pointer(point,true)
		await settle(1)
		var held:=button.is_pressed()
		game._process(.04)
		var kept:=button.is_pressed()
		send_pointer(point,false)
		await settle(4)
		if not check(held and kept,tag+" 跨帧保持按压",[held,kept,ui.page]):return false
	elif not await click_control(button,tag):return false
	taps+=1
	return true

func _boot()->bool:
	game=Life.instantiate()
	game.user_save="user://first_meal_%d.cfg"%slot
	if not check(change_scene_to_node(game)==OK,"进入生活场景"):return false
	await scene_changed
	game.set_process(false)
	game.music.enabled=false
	game.chatter.enabled=false
	game.eve.audio=false
	sim=game.sim
	ui=game.ui
	km=ui.kitchen_menu
	ui.motion_off=true
	if not rendered:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(1280,800)
	if not check(ui.phone and touch,"使用正式手机界面"):return false
	print("FIXTURE ",CASES[slot]," --free-life 补开正式封面，独立空档 ",game.user_save)
	game.title.open(game)
	await settle(5)
	if not await _hud(game.title.panel.daily_tab,"日常小家"):return false
	if not check(game.title.daily and not game.title.panel.resume.visible,"没有可续读的旧档"):return false
	if not await _hud(game.title.panel.start,"开始"):return false
	if not check(game.welcome.active and not game.welcome.panel.opt.button_pressed,"新档出现离线登记卡"):return false
	game.stats.endpoint=""
	balance=sim.bag.money
	if not check(_stock()==[2,1,0] and sim.bag.quantity(6,"牛奶")==1 and sim.bag.quantity(6,"胡萝卜")==2 \
		and sim.days.kitchen.entries.is_empty() and sim.dirty_dishes==0 and sim.days.savings.plates.is_empty(),
		"未改动的新档只有一锅原料，尚未开锅领奖",_stock()):return false
	if slot==1 and not check(sim.bag.transfer(6,1,"牛奶"),"夹具只把奶放入 Bobo 包"):return false
	if slot==2 and not check(sim.bag.eat(6,"牛奶"),"夹具去掉唯一一份奶"):return false
	for i in 80:game._process(.05)
	if not check(game.welcome.active and not ui.invite_button.is_visible_in_tree(),"登记四秒不提前显示目标"):return false
	if not await _hud(game.welcome.panel.enter,"登记进屋"):return false
	for i in 6:game._process(.04)
	await stage_view()
	if not check(not game.welcome.active and not game.stats.allowed and not game.stats.ask \
		and game.autosave.active and game.user_save==game.title.daily_path,"离线登记完成并绑定日常档"):return false
	if not _daily("新档","冰箱"):return false
	if not check(game.near_name=="厨房" and ui.touch.first.text=="做饭" and ui.fold_goal.is_visible_in_tree() \
		and "浓汤" in ui.invite_button.text,"开局主键与可收起目标正确"):return false
	await _frame("01登记后")
	if slot==1:
		if not await _hud(ui.fold_goal,"收起首餐"):return false
		if not check(Goal.status(sim)=="folded" and not ui.invite_button.is_visible_in_tree() \
			and not ui.fold_goal.is_visible_in_tree() and ui.page=="","收起不穿透，仍记住原目标"):return false
		if not await _menu("生活") or not await tap_exact("展开提醒"):return false
		if not _daily("恢复提醒","冰箱"):return false
	else:
		if not await _hud(ui.invite_button,"点开首餐"):return false
	if not check(ui.page=="生活" and first_action()==find_exact(Goal.SOUP) and first_action()!=null,"今天首行是浓汤",
		[ui.page,ui.daily.life_tab,buttons().map(func(b):return b.text)]):return false
	if not await tap_exact(Goal.SOUP):return false
	if not _fridge():return false
	return await _close_page()

func _stock()->Array:
	var count:=[0,0,0]
	for box in 8:
		count[0]+=sim.bag.quantity(box,"胡萝卜")
		count[1]+=sim.bag.quantity(box,"牛奶")
		count[2]+=sim.bag.quantity(box,Goal.SOUP)
	return count

func _label_has(words:String)->bool:
	for label:Label in ui.content.find_children("*","Label",true,false):
		if label.is_visible_in_tree() and words in label.text:return true
	return false

func _fridge()->bool:
	return check(ui.page=="家庭厨房" and km.screen=="冰箱" and km.draft==Recipes.recipe(Goal.SOUP) \
		and _label_has(Goal.SOUP) and _label_has("胡萝卜 2/2"),"同一配方与实际库存",[ui.page,km.screen])

func _close_page()->bool:
	if not await _hud(ui.panel.find_child("Close",true,false),"收起 "+ui.page):return false
	await stage_view()
	return check(ui.page=="" and not ui.panel.visible and not ui.expanded and not ui.drawer.guard.closing,
		"收起后回到场景，下一触不重试")

func _menu(page:String)->bool:
	if not await _hud(ui.compact,"菜单"):return false
	if not check(ui.expanded and ui.drawer.drawer.visible,"首触打开抽屉"):return false
	if not await _hud(ui.tools[ui.PAGES.find(page)],page):return false
	return check(ui.page==page and not ui.expanded,"打开 "+page,ui.page)

func _primary(words:String,screen:String)->bool:
	if not check(ui.touch.first.text==words,"本地主键 "+words,ui.touch.first.text):return false
	if not await _hud(ui.touch.first,words):return false
	return check(ui.page=="家庭厨房" and km.screen==screen and not game.eve.active,
		"首触进入 "+screen,[ui.page,km.screen])

func _arrive(place:String,shop:=false)->bool:
	if not check(ui.page=="" and sim.people.all(func(p):return not p.tasks.is_empty()),
		"点选后五只都有行程 "+place,tasks_snapshot()):return false
	var moved:={}
	for frame in 4000:
		game.tick(.07)
		sim.update(.07,Vector2.ZERO,true)
		for i in 5:
			if sim.people[i].moving:moved[i]=true
		if sim.people.all(func(p):return p.tasks.is_empty() and not p.moving):break
	await stage_view()
	var zone:int=sim.AREAS.find(place) if shop else sim.Plan.PLACES[place][0]
	var actual:String=ui.local_counter() if shop else game.near_name
	print("TRAVEL ",place," moved=",moved.keys()," at=",actual," zone=",zone," positions=",locations_snapshot())
	walks+=1
	return check(moved.size()==5 and actual==place and sim.teams==[FAMILY] and sim.people.all(
		func(p):return p.zone==zone and p.tasks.is_empty() and not p.moving),"全队抵达 "+place,actual)

func _travel(place:String,shop:=false)->bool:
	if not await _menu("出发"):return false
	if not await tap_exact("店铺" if shop else "家里"):return false
	if not await tap_exact(place):return false
	return await _arrive(place,shop)

func _pass_milk()->bool:
	var bag:Dictionary=sim.bag.dump()
	if not check(_stock()==[2,1,0] and sim.bag.quantity(1,"牛奶")==1 and _label_has("牛奶 0/1") \
		and "Bobo" in Focus.read(ui).focus.detail and find_prefix("牛奶 ×")==null,"同伴持奶先交接，不引导购买"):return false
	if not await tap_prefix("请 Bobo 转交"):return false
	if not check(km.drawer=="交接" and sim.bag.dump()==bag,"预览不转交"):return false
	await _frame("03交接")
	if not await tap_exact("取消交接"):return false
	if not check(km.drawer=="" and sim.bag.dump()==bag and find_prefix("确认转交")==null,"拒绝后整包与余额不变"):return false
	if not await _close_page() or not await _primary("查看食材","冰箱"):return false
	if not check(sim.bag.dump()==bag,"退出再进也不转交"):return false
	if not await tap_prefix("请 Bobo 转交") or not await tap_prefix("确认转交"):return false
	return check(sim.bag.quantity(1,"牛奶")==0 and sim.bag.quantity(5,"牛奶")==1 and _stock()==[2,1,0] \
		and sim.bag.money==balance,"明确确认后才把一份奶交给公共包")

func _order(shop:String,item:String,amount:int,price:int)->bool:
	if not check(ui.local_counter()==shop and ui.touch.first.text=="点单","店内主键点单",ui.touch.first.text):return false
	if not await _hud(ui.touch.first,"点单"):return false
	if not check(ui.page=="采买" and ui.shop==shop,"在正确店铺买料"):return false
	if shop=="麦穗巷" and not await _hud(locate("食材饮品"),"食材饮品"):return false
	for n in amount:
		var plus:Button
		for b:Button in buttons():
			if b.tooltip_text.begins_with("加入购物车  "+item+" "):plus=b
		if not await tap(plus,"加一份"+item):return false
	if not check(ui.orders.cart=={item:amount} and ui.orders.money()==price and sim.bag.money==balance,
		"加购物车尚未扣款",ui.orders.cart):return false
	if slot==2:
		if not await _hud(ui.orders.total,"查看已选"):return false
		if not check(ui.orders.group=="已选","查看本单"):return false
		if not await _hud(ui.daily.back,"返回原分类"):return false
		if not check(ui.page=="采买" and ui.orders.group=="食材饮品" and ui.orders.cart=={item:amount} \
			and sim.bag.money==balance,"返回原分类保留订单，不提前扣款"):return false
	await _frame("03采买"+item)
	if not await _hud(ui.orders.checkout,"确认下单"):return false
	for frame in 4000:
		sim.update(.07,Vector2.ZERO,true)
		if sim.people.all(func(p):return p.tasks.is_empty() and not p.moving):break
	await stage_view()
	balance-=price
	return check(ui.page=="" and sim.bag.money==balance and sim.bag.quantity(0,item)==amount,
		"只付一单，原料进主厨随身包",[sim.bag.money,sim.bag.quantity(0,item)])

func _missing()->bool:
	if not check(_stock()==[2,0,0] and _label_has("牛奶 0/1") and find_prefix("请 ")==null \
		and "牛奶 ×1" in Focus.read(ui).focus.detail,"全家确实缺一份奶"):return false
	var route:=find_prefix("牛奶 ×1   ·   先去麦穗巷")
	if not check(route!=null and "到店选购 4 枚/份" in route.text,"出发前看清单价、到店再选购"):return false
	if not await tap(route,"先去麦穗巷"):return false
	if not check(sim.bag.money==balance and _stock()==[2,0,0],"带路时不扣钱、不隔空补奶"):return false
	if not await _arrive("麦穗巷",true) or not _daily("到店","冰箱"):return false
	if not check(sim.bag.money==balance and _stock()==[2,0,0],"进店还要本人选购"):return false
	if not await _order("麦穗巷","牛奶",1,4):return false
	if not _daily("买好奶","冰箱") or not await _travel("冰箱"):return false
	if not await _primary("查看食材","冰箱"):return false
	return _fridge() and _daily("采买回来","冰箱")

func _cook()->bool:
	if not check(_stock()==[2,1,0] and _label_has("牛奶 1/1") and find_prefix("牛奶 ×")==null,
		"材料齐全不重复采买",_stock()):return false
	var bag:Dictionary=sim.bag.dump()
	if not await tap_prefix("煮浓汤    ·    先去料理台"):return false
	if not await _arrive("厨房") or not _daily("到灶台","冰箱"):return false
	if not await _primary("做饭","冰箱") or not _fridge():return false
	if slot==1:
		for word in ["做法与配料","一起动手","切好配菜","沿锅边搅拌"]:
			if not await tap_exact(word):return false
		if not check(km.stage==2 and km.screen=="合做","已切配和搅拌"):return false
		if not await _close_page() or not await _primary("做饭","合做"):return false
		if not check(km.stage==2 and km.draft==Recipes.recipe(Goal.SOUP),"重进保持进度"):return false
		await _frame("04舀汤")
	if not check(sim.bag.dump()==bag and sim.days.kitchen.entries.is_empty(),"导航、切配与中退都不扣料"):return false
	if not await tap_prefix("舀一勺尝味" if slot==1 else "煮浓汤    ·    确认用料"):return false
	var book=sim.days.kitchen
	if not check(km.screen=="出锅" and km.selected==0 and book.entries.size()==1 and book.left(0)==1 \
		and book.entries[0].plan==Recipes.recipe(Goal.SOUP) and _stock()==[0,0,0] and sim.bag.money==balance \
		and sim.days.savings.plates.is_empty() and find_exact("一起吃")!=null,"只扣一锅，未分餐不领奖",_stock()):return false
	await _frame("05出锅")
	return _daily("出锅","出锅")

func _serve()->bool:
	if slot==2:
		if not await tap_prefix("展开  上桌") or not await tap_exact("上餐桌"):return false
		if not check(sim.days.kitchen.left(0)==0 and _stock()==[0,0,1] and sim.bag.quantity(7,Goal.SOUP)==1 \
			and sim.dirty_dishes==0 and sim.bag.money==balance and find_exact("一起吃")==null,"同一份移上桌，灶台不能再吃"):return false
		if not await _close_page() or not await _travel("餐桌"):return false
		if not _daily("上桌","餐桌") or not await _primary("用餐","餐桌"):return false
	else:
		if not await _close_page() or not await _primary("做饭","出锅"):return false
		if not check(km.selected==0 and sim.days.kitchen.left(0)==1,"重进仍是刚出锅的一份"):return false
	if not await tap_exact("一起吃"):return false
	balance+=2
	if not check(_label_has(SHARED) and _label_has("+2 枚") and find_prefix("一起吃")==null,"回执列五人和首次两枚，无重复分餐键",km.message):return false
	await _frame("06分餐")
	return _settled(1) and _daily("分餐后","")

func _settled(count:int)->bool:
	var book=sim.days.kitchen
	var lines:Array=sim.days.diary.pages.get(Diary.day(sim),{}).get("lines",[])
	return check(book.entries.size()==count and book.packs.is_empty() and book.entries.all(
		func(e):return e.used==1 and e.plan==Recipes.recipe(Goal.SOUP)) and _stock()==[0,0,0] \
		and sim.dirty_dishes==5*count and sim.bag.money==balance and sim.days.savings.plates==[Goal.SOUP] \
		and lines.any(func(line):return line.kind=="厨房" and line.who==FAMILY and line.detail==SHARED),
		"逐锅对账，五人分同一份，奖励仅一次",[count,sim.dirty_dishes,sim.bag.money,sim.days.savings.plates,lines])

func _reload()->bool:
	if not await _close_page() or not await _menu("时光"):return false
	var old=sim.days
	var original:Dictionary=sim.days.kitchen.save().duplicate(true)
	if not await tap_exact("手动保存"):return false
	if not check(FileAccess.file_exists(game.user_save) and not FileAccess.file_exists(game.title.story_path),
		"只写对应日常手动档",game.user_save):return false
	if not await tap_exact("读手动存档"):return false
	await stage_view()
	if not check(ui.page=="" and sim.days!=old and game.autosave.loaded==game.user_save \
		and sim.days.kitchen.save()==original,"触屏重读产生新账本，逐项一致",game.autosave.loaded):return false
	reloads+=1
	if not _settled(1) or not _daily("重读",""):return false
	await _frame("07重读")
	if slot!=2 and not await _travel("餐桌"):return false
	if not await _primary("用餐","餐桌"):return false
	return check(find_prefix("一起吃")==null and find_prefix("我来吃")==null,"重读后空桌不能再分") and _settled(1)

func _second_pot()->bool:
	# 再买同样的材料并做第二锅，抓出只在重新烹饪时复发的首尝奖励。
	if not await _close_page() or not await _travel("田野集",true):return false
	if not await _order("田野集","胡萝卜",2,6):return false
	if not await _travel("麦穗巷",true) or not await _order("麦穗巷","牛奶",1,4):return false
	if not await _travel("冰箱") or not await _primary("查看食材","冰箱"):return false
	if not _fridge() or not await tap_prefix("煮浓汤    ·    先去料理台"):return false
	if not await _arrive("厨房") or not await _primary("做饭","冰箱"):return false
	if not await tap_prefix("煮浓汤    ·    确认用料"):return false
	if not check(km.selected==1 and sim.days.kitchen.left(0)==0 and sim.days.kitchen.left(1)==1,"第二锅与第一锅分开记"):return false
	if not await tap_exact("一起吃"):return false
	return check(_label_has(SHARED) and not _label_has("+2 枚"),"复做不再提示首次奖励") and _settled(2)

func _case()->bool:
	if not await _boot():return false
	if not await _travel("冰箱") or not _daily("走到大冰箱","冰箱"):return false
	if not await _primary("查看食材","冰箱") or not _fridge():return false
	await _frame("02冰箱")
	if slot==0:
		if not await tap_exact("只看能做的"):return false
		if not check(find_exact(Goal.SOUP)!=null and find_exact("煎蛋")==null,"只列材料足够的食谱"):return false
		if not await _hud(ui.daily.back,"返回冰箱") or not _fridge():return false
	if slot==1 and not await _pass_milk():return false
	if slot==2 and not await _missing():return false
	if not await _cook() or not await _serve() or not await _reload():return false
	if slot==0 and not await _second_pot():return false
	return true

func run()->void:
	if not touch or Array(DirAccess.get_files_at("user://")).any(func(f):return f.ends_with(".cfg")):
		printerr("FIRST_MEAL_ABORT 需要 --touch-preview 和全新隔离目录")
		quit(2)
		return
	for index in CASES.size():
		slot=index
		var prior:=checks
		var ok:=await _case()
		if check(ok,"完成 "+CASES[slot]):completed+=1
		print("CASE ",CASES[slot]," ok=",ok," checks=",checks-prior)
		var player:String=game.stats.PLAYER
		await end_home()
		# 仅归档本轮空目录中新生成的离线登记卡，让下一份独立档也能真正登记。
		if FileAccess.file_exists(player):
			var target:="user://first_meal_%d_player.cfg"%slot
			if not check(DirAccess.rename_absolute(player,target)==OK,"分隔本轮离线登记"):break
	check(completed==3 and reloads==3 and swipes>0,"三档完整走完且有真实滑动",[completed,reloads,swipes])
	print("FIRST_MEAL_WALK ",checks," checks, ",failed," failures, ",completed," cases, ",walks," walks, ",
		reloads," reloads, ",taps," taps, ",swipes," swipes, ",snapshots," frames")
	quit(int(failed>0))
