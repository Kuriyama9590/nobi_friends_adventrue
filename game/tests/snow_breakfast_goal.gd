extends "res://tests/snow_daily_start.gd"
## 空白日常档走正式封面和登记卡，按钮使用根视口输入。模拟行走只推进既有队列。
const Goal=preload("res://snow_street/breakfast.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Focus=preload("res://snow_street/daily_focus.gd")
const SAVE:="user://first_soup.cfg"
var ui
var sim
var k

func run()->void:
	if not cfg_files().is_empty():
		printerr("只在新的隔离目录运行。")
		quit(2)
		return
	if headless:root.size=Vector2i(1920,1080)
	var g=await boot()
	ui=g.ui
	sim=g.sim
	k=ui.kitchen_menu
	g.stats.endpoint=""
	await click_button(g.title.panel.daily_tab,"touch")
	await click_button(g.title.panel.start,"touch")
	if verify(g.welcome.active,"首次进入登记卡"):
		g.welcome.panel.opt.button_pressed=false
		g.welcome.panel.edit.text="一锅汤"
		# 在登记停留超过旧提示的时长。手动走真实帧防止只改计时器。
		for i in 100:g._process(.05)
		verify(g.welcome.active and not ui.invite_button.is_visible_in_tree(),"登记期间不误开目标")
		await click_button(g.welcome.panel.enter,"touch")
		verify(not g.welcome.active and not g.stats.allowed,"触屏提交离线登记")
		await _follow()
	await close()
	print("BREAKFAST_GOAL ",checks," checks, ",errors," failures, ",photos," frames")
	quit(int(errors>0))

func _render()->void:
	game_ref._update_view(.04)
	ui.render()
	await settle(3)

func _clear()->void:
	if ui.page!="":ui.show_page("")
	await _render()

func _tap(text:String,exact:=false)->bool:
	var b:=menu_button(text,exact)
	if not verify(b!=null,"存在操作 "+text+" 当前"+ui.page+" / "+k.screen):
		var words:=[]
		for x in ui.content.find_children("*","Button",true,false):
			if x.is_visible_in_tree() and not x.is_queued_for_deletion():words.append(x.text)
		print("VISIBLE ",words)
		return false
	var scroll:ScrollContainer=ui.content.get_parent()
	await settle(2)
	scroll.ensure_control_visible(b)
	await settle(3)
	var point:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	if not verify(Rect2(Vector2.ZERO,scroll.size).has_point(scroll.get_global_transform_with_canvas().affine_inverse()*point),"滚入可触摸区 "+text):return false
	return await click_button(b,"touch")

func _visible()->bool:
	return ui.invite_button.is_visible_in_tree() and ui.fold_goal.is_visible_in_tree()

func _walk(destination:String)->bool:
	if not verify(sim.visit(destination),"可出发 "+destination):return false
	return await _arrive(destination)

func _arrive(destination:String)->bool:
	for i in 4000:
		sim.update(.07,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty() and not a.moving):
			await _render()
			return verify(game_ref.near_name==destination,"自动寻路实际到达 "+destination+" 得到 "+game_ref.near_name)
	verify(false,"行走超时 "+destination)
	return false

func _follow()->void:
	await _render()
	verify(Goal.status(sim)=="active" and _visible(),"时长不影响新手入口")
	if not _visible():return
	var first:Rect2=ui.invite_button.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,ui.invite_button.size)
	var fold:Rect2=ui.fold_goal.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,ui.fold_goal.size)
	var menu:Rect2=ui.compact.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,ui.compact.size)
	var viewport:=root.get_visible_rect()
	print("GOAL ",viewport," ",first," ",fold," ",menu)
	verify(viewport.encloses(first) and viewport.encloses(fold),"入口与收起都在可视区域")
	verify(not first.intersects(fold) and not menu.intersects(first),"不挡收起和菜单")
	if ui.phone:
		verify(minf(first.size.y,fold.size.y)>=72.,"触控高度足够")
		verify(first.position.x>=ui.touch.pad-1. and fold.end.x<=viewport.end.x-ui.touch.pad+1. and first.position.y>=ui.touch.safe_top,"避开横屏安全区")
	await shot("01_start")
	await click_button(ui.fold_goal,"touch")
	await _render()
	verify(Goal.status(sim)=="folded" and not _visible() and ui.page=="","点收起不穿透")
	verify(sim.save_at(SAVE),"保存折叠选择")
	Goal.set_goal(sim,"later")
	if not verify(sim.read_at(SAVE) and Goal.status(sim)=="folded","重读仍收起"):return
	await _render()
	verify(not _visible() and Focus.read(ui).focus.has("step"),"收起仍能从生活页找到")
	ui.show_page("生活")
	if not await _tap("展开提醒"):return
	if not verify(Goal.status(sim)=="active","重新展开"):return
	ui.render()
	verify(not ui.notice_label.visible or ui.notice_label.text!=ui.FOLDED_GOAL,"展开后没有旧的收起提示")
	await shot("02_life")
	if not await _tap("先做别的"):return
	verify(Goal.status(sim)=="later" and not Focus.read(ui).focus.has("step"),"主动放下才让出推荐")
	verify(menu_button("接着做浓汤")!=null,"生活页可以恢复")
	if not await _tap("接着做浓汤"):return
	await _clear()
	sim.minutes=770.
	if not await _walk("沙发"):return
	verify(Goal.status(sim)=="active" and Focus.read(ui).focus.has("step"),"跨中午和换房不丢选择")
	if not await _walk("冰箱"):return
	verify(Goal.focus(sim).step=="冰箱" and "雪人" not in Focus.read(ui).focus.line,"走到冰箱仍是浓汤")
	# 等短提示结束。这里不改变早餐本身的任何计时。
	sim.flash_until=0.
	await _render()
	if not verify(_visible(),"冰箱附近能点开目标"):return
	await click_button(ui.invite_button,"touch")
	if not verify(ui.page=="生活" and not _visible(),"点目标只开生活页"):return
	if not await _tap(Goal.SOUP,true):return
	if not verify(ui.page=="家庭厨房" and k.screen=="冰箱","从目标到库存"):return
	await shot("03_fridge")
	var purse:int=sim.bag.money
	verify(sim.bag.transfer(6,1,"牛奶"),"同伴拿到鲜奶")
	ui.rebuild()
	verify("Bobo" in Goal.focus(sim).detail and menu_button("请 Bobo 转交牛奶 ×1",false)!=null \
		and menu_button("到店选购",false)==null,"同伴有奶就先交接，不推去店里")
	if not await _tap("请 Bobo 转交"):return
	if not await _tap("取消交接"):return
	verify(sim.bag.quantity(1,"牛奶")==1,"取消没有转走牛奶")
	verify(sim.bag.eat(1,"牛奶"),"家中确实缺奶")
	ui.rebuild()
	verify("牛奶 ×1" in Goal.focus(sim).detail and menu_button("牛奶 ×1   ·   先去",false)!=null,"真缺才提示购入")
	await shot("04_missing")
	if not await _tap("牛奶 ×1   ·   先去麦穗巷"):return
	verify(sim.bag.money==purse and sim.bag.kitchen_stock(0,"牛奶")==0,"点选店铺只安排出发")
	for i in 4000:
		sim.update(.07,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	await _render()
	if not verify(ui.local_counter()=="麦穗巷","实走到有奶的店铺"):return
	verify(Goal.status(sim)=="active","换区后仍记着材料")
	ui.purchase("牛奶","麦穗巷")
	for i in 4000:
		sim.update(.07,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	verify(sim.bag.money==purse-4 and sim.bag.quantity(0,"牛奶")==1,"营业中只买一次")
	await _clear()
	if not await _walk("冰箱"):return
	if ui.phone:await click_button(ui.touch.first,"touch")
	else:await press_key(KEY_F)
	if not verify(ui.page=="家庭厨房" and k.screen=="冰箱" and k.draft==Recipes.recipe(Goal.SOUP),"补货后就地打开同一配方"):return
	if not await _tap("煮浓汤"):return
	verify(sim.days.kitchen.entries.is_empty() and ui.page=="","远离灶台不能扣料")
	if not await _arrive("厨房"):return
	if ui.phone:await click_button(ui.touch.first,"touch")
	else:await press_key(KEY_F)
	if not await _tap("煮浓汤"):return
	if not verify(sim.days.kitchen.entries.size()==1 and Goal.focus(sim).step=="出锅","一锅成品进入分食阶段"):return
	await shot("05_pot")
	await _clear()
	k.open_fridge(ui)
	await settle(2)
	verify(menu_button("到店选购",false)==null and menu_button("一起吃",false)!=null,"有成品不再要求买奶")
	if not await _tap("一起吃"):return
	verify(sim.days.kitchen.left(0)==0 and sim.dirty_dishes==5 and sim.bag.money==purse-2,"分给实际五位伙伴，首次奖两枚")
	verify(Goal.status(sim)=="" and sim.done.get(Goal.KEY)=="done","分餐后目标结束")
	await shot("06_shared")
	await _clear()
	verify(not _visible() and not Focus.read(ui).focus.has("step"),"吃过不再提示做第一锅")
	verify(sim.save_at(SAVE) and sim.read_at(SAVE) and Goal.status(sim)=="","重读不再要求分第二次")
	sim.done.erase(Goal.KEY)
	await _render()
	verify(Goal.status(sim)=="" and not _visible() and not sim.done.has(Goal.KEY),"旧档无标记不补造")
