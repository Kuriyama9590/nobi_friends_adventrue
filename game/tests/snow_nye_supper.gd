extends "res://tests/snow_soup_journey.gd"
## 接力、重试、取回、转手与次日回信。只用隔离档，保留原入口与同一锅。
const Words=preload("res://snow_street/kitchen_thanks.gd")

func _show_pair(tag:String)->void:
	game._update_view(.06)
	print("PAIR ",tag," ",sim.at(0)," ",sim.at(1)," ",game.camera.global_position," phase=",board.step," time=",board.elapsed)
	var preview=game.art.left_meals._relay
	check(is_instance_valid(preview.props) and preview.props.is_visible_in_tree(),"接力双方同框 "+tag)
	if not is_instance_valid(preview.props):return
	check(preview.bowl.get_node("Liquid").visible==(board.step==Relay.Step.HELD),"接稳才有汤 "+tag)
	check(preview.cloth.visible==(board.wipe>0.),"擦拭只在补救时显示 "+tag)
	if rendered:
		var edge:float=ui.panel.get_global_transform_with_canvas().origin.x
		for i in [0,1]:
			var head:Vector3=game.art.models[i].parts.head.global_position
			var loc:Vector2=game.camera.unproject_position(head)
			check(loc.x>edge*.18 and loc.x<edge*.82 and loc.y>0. and loc.y<root.get_visible_rect().size.y,"人物在侧栏外 "+tag,[i,loc])
		for prop in [preview.bowl,preview.cloth if preview.cloth.visible else preview.spoon]:
			var loc:Vector2=game.camera.unproject_position(prop.global_position)
			check(loc.x>0. and loc.x<edge and loc.y>0. and loc.y<root.get_visible_rect().size.y,"餐具在侧栏外 "+tag,loc)
		# 保持画板在树内且可见，避免隐藏父控件触发中断。
		ui.panel.modulate.a=0.
		await shot(tag)
		var image:=root.get_texture().get_image()
		var crop:=image.get_region(Rect2i(0,0,roundi(edge*image.get_width()/root.get_visible_rect().size.x),image.get_height()))
		check(crop.save_png(output.path_join("pair-"+tag+".png"))==OK,"保留原画面左侧可见区域 "+tag)
		ui.panel.modulate.a=1.
		views+=1

func _retry(stock:Dictionary)->bool:
	if not await tap_exact("换我接碗"):return false
	await _show_pair("ready")
	await _press(board.DEST)
	await _advance(.42)
	await _show_pair("pass")
	await _advance(Relay.LAST+.1)
	check(board.step==Relay.Step.SPILLED,"迟接洒出")
	await _show_pair("spill")
	await _frame(5)
	if not await tap_prefix("一起擦干"):return false
	check(board.step==Relay.Step.READY and board.wipe>0.,"擦干可重试")
	await _show_pair("wipe")
	await _press(board.DEST)
	await _advance(.72)
	await _press(board.DEST)
	check(board.step==Relay.Step.HELD,"重新接住")
	await _show_pair("held")
	board.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(board.step==Relay.Step.READY and board.wipe==0.,"暂停后没有可复点的出锅确认")
	_clean(stock,"暂停不扣料")
	return await tap_exact("换我舀汤")

func _overnight()->bool:
	ui.show_page("时光")
	await settle(4)
	var next:int=sim.Overnight.tomorrow(sim)
	if not await tap_prefix("睡到明早"):return false
	var accept:Button
	for button:Button in game.routes._panel.find_children("*","Button",true,false):
		if button.text.begins_with("确认睡到明早"):accept=button
	if not await click_control(accept,"确认过夜"):return false
	for n in 4000:
		sim.update(.07,Vector2.ZERO,true)
		if not sim.is_bedtime():break
	return check(Diary.day(sim)==next,"次日醒来") and await _reload("未吃过夜")

