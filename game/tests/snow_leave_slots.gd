extends "res://tests/snow_soup_journey.gd"
## 两格分别来自两锅。点第二格，换人、关页、重读后检查第一格仍原封不动。
const BASE:="user://slots-before.cfg"
const FIRST:=GUEST*3+1
const SECOND:=GUEST*3+2

func _slot_start()->bool:
	ui.show_page("")
	sim.days.furniture.reading.bookmarks.clear()
	sim.detach(GUEST)
	sim.select(GUEST)
	if not await _travel("前院雪人"):return false
	sim.select(0)
	await _view()
	if not check(sim.bag.receive_parcel({"胡萝卜":4}),"补足两锅原料"):return false
	for id in 2:
		if not check(sim.days.kitchen.cook(sim,R.recipe("胡萝卜浓汤"))==id,"分别煮出第 %d 锅"%id,sim.days.kitchen.error):return false
	return check(sim.save_at(BASE),"两锅分支母档")

func _slot_pair(place:String)->bool:
	if not check(sim.read_at(BASE),"回到未装盒时"):return false
	game.resume_loaded()
	await _view()
	var book=sim.days.kitchen
	if not check(book.pack_meal(sim,[{"id":0,"slot":1},{"id":1,"slot":2}],GUEST,"留饭",place,2),"双格同处 "+place,book.error):return false
	var meals=game.art.left_meals
	await _view()
	km.open_boxes(ui)
	await _view()
	km.leave._remember(km,GUEST,2)
	check(meals.page_focus(sim,km).is_finite(),"送者手里的第二格回执")
	sim.select(1)
	check(km.leave.receipt(km)==-1,"原回执换人作废")
	km.leave._remember(km,GUEST,2)
	check(not meals.page_focus(sim,km).is_finite(),"旁人即便持同键也看不到送者特写")
	ui.show_page("")
	sim.select(GUEST)
	if not await _travel("玄关") or not await _travel(place):return false
	if not check(meals._portions.has(FIRST) and meals._portions.has(SECOND),"两格实物齐全"):return false
	var one:Node3D=meals._portions[FIRST]
	var two:Node3D=meals._portions[SECOND]
	var rest1:=one.global_transform
	var rest2:=two.global_transform
	if not await click_control(ui.touch.first,"点实物 "+place):return false
	await _view()
	if not check(km.screen==place and meals._lifted==one,"进入时先展示第一格",[km.screen,meals._show_key]):return false
	if place=="冰箱":
		check(find_prefix("展开  再做一道菜")!=null and find_prefix("展开  全部食材")!=null and find_prefix("牛奶 ×")==null,
				"先领本人的留饭，也能查库存或另做一锅")
	var choices:=buttons().filter(func(b):return b.is_visible_in_tree() and b.text=="亲手打开饭盒")
	if not check(choices.size()==2,"有两格可开",choices.size()):return false
	if not await tap(choices[1],"第二格开盒"):return false
	await _view()
	check(km.leave.receipt(km)==SECOND and not km.leave.just_ate(km),"开盒和吃完区分")
	if place=="冰箱":check(find_prefix("牛奶 ×")==null and find_prefix("吃这一份")!=null,"开盒后不要求重复采购")
	check(meals._lifted==two and one.global_transform.is_equal_approx(rest1),"仅第二格举到手中")
	check(one.get_node("Lid").visible and book.homecoming.waiting[0].unsealed==0,"第一格未开")
	_framing(place,two,true)
	await _shot("second-"+place)
	# 暂时丢失归属时，不能用旧节点假装吃完，也不能改举另一份。
	var row:Dictionary=book.homecoming.waiting.pop_back()
	check(not meals.page_focus(sim,km).is_finite() and meals._show_key<0,"旧开盒回执不可当空碗")
	book.homecoming.waiting.append(row)
	await _view()
	ui.show_page("")
	await _view()
	check(two.global_transform.is_equal_approx(rest2) and not two.get_node("Lid").visible,"收起后第二格原位开盖")
	sim.select(0)
	await _view()
	check(meals._lifted==null and km.leave.receipt(km)==-1,"换人不携带特写与饭盒")
	sim.select(GUEST)
	if not await _reload("双格开了第二格 "+place):return false
	if not await click_control(ui.touch.first,"重读重开 "+place):return false
	await _view()
	book=sim.days.kitchen
	check(meals._lifted==meals._portions[SECOND] and not meals._lid_closed,"优先展示已开的第二份")
	if not await tap_exact("吃这一份"):return false
	await _view()
	check(km.leave.just_ate(km) and meals._show_key==SECOND and meals._lifted==null,"第二格吃完双手空出")
	check(meals._portions[FIRST].is_visible_in_tree() and meals._portions[FIRST].get_node("Lid").visible,"第一格仍在原处有盖")
	check(book.entries[0].used==0 and book.entries[1].used==1 and book.packs.size()==1 and book.packs[0].slot==1,"仅扣第二锅的一份")
	check(book.homecoming.cards.size()==1 and book.homecoming.cards[0].id==1 and book.homecoming.cards[0].slot==2,"只谢第二锅")
	km._go("首页")
	await _view()
	check(km.leave.receipt(km)==-1 and meals._lifted==null and game.camera.fov!=40.,"翻页撤掉用餐镜头")
	ui.show_page("")
	if not await _reload("双格吃了第二格 "+place):return false
	if not await click_control(ui.touch.first,"只余第一格 "+place):return false
	await _view()
	check(meals._lifted==meals._portions[FIRST] and meals._lid_closed and find_exact("吃这一份")==null,"重开第一格仍要亲手开盒")
	await _shot("first-"+place)
	if place=="冰箱":
		var original:Dictionary=sim.days.kitchen.save()
		if not await tap_prefix("展开  再做一道菜"):return false
		check(find_prefix("牛奶 ×")!=null and find_exact("亲手打开饭盒")!=null,"主动做下一锅才有补奶入口")
		if not await tap_prefix("收起  再做一道菜"):return false
		check(find_prefix("牛奶 ×")==null and sim.days.kitchen.save()==original,"合起下一锅不消费也不开盖")
	ui.show_page("")
	await _view()
	return true

