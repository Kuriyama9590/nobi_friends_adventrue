extends "res://tests/family_touch_driver.gd"
## 回退只处理最上层。用根视口按菜单，发系统返回通知，不调用私有返回方法。
const Shops=preload("res://snow_street/shop_plan.gd")
var returns:=0

func go_back(page:String,leaf:="")->bool:
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settle(5)
	returns+=1
	var current:String=ui.page
	var state:=""
	match current:
		"家庭厨房":state=ui.kitchen_menu.screen
		"家庭游戏":state=ui.games_menu.puzzles.mode
		"采买":state=ui.orders.group
		"生活":state=ui.daily.life_tab
		"小家的日常":state=ui.daily.home_tab
	print("BACK ",returns," page=",current," leaf=",state," tray=",ui.expanded)
	return check(not game.closing and current==page and (leaf=="" or state==leaf),"只退一级 "+page+" "+leaf,[current,state,ui.expanded])

func open_page(prefix:String)->bool:
	if not await click_control(ui.compact,"菜单"):return false
	return await button_at(prefix)

func _clock()->bool:
	if not await open_page("存档与设置"):return false
	if not check(ui.expanded and ui.drawer.options.is_visible_in_tree(),"先看设置"):return false
	var hold:Vector2=point_of(ui.pause_button)
	send_pointer(hold,true,4)
	await settle(2)
	if not check(ui.pause_button.button_pressed,"已按住暂停键"):return false
	var speed:float=sim.pace
	if not await go_back(""):return false
	send_pointer(hold,false,4)
	await settle(3)
	check(sim.pace==speed and ui.expanded and not ui.drawer.options.visible,"跨层松手不暂停也不进旁页")
	if not await button_at("存档与设置") or not await button_at("暂停"):return false
	check(sim.pace==0.,"返回后首触可暂停")
	ui.render()
	await settle(2)
	if not await click_control(ui.pause_button,"继续"):return false
	check(sim.pace==speed,"暂停后继续")
	if not await go_back("") or not await go_back(""):return false
	return check(not ui.expanded and ui.compact.is_visible_in_tree(),"菜单退到探索")

func _kitchen()->bool:
	var bag:Dictionary=sim.bag.dump()
	if not await open_page("生活") or not await tap_exact("餐桌") or not await tap_exact("家庭厨房"):return false
	if not await tap_prefix("看看做法") or not await tap_exact("配料与采买"):return false
	var draft:Dictionary=ui.kitchen_menu.draft.duplicate(true)
	if not await go_back("家庭厨房","料理台"):return false
	if not await click_control(ui.daily.back,"标题返回厨房"):return false
	check(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="首页","从配方返回首页")
	if not await tap_prefix("食谱") or not await tap_prefix("只看能做的"):return false
	if not await go_back("家庭厨房","食谱") or not await go_back("家庭厨房","首页"):return false
	if not await go_back("生活","餐桌"):return false
	check(ui.kitchen_menu.draft==draft and sim.bag.dump()==bag,"退页不换配方或扣料")
	if not await go_back(""):return false
	return check(not ui.expanded and ui.daily.trail.is_empty(),"目录退出清理")

func _puzzle()->bool:
	if not await open_page("生活") or not await tap_exact("小家的日常") or not await tap_exact("家庭游戏"):return false
	if not await tap_exact("家庭拼图") or not await tap_exact("摊开拼图"):return false
	var puzzles=ui.games_menu.puzzles
	for i in 2:
		if not await tap(puzzles.board.cells[i],"拼图块 "+str(i)):return false
	var partial:Dictionary=sim.days.puzzle.board.duplicate(true)
	if not check(partial.moves==1,"已拼一手"):return false
	if not await tap_exact("看原图") or not await go_back("家庭游戏","桌上"):return false
	partial.peeks+=1
	if not check(sim.days.puzzle.board==partial,"只计一次看原图",sim.days.puzzle.board):return false
	if not await tap_exact("换一幅") or not await tap_exact("下一张") or not await tap_exact("摊开拼图"):return false
	if not check(puzzles.mode=="换画","确认前不换图"):return false
	if not await go_back("家庭游戏","选画") or not await go_back("家庭游戏","桌上"):return false
	if not await go_back("小家的日常","在家") or not await go_back("生活","今天") or not await go_back(""):return false
	return check(sim.days.puzzle.board==partial,"半盘进度未丢失",sim.days.puzzle.board)

func _stand(zone:int)->void:
	# 柜台和机台位置用隔离夹具，验证返回层级，跨街行走由专项负责。
	sim.actor().zone=zone
	sim.actor().p=Shops.landing(zone)
	sim.minutes=11*60.
	await stage_view()

func _orders()->bool:
	await _stand(10)
	var bag:Dictionary=sim.bag.dump()
	if not await open_page("采买") or not await button_at("食材饮品"):return false
	var milk:Button
	for b:Button in buttons():
		if b.get_meta("product","")=="牛奶":milk=b
	if not await tap(milk,"牛奶"):return false
	var cart:Dictionary=ui.orders.cart.duplicate()
	if not check(cart.get("牛奶",0)==1,"一份待选商品",cart):return false
	if not await click_control(ui.orders.total,"合计") or not check(ui.orders.group=="已选","核实账单"):return false
	if not await go_back("采买","食材饮品"):return false
	if not await button_at("亲手试试") or not check(game.workshop.active,"进入试做"):return false
	if not await go_back("采买","食材饮品"):return false
	check(not game.workshop.active and ui.orders.cart==cart,"取消试做保留待选")
	if not await go_back(""):return false
	check(ui.orders.cart.is_empty() and sim.bag.dump()==bag,"离店未付款")
	await _stand(7)
	if not await open_page("采买") or not await tap_prefix("青岚常客"):return false
	if not await go_back("采买"):return false
	if not await tap_prefix("青岚常客"):return false
	game.set_hero(1)
	await settle(3)
	if not await go_back(""):return false
	game.set_hero(0)
	return check(ui.orders.cart.is_empty() and sim.bag.dump()==bag,"更换来客不误开旧柜台")

func _arcade()->bool:
	var spot:Array=sim.Plan.PLACES["气垫球"]
	sim.actor().zone=spot[0]
	sim.actor().p=Vector2(spot[1],spot[2])
	await stage_view()
	if not await click_control(ui.touch.first,"气垫球") or not check(game.arcade.active,"进入球台"):return false
	game.arcade.start()
	await settle(2)
	if not await go_back(""):return false
	check(game.arcade.paused and game.arcade.active,"比赛先暂停")
	if not await go_back(""):return false
	return check(not game.arcade.active and ui.visible,"暂停后再退出")

func _walk()->bool:
	if not await start_home():return false
	if not await walk_to("厨房") or not await _clock():return false
	if not await _kitchen() or not await _puzzle():return false
	if not await _orders() or not await _arcade():return false
	return true

func run()->void:
	check(await _walk(),"各层按序返回")
	check(returns>=19,"未跳过回退检查",returns)
	await end_home()
	print("SYSTEM_BACK ",checks," checks, ",failed," failures, ",returns," returns")
	quit(int(failed>0))