func _place_frame(place:String,index:int)->Vector2:
	var meals=game.art.left_meals
	var held:=index<3
	# 驱动器停了场景进程。按确认后的相对毫秒采样，避免截图耗时挤掉下一帧。
	if index>0:km.leave._placed_ms=Time.get_ticks_msec()-[0,145,339,430][index]
	game._update_view(.03)
	check(meals._carrying==held and (meals._offer>=0.)==(index in [1,2]),"交付阶段 "+place+str(index))
	if index in [1,2]:check(is_instance_valid(meals._covered) and not meals._covered.visible,"交付时不提前露出落点")
	if index==3:
		check(game.camera.fov==40. and not meals._carry.visible,"落点没有手持副本")
		if place=="冰箱":check(meals._door_note.is_visible_in_tree() and meals._counter==0,"冷藏只见门签")
	if not rendered:return Vector2.ZERO
	var paper:Node3D
	if held:paper=meals._carry.get_node("Note")
	elif place=="冰箱":paper=meals._door_note
	else:paper=meals._portions[km.leave.receipt(km)].get_node("Note")
	var edge:float=ui.panel.get_global_transform_with_canvas().origin.x
	var visible:=Rect2(0.,0.,edge,root.get_visible_rect().size.y)
	var pos:Vector2=game.camera.unproject_position(paper.global_position)
	check(visible.grow(-22.).has_point(pos),"签在侧栏外",pos)
	if held:
		var actor=game.art.models[sim.selected]
		for part in ["head","left_hand","right_hand"]:
			var pt:Vector2=game.camera.unproject_position(actor.parts[part].global_position)
			check(visible.grow(-12.).has_point(pt),part+" 在画面内",pt)
	print("PLACE ",place," ",index," ",pos," edge=",edge)
	ui.panel.modulate.a=0.
	await shot("place-"+place+"-"+str(index))
	ui.panel.modulate.a=1.
	views+=1
	return pos

func _delivery(place:String,multi:=false,frames:=true)->bool:
	ui.motion_off=false
	for choice in ["换一位伙伴",sim.HEROES[GUEST],"换饭盒或留饭","留饭"]:
		if not await tap_exact(choice):return false
	if multi:
		if not await tap_exact("再装一道") or not await tap_prefix("胡萝卜浓汤"):return false
	if not await tap_prefix("给晚归的你"):return false
	if not await tap_exact("放在"+place) or not await tap_exact(Late.PAPERS[2]):return false
	await _view()
	var book=sim.days.kitchen
	var stock:Dictionary=sim.bag.dump()
	var origin:Vector3=sim.at(sim.selected)
	var rev:int=km._pantry_revision
	check(book.packs.is_empty() and book.left(0)==1,"确认前未扣")
	if frames:await _place_frame(place,0)
	if not await tap_exact("把饭留在"+place):return false
	check(km.screen=="饭盒" and km.leave._placed_ms>=0 and find_exact("取回这份饭")!=null,"确认当下可取回")
	km.leave._commit(km,rev)
	check(book.packs.size()==(2 if multi else 1) and book.left(0)==0 and book.homecoming.waiting.size()==book.packs.size(),"旧按钮重按不重扣")
	for parcel:Dictionary in book.packs:
		check(parcel.sender==0 and parcel.who==GUEST and parcel.place==place,"送者收件人与地点一致")
	check(book.homecoming.cards.is_empty() and find_prefix("亲手打开")==null,"未领没有回信，送者不能开盒")
	if frames:
		await _place_frame(place,1)
		var before:=await _place_frame(place,2)
		var after:=await _place_frame(place,3)
		check(before.distance_to(after)<5.,"切前切后同位",[before,after])
	check(sim.bag.dump()==stock and sim.at(sim.selected)==origin,"只预留，不移动、不重扣材料")
	if not multi:ui.motion_off=true
	return true

func _interruptions()->bool:
	ui.show_page("")
	sim.days.furniture.reading.bookmarks.clear()
	sim.detach(GUEST)
	sim.select(GUEST)
	if not await _travel("前院雪人"):return false
	sim.select(0)
	await _view()
	if not sim.bag.receive_parcel({"胡萝卜":4}):return false
	for id in 2:
		if not check(sim.days.kitchen.cook(sim,R.recipe("胡萝卜浓汤"))==id,"双格备餐"):return false
	if not check(sim.save_at(CACHE),"隔离双格母档"):return false
	var meals=game.art.left_meals
	for action in ["双格","收起","换人","切页","无动画","取回","读档","换户"]:
		if not check(sim.read_at(CACHE),"恢复未预留的两锅"):return false
		written+=1
		game.resume_loaded()
		await _view()
		# 重读夹具的系统提示不会随已暂停的模拟时钟消退。
		if rendered:ui.notice_label.modulate.a=0.
		km.open_boxes(ui)
		km._open_entry(0)
		await settle(4)
		if not await tap_exact("便当与留饭") or not await _delivery("餐桌",true,action=="双格"):return false
		var book=sim.days.kitchen
		if action=="双格":
			for p:Dictionary in book.packs:
				check(meals._portions[p.who*3+p.slot].is_visible_in_tree(),"双格落点齐全")
			continue
		var rev:int=km._pantry_revision
		km.leave._placed_ms=Time.get_ticks_msec()-100
		ui.motion_off=action=="无动画"
		game._update_view(.03)
		check(meals._carrying==(action!="无动画") and book.left(1)==0,"双格即时生效 "+action)
		match action:
			"收起":ui.show_page("")
			"换人":sim.select(1)
			"切页":
				if not await tap_exact("手记"):return false
			"无动画":ui.motion_off=false
			"取回":
				if not await tap_prefix("取回这份饭"):return false
			"读档":
				if not check(sim.read_at(CACHE),"交付中读入未装盒档"):return false
				written+=1
				game.resume_loaded()
			"换户":
				sim.days=sim.Days.new()
				game.resume_loaded()
		game._update_view(.03)
		if action=="取回":
			check(book.packs.size()==1 and meals._offer<0. and meals._carrying,"让位给原取回动作")
		else:
			check(not meals._carrying and not meals._carry.is_visible_in_tree(),"托签立即收回 "+action)
			check(book.packs.size()==2 and book.left(0)==0 and book.left(1)==0,"原账本仍只预留两格 "+action)
		if action in ["读档","换户"]:
			check(sim.days.kitchen.packs.is_empty() and not meals.visible,"新账本不显示旧餐具")
		if action!="无动画":check(km.leave.receipt(km)<0 or rev!=km._pantry_revision,"旧回执不能重演 "+action)
		if rendered and action in ["取回","换人"]:
			ui.panel.modulate.a=0.
			await shot("interrupt-"+action)
			ui.panel.modulate.a=1.
			views+=1
		print("PLACE_INTERRUPT ",action)
	return true