func _different_food(place:String)->bool:
	if not check(sim.read_at(BASE),"从同一档重做其他食物"):return false
	game.resume_loaded()
	await _view()
	var cake:=place=="餐桌"
	var dish:="草莓奶油蛋糕" if cake else "草莓牛奶"
	var food:="TravelSaucer/Pastry" if cake else "TravelMug/Drink"
	var book=sim.days.kitchen
	check(sim.bag.receive_parcel({"牛奶":2}),"补牛奶做点心和饮品")
	var id:int=book.cook(sim,R.recipe(dish))
	if not check(id==2 and (not cake or book.cut(id)),"原料做出 "+dish,book.error):return false
	var choice:={"id":id,"slot":1}
	if cake:choice.piece=4
	if not check(book.pack_meal(sim,[choice],GUEST,"留饭",place,2),"相同格号换成 "+dish,book.error):return false
	sim.select(GUEST)
	if not await _travel("玄关") or not await _travel(place):return false
	if not await click_control(ui.touch.first,"走近后领取 "+dish):return false
	await _view()
	var meals=game.art.left_meals
	var held:Node3D=meals._portions[FIRST]
	if not check(held.has_node(food) and not held.get_node(food).is_visible_in_tree(),"封着时内容在盖子里"):return false
	_framing(place,held,false)
	await _without_hud("closed-"+dish)
	if not await tap_exact("亲手打开饭盒"):return false
	await _view()
	_framing(place,held,true)
	check(held.get_node(food).is_visible_in_tree() and held.get_node("Note").is_visible_in_tree(),"手持的仍是本格点心或饮料")
	await _without_hud("open-"+dish)
	ui.show_page("")
	await _view()
	check(meals._lifted==null and not held.get_node("Lid").visible,"收起后只撤手持效果，原物仍开盖")
	if not await _reload(dish+" 开盖"):return false
	if not await click_control(ui.touch.first,"重进同一格 "+dish):return false
	await _view()
	book=sim.days.kitchen
	if not check(meals._lifted!=null and meals._lifted.has_node(food) and not meals._lid_closed,"读档不变回汤碗"):return false
	if not await tap_exact("吃这一份"):return false
	await _view()
	check(book.entries[id].used==1 and book.left(id)==(4 if cake else 0) and book.packs.is_empty(),"只吃一片蛋糕或一杯奶")
	check(book.homecoming.cards.size()==1 and book.homecoming.cards[0].id==id,"回信对应实物")
	check(km.leave.just_ate(km) and dish in km.message,"吃完留在本人的回执页",km.message)
	if place=="冰箱":
		check(find_prefix("展开  再做一道菜")!=null and find_prefix("牛奶 ×")==null and find_prefix("配料与采买")==null,
				"吃完最后一格先给回执，未选新菜不催采购")
	await _shot("receipt-"+dish)
	ui.show_page("")
	await _view()
	return true

func run()->void:
	if await prepare() and await _slot_start():
		for place:String in Late.PLACES:
			if not await _slot_pair(place):break
		if check(paths==5 and written==4 and taps==6,"两处点第二格、吃掉、重开，另展开收起一次配方",[paths,written,taps]):
			for place:String in Late.PLACES:
				if not await _different_food(place):break
	if is_instance_valid(game):game.free()
	await settle(3)
	check(paths==9 and written==6 and taps==10 and views==(10 if rendered else 0),"两处三种器皿都走完",[paths,written,taps,views])
	print("LEAVE_SLOTS ",checks," checks, ",failed," failures, ",paths," walks, ",written," reloads, ",taps," taps, ",views," views")
	quit(int(failed>0))
