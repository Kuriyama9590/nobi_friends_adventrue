extends RefCounted
## 「生活」大卡和「今天」第一页共用一句话。这里只读取已经发生的事。
## 不替玩家领信、接受邀请、收获、移动或结算食材。
const Snow=preload("res://snow_street/snow_wishes.gd")
const Breakfast=preload("res://snow_street/breakfast.gd")

static func stamp(menu)->Array:
	var sim=menu.sim
	var d=sim.days
	var a:Dictionary=sim.actor()
	return [d.get_instance_id(),d.wave,sim.year,sim.month,sim.date,sim.selected,a.zone,a.stair>=0.,
		d.tale.key,d.tale.away,d.purse.unlocked,menu.game.near_name=="厨房",
		d.habits.invite.get("lead",-1),d.habits.invite.get("mate",-1),sim.time>=d.habits.invite.get("start",0.),d.Market.daytime(sim),d.market.cart,
		sim.minutes<12*60,sim.is_bedtime(),d.Garden.near(a),d.kitchen.entries.size(),
		sim.meeting,sim.story>0.,d.night.playing(),d.games.active(),d.habits.runs.size(),
		d.river.active(sim),Breakfast.stamp(sim)]

static func read(menu)->Dictionary:
	var sim=menu.sim
	var days=sim.days
	var free:bool=days.purse.unlocked
	var offer:Dictionary=days.habits.invite
	var cook:bool=not days.tale.active() or days.tale.away
	var view:={"hero":sim.selected,"free":free,"cook":cook,
		"lead":offer.get("lead",-1) if free and sim.time>=offer.get("start",0.) else -1,
		"mate":offer.get("mate",sim.selected),
		"hint":days.kitchen.home_hint(sim) if cook else "",
		"kitchen":days.kitchen.kitchen_hint(sim) if cook else "",
		"mail":days.mail.unread(sim) if free else 0,
		"spoons":free and menu.game.near_name=="厨房"}
	view.focus=_pick(sim,view)
	return view

static func _note(place:String,line:String,detail:="")->Dictionary:
	return {"place":place,"line":line,"detail":detail}

static func _pick(sim,view:Dictionary)->Dictionary:
	var d=sim.days
	var a:Dictionary=sim.actor()
	if not view.free or d.tale.active():return _note("","")
	if Breakfast.status(sim) in ["active","folded"] and not sim.meeting and sim.story<=0. and not sim.is_bedtime():
		return Breakfast.focus(sim)
	if view.lead>=0:
		var whom:String="你" if view.mate==sim.selected else sim.HEROES[view.mate]
		return _note("邀请",sim.HEROES[view.lead]+" 想约"+whom+"一起玩")
	if view.hint!="":return _note("留饭",view.hint)
	if sim.is_bedtime() or sim.meeting or sim.story>0. or a.stair>=0. or d.night.active>=0:
		return _note("","")
	if d.market.cart>=0 and d.Market.daytime(sim):
		return _note("集市","回摊位看看吧","开张中")
	var home:bool=a.zone in [1,2,3]
	var kitchen=d.kitchen
	if home and view.cook:
		if d.tale.key==d.tale.DAILY and not sim.done.has(Breakfast.KEY) and kitchen.entries.is_empty() and kitchen.fridge.is_empty() and view.spoons and sim.minutes<12*60:
			var soup:bool=sim.bag.kitchen_stock(sim.selected,"胡萝卜")>=2 and sim.bag.kitchen_stock(sim.selected,"牛奶")>=1
			return _note("厨房","一起煮锅胡萝卜浓汤吧","胡萝卜和牛奶都齐了") if soup else _note("厨房","一起做顿早饭吧")
		if not kitchen.fridge.is_empty():
			var letter:Dictionary=kitchen.fridge_reply(sim)
			if not letter.is_empty() and not letter.tasted:
				var friend:String=sim.HEROES[letter.who]
				return _note("厨房",friend+" 在冰箱上留了回信",friend+" 的回信")
	if view.mail>0:
		return _note("信箱","玄关有新信或包裹" if home else "回家看看玄关的新信和包裹","%d 件待拆"%view.mail)
	if home:
		for i in d.Garden.SITES:
			if d.garden.stage(sim,i)!=d.Garden.READY:continue
			var crop:String=d.garden.plot(i).crop
			return _note("菜园","后院的"+crop+"可以摘啦",crop+"熟啦")
	if not sim.done.has(Snow.KEY) and (home or a.zone==0) and d.habits.runs.is_empty() \
			and not d.games.active() and not d.night.ending and d.duet.action=="" and d.bonds.action.is_empty():
		return _note("雪人","一起去前院滚雪球吧" if home else "回家去前院堆雪人吧","两根树枝做小手")
	if a.zone==1 and d.Furniture.quiet_room(sim) and not d.games.active():
		if d.furniture.reading.new_story(sim):
			return _note("读书","沙发上有一本雪人的故事","有新绘本")
		if not d.puzzle.board.is_empty() and not d.puzzle.solved():
			return _note("游戏","上次的拼图还在桌上","继续拼图")
	var mail=d.mail
	if d.Mail.Travel.available(mail,d.Diary.day(sim)):
		return _note("信箱","旅行商人来收便当啦","周三来访")
	if d.Market.daytime(sim) and d.market.available(sim):
		return _note("集市","今天可以去北口摆摊","到下午五点")
	if not home and view.cook:
		return _note("厨房","回家一起做点好吃的吧")
	if d.river.active(sim):
		return _note("出游","去河畔转一转吧","钓鱼、野餐、浅水湾")
	return _note("厨房","一起做点好吃的吧") if view.cook else _note("","")