func _walk()->bool:
	ui.show_page("")
	sim.detach(GUEST)
	sim.select(GUEST)
	if not await _travel("前院雪人"):return false
	sim.select(0)
	await _view()
	if not await click_control(ui.touch.first,"进入厨房") or not await _start_relay():return false
	var stock:Dictionary=sim.bag.dump()
	if not await _retry(stock) or not await _success(stock):return false
	var paid:Dictionary=sim.bag.dump()
	if not await _delivery("餐桌"):return false
	km.open_boxes(ui)
	await _view()
	var book=sim.days.kitchen
	var first:Dictionary=book.packs[0]
	var back:=find_exact("取回这份饭")
	if not check(back!=null,"取回原格"):return false
	await _shot("placed")
	if not await tap(back,"收回原格"):return false
	check(book.packs.is_empty() and book.homecoming.waiting.is_empty() and book.entries[0].used==0 and book.left(0)==1,"收回只解除预留")
	check(not book.open_leave(sim,first) and sim.bag.dump()==paid,"旧格失效，材料不变")
	await _shot("returned")
	if not await tap_exact("手记") or not await tap_prefix("胡萝卜浓汤"):return false
	if not await tap_exact("便当与留饭") or not await _delivery("冰箱"):return false
	sim.select(1)
	await _view()
	km.open_boxes(ui)
	await settle(4)
	check(find_exact("吃这一份")==null and find_exact("取回这份饭")==null and find_exact("亲手打开饭盒")==null,"错人无按钮")
	check(not book.open_leave(sim,book.packs[0]) and not book.reclaim(sim,0) and not book.eat_pack(sim,0),"错人无权限")
	sim.select(0)
	ui.show_page("")
	if not await _overnight():return false
	book=sim.days.kitchen
	check(book.homecoming.cards.is_empty() and book.homecoming.waiting[0].unsealed==0 and book.entries[0].used==0,"未吃跨夜无回礼")
	if not await _arrive_home("冰箱"):return false
	if not await _morning("冰箱"):return false
	book=sim.days.kitchen
	var card:Dictionary=book.homecoming.cards[0]
	var note:=Words.page_text(sim,book.entries[0],card)
	check(Words.NOTES[GUEST] in note.body and not "空盒" in note.body and not "昨晚" in note.body,"给Nobi的亲笔短笺")
	check(book.entries[0].used==1 and sim.bag.dump()==paid,"仅一次扣料和一次用餐")
	sim.select(GUEST)
	km.open_boxes(ui)
	await settle(4)
	if not await tap_prefix("饭盒里的回礼"):return false
	check(km.screen=="回礼" and find_exact("取消收藏")==null and Words.page_text(sim,book.entries[0],card)==note,"作者回看原信，无权改收藏")
	return true

func run()->void:
	if await prepare():
		if "--place-interrupts" in OS.get_cmdline_user_args():check(await _interruptions(),"双格交付中断")
		else:check(await _walk(),"同一锅接力、收回、重留、跨夜和回信")
	if is_instance_valid(game):game.free()
	await settle(3)
	print("NYE_SUPPER ",checks," checks, ",failed," failures, ",paths," walks, ",written," reloads, ",views," views")
	quit(int(failed>0))
