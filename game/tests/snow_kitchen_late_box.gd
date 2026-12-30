extends "res://tests/snow_kitchen_homecoming.gd"
## 复用旧盒回归的内存家庭、真实料理和触摸宿主。新留饭只在本人开盒后才能吃。
const Leave=preload("res://snow_street/kitchen_leave_page.gd")
const Late=Book.Homecoming

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run()->void:
	for place:String in Late.PLACES:
		_one_meal(place)
	_mixed_box()
	_damaged()
	await _touch_flow()
	print("snow_kitchen_late_box ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _at(sim:Sim,who:int,place:String)->void:
	var point:Array=sim.Plan.PLACES[place]
	_floor(sim,who,point[0])
	sim.people[who].p=Vector2(point[1],point[2])

func _midnight(sim:Sim,expected:int)->void:
	sim.minutes=1439.99
	sim.update(.1,Vector2.ZERO,false)
	check(Diary.day(sim)==expected,"自然午夜 "+str(expected))

func _reload(sim:Sim,phase:String)->void:
	var before:=sim.days.kitchen.save()
	var data:=ConfigFile.new()
	check(data.parse(sim.snapshot().encode_to_text())==OK and sim.read_config(data)
		and sim.days.kitchen.save()==before,"整档往返 "+phase)

func _one_meal(place:String)->void:
	var sim:=_home()
	sim.date=31
	sim.month=12
	sim.year=2026
	var k:=sim.days.kitchen
	var id:=_cook(sim,Soup)
	var order:=[{"id":id,"slot":1}]
	check(not k.pack_meal(sim,order,2,"留饭",place,1),"在家不算晚归")
	_at(sim,2,"后院菜园")
	check(sim.nav.allows(sim.people[2].zone,sim.people[2].p),"未归者位于可存档的菜园落脚点")
	check(not k.pack_meal(sim,order,2,"竹编盒",place,1),"随身盒不夹留饭纸条")
	check(not k.pack_meal(sim,order,2,"留饭","厨房",1) and not k.pack_meal(sim,order,2,"留饭",place,99),"拒错地点和错纸条")
	check(not k.pack_meal(sim,order+order,2,"留饭",place,0) and k.left(id)==1,"重复装格整单无损")
	check(k.pack_meal(sim,order,2,"留饭",place,1),"留在"+place)
	check(k.left(id)==0 and k.entries[id].used==0 and k.packs.size()==1,"只预留一份")
	k.take_parcel(0,true)
	check(k.packs.size()==1 and k.entries[id].used==0,"外部直接拿格不能绕过本人校验")
	check(not k.serve(sim,id) and not k.share(sim,id,[0]) and not k.pack(sim,id,0,"竹编盒",0)
		and not k.sell(id,1),"同一份不能上桌、原地吃、带走或卖")
	var old:Dictionary=k.packs[0]
	check(not k.open_leave(sim,old) and not k.eat_pack(sim,0),"送者不能抢吃")
	sim.select(1)
	check(not k.reclaim(sim,0) and not k.share_pack(sim,0,1),"旁人不能撤回、转送")
	sim.select(2)
	check(not k.open_leave(sim,old) and not k.eat_pack(sim,0),"人未归不能开或吃")
	_midnight(sim,20270101)
	_reload(sim,"未归")
	k=sim.days.kitchen
	check(k.homecoming.cards.is_empty() and k.homecoming.waiting[0].unsealed==0,"跨年未归没回信")
	_floor(sim,2,2)
	k.update(sim,5.)
	check(k.home_hint(sim)!="" and k.homecoming.thanks(sim,k,k.packs[0])=="","回到家有提示，没吃不道谢")
	check(not k.open_leave(sim,k.packs[0]),"二楼不能开")
	_at(sim,2,"餐桌" if place=="冰箱" else "冰箱")
	check(not k.open_leave(sim,k.packs[0]),"错位置不能开")
	_at(sim,2,"厨房")
	check(not k.reclaim(sim,0),"收件人不能把留饭退回台上转给别人")
	_at(sim,2,place)
	var parcel:Dictionary=k.packs[0]
	check(not k.open_leave(sim,old) and not k.open_leave(sim,parcel.duplicate()),"读档旧对象和仿造记录都不能开")
	check(not k.eat_pack(sim,0) and not k.share_pack(sim,0,2),"不开盒不能吃或野餐分食")
	sim.actor().busy="睡觉"
	check(not k.open_leave(sim,parcel),"睡觉不能代开")
	sim.actor().busy=""
	sim.meeting=true
	check(not k.open_leave(sim,parcel),"集合中不能代开")
	sim.meeting=false
	check(k.open_leave(sim,parcel) and Late.PAPERS[1] in sim.message,"本人开盒读到原纸条")
	k.homecoming.eaten(sim,k,parcel)
	check(k.homecoming.cards.is_empty() and k.homecoming.waiting.size()==1,"未扣格不响应重复结算")
	check(not k.open_leave(sim,parcel) and k.entries[id].used==0 and sim.dirty_dishes==0,"连按不结算")
	sim.select(0)
	check(not k.reclaim(sim,0),"开盒后不能抢回")
	_midnight(sim,20270102)
	_reload(sim,"开盒没吃")
	k=sim.days.kitchen
	check(k.homecoming.waiting[0].unsealed==20270101 and k.homecoming.cards.is_empty()
		and not _all_lines(sim).any(func(line):return line.kind=="留饭"),"开盒跨日没有谢意")
	_at(sim,0,place)
	check(not k.eat_pack(sim,0),"开盒后换人不能吃")
	sim.select(2)
	_away(sim,2)
	check(not k.eat_pack(sim,0),"开盒后出门不能远吃")
	_at(sim,2,place)
	check(k.eat_pack(sim,0) and not k.eat_pack(sim,0),"回来本人只吃一次")
	check(k.left(id)==0 and k.entries[id].used==1 and k.entries[id].tasted==[2] and sim.dirty_dishes==1,"实扣、口味、脏碗各一次")
	check(k.homecoming.cards.size()==1 and k.homecoming.waiting.is_empty(),"对应格结清")
	var card:Dictionary=k.homecoming.cards[0]
	check(card.id==id and card.who==2 and card.sender==0 and card.slot==1
		and card.left==20261231 and card.day==20270102,"回信对应留饭、食用日期及归属")
	check(card.found==20270101 and card.place==place and card.paper==1,"回信保留开盒日、地点和纸条")
	var good:=k.save()
	var bad:=good.duplicate(true)
	bad.homecoming.cards[0].paper=99
	check(not k.restore(bad) and k.save()==good,"回信错纸条不可覆盖")
	sim.select(0)
	check(k.homecoming.visible_cards(sim).is_empty(),"当天不拆回信")
	_midnight(sim,20270103)
	_reload(sim,"吃完隔天")
	k=sim.days.kitchen
	_away(sim,0)
	check(k.homecoming.visible_cards(sim).is_empty(),"送者在外不能拆")
	_at(sim,0,place)
	check(k.homecoming.visible_cards(sim).size()==1 and not k.homecoming.open(sim,card),"重读后须认新对象")
	var wave:int=sim.days.wave
	card=k.homecoming.cards[0]
	check(k.homecoming.open(sim,card) and k.homecoming.open(sim,card) and sim.days.wave==wave+1,"反复翻看只拆一次")
	_reload(sim,"已读")
	k=sim.days.kitchen
	k.update(sim,10.)
	check(k.homecoming.cards.size()==1 and not k.homecoming.awaiting_open(sim),"重进不补发")

func _mixed_box()->void:
	var sim:=_home()
	var k:=sim.days.kitchen
	var id:=_cook(sim,"草莓奶油蛋糕")
	check(k.cut(id),"同一只蛋糕")
	_away(sim,2)
	check(k.pack(sim,id,2,"留饭",0),"保留旧格")
	check(k.pack_meal(sim,[{"id":id,"slot":1,"piece":4},{"id":id,"slot":2,"piece":2}],2,"留饭","冰箱",2),"两格按所选切块留饭")
	check(k.pack(sim,id,1,"兔耳盒",0) and k.serve(sim,id) and k.left(id)==0,"其余带走、上桌")
	check(k.box_pieces(2,"留饭")=={0:0,1:4,2:2},"格位不串")
	_at(sim,2,"冰箱")
	k.update(sim,5.)
	check(k.homecoming.waiting.size()==3 and k.restore(k.save()),"旧格发现不清新格")
	var old:Dictionary=k.packs[1]
	check(k.reclaim(sim,1) and k.plate_pieces(id)==[4] and k.box_pieces(2,"留饭")=={0:0,2:2},"送者取回原块，保留其他格")
	check(k.share(sim,id,[0],4) and k.left(id)==0,"取回的块可分食")
	sim.select(2)
	check(not k.open_leave(sim,old) and k.open_leave(sim,k.packs[1]) and k.eat_pack(sim,1),"取回旧回调不碰移位格")
	check(k.homecoming.cards.size()==1 and k.homecoming.cards[0].slot==2 and k.restore(k.save()),"旧格的发现不抢实际吃完的新格回信")
	check(k.eat_pack(sim,0) and k.homecoming.cards.size()==1,"同一对伙伴同日最多一张")
	sim.select(1)
	check(k.eat_pack(sim,0) and k.entries[id].used==5 and k.packs.is_empty() and k.restore(k.save()),"五块守恒可读档")

func _damaged()->void:
	var sim:=_home()
	var k:=sim.days.kitchen
	_away(sim,3)
	var id:=_cook(sim,Soup)
	check(k.pack_meal(sim,[{"id":id,"slot":0}],3,"留饭","冰箱",0),"坏档基线")
	var before:=k.save()
	for key in ["缺记录","空记录","错地点","换人","换盒","错格","纸条","开盒日期","冒充发现","漏开盒字段"]:
		var d:=before.duplicate(true)
		var row:Dictionary=d.homecoming.waiting[0]
		match key:
			"缺记录":d.erase("homecoming")
			"空记录":d.homecoming={}
			"错地点":d.packs[0].place="厨房"
			"换人":d.packs[0].who=4
			"换盒":d.packs[0].box="兔耳盒"
			"错格":row.slot=1
			"纸条":row.paper=-1
			"开盒日期":row.unsealed=20260100
			"冒充发现":row.found=Diary.day(sim)
			"漏开盒字段":row.erase("unsealed")
		check(not k.restore(d) and k.save()==before,"拒绝且不覆盖 "+key)

class LeaveHost extends Host:
	var leave:=Leave.new()
	func rebuild()->void:
		for c in content.get_children():
			content.remove_child(c)
			c.queue_free()
		menu._bind(self)
		menu._pantry_revision+=1
		match menu.screen:
			"装盒":
				if not leave.packing(menu):menu.bento.page(menu)
			"饭盒":
				for p in menu._book.packs:leave.portion(menu,p,false)
			"冰箱","餐桌":leave.nearby(menu,menu.screen)

func _tap(ui:LeaveHost,prefix:String)->void:
	await process_frame
	await process_frame
	var button:=ui.find_button(prefix)
	check(button!=null,"找到 "+prefix)
	if button==null:return
	ui.ensure_control_visible(button)
	await process_frame
	await _touch_at(button,prefix)

func _touch_flow()->void:
	root.size=Vector2i(740,650)
	var sim:=_home()
	var k:=sim.days.kitchen
	var id:=_cook(sim,Soup)
	_away(sim,2)
	var ui:=LeaveHost.new()
	root.add_child(ui)
	ui.build(sim,true)
	ui.page="家庭厨房"
	ui.size=Vector2(540,580)
	var m=ui.menu
	m._bind(ui)
	m.selected=id
	m.box="留饭"
	m.recipient=2
	for place:String in Late.PLACES:
		m._go("装盒")
		await _tap(ui,"给晚归的你")
		await _tap(ui,"放在"+place)
		await _tap(ui,Late.PAPERS[2])
		check(k.left(id)==1 and k.packs.is_empty(),"选地点和纸条不扣份")
		await _tap(ui,"把饭留在"+place)
		check(k.packs.size()==1 and k.packs[0].place==place,"按确认才放盒")
		if k.packs.is_empty():break
		if place=="餐桌":
			await _tap(ui,"取回这份饭")
			check(k.left(id)==1 and k.homecoming.waiting.is_empty(),"触屏取回")
			_next_day(sim)
			check(k.homecoming.cards.is_empty(),"取回隔天无信")
			continue
		sim.select(2)
		ui.rebuild()
		check(ui.find_button("亲手打开")==null,"人未归没有开盒按钮")
		_next_day(sim)
		check(k.restore(k.save()),"跨日重进")
		_at(sim,2,place)
		m._go("餐桌")
		check(ui.content.get_child_count()==0,"餐桌不显示冰箱的格")
		m._go(place)
		await _tap(ui,"亲手打开饭盒")
		check(ui.content.find_children("*","Label",true,false).any(func(l):return Late.PAPERS[2] in l.text),"打开看见所选便条")
		var stale:=ui.find_button("吃这一份")
		sim.select(0)
		if stale:stale.pressed.emit()
		check(k.packs.size()==1,"换人后旧按钮无效")
		sim.select(2)
		m._go("饭盒")
		if stale:stale.pressed.emit()
		check(k.packs.size()==1,"重建页面后旧按钮无效")
		await _tap(ui,"吃这一份")
		check(k.packs.is_empty() and k.homecoming.cards.size()==1,"触屏吃完且只结算一次")
	ui.queue_free()
	await process_frame
