extends "res://tests/snow_kitchen_relay.gd"
## 复现快捷做汤松手后，成品页首帧在旧按钮六处边缘及中心再按。独立档，不触真实库存。
func sample()->void:
	sim.days.furniture.reading.bookmarks.clear()
	sim.people[1].p=sim.actor().p+Vector2(.64,.2)
	sim.done.erase("breakfast_goal")
	check(sim.bag.receive_parcel({"胡萝卜":4}) and sim.save_at(SAVE),"隔离起点")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size=Vector2i(1440,648) if "--compact" in OS.get_cmdline_user_args() else Vector2i(960,720)
	print("QUICK ",root.size)
	for index in 7:
		if not check(sim.read_at(SAVE),"还原本次起点"):return
		km._go("首页")
		await settle(6)
		if not await tap_prefix("看看做法    ·    胡萝卜浓汤"):return
		var b:=find_prefix("直接做好")
		if not check(b!=null and await scroll_to(b,"快捷出锅"),"快捷入口"):return
		var area:=visible_rect(b).grow(-6.)
		var at:=area.get_center()
		if index<6:at=area.position+area.size*Vector2((index%3)*.5,floori(index/3.))
		var stamp:float=sim.minutes
		check(visible_rect(b).has_point(at) and b.is_visible_in_tree(),"旧点有效")
		send_pointer(at,true,3)
		await settle(2)
		send_pointer(at,false,3)
		await process_frame
		if not check(km.screen=="出锅" and sim.days.kitchen.entries.size()==1 and sim.days.kitchen.left(0)==1,"首帧一锅一份",index):return
		send_pointer(at,true,3)
		await settle(2)
		send_pointer(at,false,3)
		await settle(6)
		print("POINT ",index," at=",at," left=",sim.days.kitchen.left(0)," page=",km.screen)
		check(sim.days.kitchen.entries.size()==1 and sim.days.kitchen.left(0)==1 and km.screen=="出锅","原位再按仍剩一份",index)
		check(sim.minutes==stamp and sim.bag.kitchen_stock(0,"胡萝卜")==2 and sim.bag.kitchen_stock(0,"牛奶")==1,"时间不跳，原料一次")
		if index in [4,5,6]:
			var choice:String=["我来吃","一起吃","便当与留饭"][index-4]
			if not await tap_exact(choice):return
			check(sim.days.kitchen.left(0)==(1 if index==6 else 0),"主动分配 "+choice)
			if index==6:check(km.screen=="装盒","装盒预览")
func run()->void:
	AudioServer.set_bus_mute(0,true)
	if await prepare():await sample()
	if is_instance_valid(game):game.free()
	await settle(3)
	check(taps>=10,"七次完整试验及三次主动选择")
	print("RELAY_QUICK ",checks," failures=",failed)
	quit(int(failed>0))
