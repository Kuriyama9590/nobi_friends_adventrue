extends SceneTree
## 「晚归的那份饭」独立无头回归。内存建档走真实账本与家庭存档协议，
## 末段用真实厨房页、生活页脚本与合成触控验证饭盒入口和收藏翻页。
const Sim = preload("res://snow_street/life_state.gd")
const Book = preload("res://snow_street/kitchen_book.gd")
const Menu = preload("res://snow_street/kitchen_menu.gd")
const Daily = preload("res://snow_street/daily_pages.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const Thanks = preload("res://snow_street/kitchen_thanks.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const Recall = preload("res://snow_street/family_bonds_menu.gd")
const MEAL_LINES := ["我自己都馋着，还先紧着你呢。","少不了你那份，我心里记着数。","没声张，就想悄悄藏点心意。","平时老逗你，那回倒真挺惦记你的。","我早就替你挪出来了，生怕没顾周全。"]
const UNKNOWN_MEAL := "记得留过一份饭，现在想起来挺暖的。"
const Catalog = Sim.Pantry.Catalog
const R = Book.Recipes
const Soup := "胡萝卜浓汤"

var checks := 0
var failed := 0

func check(ok:bool, title:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",title)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_meal_recall()
	_late_meal()
	_sealed_meal()
	_note_variants()
	_save_load()
	_self_and_home()
	_reclaim()
	_cross_day()
	_daily_limit()
	_quiet_guards()
	_month_loop()
	_legacy_and_market()
	await _ui_flow()
	print("snow_kitchen_homecoming ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _home() -> Sim:
	var sim := Sim.new([])
	for i in 5:
		sim.people[i].zone=1
		sim.people[i].p=Vector2(14.55,2.05)+Vector2(i*.31,0)
		sim.people[i].stair=-1.
		sim.people[i].busy=""
	return sim

func _away(sim:Sim,who:int) -> void:
	sim.people[who].zone=0
	sim.people[who].p=Vector2(58.,-4.)
	sim.people[who].stair=-1.
	sim.people[who].busy=""

func _floor(sim:Sim,who:int,level:int) -> void:
	sim.people[who].zone=level
	sim.people[who].p=Vector2(14.55,2.05)
	sim.people[who].stair=-1.
	sim.people[who].busy=""

func _stock(sim:Sim,needs:Dictionary) -> void:
	for item in needs:
		for n in needs[item]:
			var done := false
			if Catalog.KITCHEN_ORDER.has(item):
				done=sim.days.kitchen.order(sim,item)
			else:
				for shop in Catalog.SHOPS:
					if Catalog.sells(shop,item):
						done=sim.bag.buy(sim.selected,item,shop)
						if done:break
			check(done,"购买 "+item)

func _cook(sim:Sim,dish:String) -> int:
	_stock(sim,R.needs(R.recipe(dish)))
	var id:int = sim.days.kitchen.cook(sim,R.recipe(dish))
	check(id>=0,"制作 "+dish)
	return id

func _next_day(sim:Sim) -> void:
	var dim:int=[31,28,31,30,31,30,31,31,30,31,30,31][sim.month-1]
	if sim.month==2 and sim.year%4==0 and (sim.year%100!=0 or sim.year%400==0):dim=29
	sim.date+=1
	if sim.date>dim:
		sim.date=1
		sim.month+=1
		if sim.month>12:
			sim.month=1
			sim.year+=1

func _all_lines(sim:Sim) -> Array:
	var out:Array=[]
	for key in sim.days.diary.pages:
		out.append_array(sim.days.diary.pages[key].lines)
	return out

func _meal_recall() -> void:
	for sender in 5:
		var sim := _home()
		var recipient := (sender+1)%5
		_away(sim,recipient)
		sim.select(sender)
		var id := _cook(sim,Soup)
		var kitchen := sim.days.kitchen
		check(kitchen.pack(sim,id,recipient,"留饭",0),"回忆实际留饭")
		_floor(sim,recipient,1)
		kitchen.update(sim,0.1)
		var bonds := sim.days.bonds
		var events := bonds.history(sender,recipient).filter(func(row):return row.kind=="留饭")
		check(events.size()==1 and kitchen.entries[id].used==0,"只发现，未吃")
		if events.size()!=1:continue
		var source:Dictionary=events[0]
		check(source.who==[sender,recipient] and "发现了" in source.detail and "打开" not in source.detail,"原始角色顺序和事件")
		var line:=Recall.opening(source,sender,recipient)
		print("MEAL_RECALL ",source.detail," | ",line)
		check(line==MEAL_LINES[sender],"留饭人未开盒回忆 "+sim.HEROES[sender])
		check(Recall.opening(source,recipient,sender)=="回家还有人惦记我吃饭。换我给你留一份吧。","反向仍是收饭人")
		var saved:Dictionary=str_to_var(var_to_str(bonds.save()))
		_next_day(sim)
		check(bonds.restore(saved) and Recall.opening(bonds.event(source.id),sender,recipient)==line,"跨日重读同一句")
		if sender==0:
			sim.days.tale.key="end"
			sim.days.purse.unlock()
			sim.minutes=740.
			for actor in sim.people:
				actor.auto=true
				actor.next_idle=sim.time+300.
			sim.select(sender)
			sim.people[recipient].p=sim.people[sender].p+Vector2(0.8,0)
			bonds.update(sim,1.3)
			var invite:Dictionary=bonds.invite
			check(invite.get("event")==source.id and invite.get("lead")==recipient,"次日由收饭人先开口")
			if not invite.is_empty():
				check(Recall.opening(source,invite.lead,invite.mate)=="回家还有人惦记我吃饭。换我给你留一份吧。","实际邀请的收饭人原句")
				check(bonds.swap(sim,source.id) and Recall.opening(source,invite.lead,invite.mate)==line,"换人后使用同一笔的留饭人原句")
			var old:=source.duplicate()
			old.detail="Bobo 回到家，打开饭盒。"
			check(Recall.opening(old,0,1)==UNKNOWN_MEAL,"旧发现文字不证实谁留饭")
			old.detail="Bobo 回到家，打开饭盒。 “Nobi，看到你留的胡萝卜浓汤了。谢谢。你也要记得好好吃饭。”"
			check(Recall.opening(old,0,1)==MEAL_LINES[0],"旧发现谢语明确双方，不追问开盒")
			old.detail="Bobo 吃完了Nobi留的胡萝卜浓汤。「谢谢你给我留饭！」"
			check(Recall.opening(old,0,1)==MEAL_LINES[0],"旧纸条饭明确两人")
			old.who=[1,0]
			check(Recall.opening(old,0,1)==UNKNOWN_MEAL and Recall.opening(old,1,0)==UNKNOWN_MEAL,"顺序矛盾双向回退")
			old.who=[]
			check(Recall.opening(old,1,0)==UNKNOWN_MEAL,"缺名单回退")

func _late_meal() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	_away(sim,2)
	var id:int=_cook(sim,Soup)
	sim.select(0)
	check(k.pack(sim,id,2,"留饭",0),"给外出的伙伴留饭")
	check(k.homecoming.waiting.size()==1 and k.homecoming.waiting[0].found==0,"外出留饭进入待发现")
	check(k.homecoming.waiting[0].left==Diary.day(sim),"留饭登记当天日期")
	check(k.left(id)==R.resolve(k.entries[id].plan).portions-1,"留饭预留一份")
	k.update(sim,0.1)
	check(k.homecoming.waiting[0].found==0,"人没回家不发现")
	check(k.entries[id].used==0 and k.packs.size()==1,"等待期间不动份数")
	var snap:Dictionary=k.save()
	check(snap.has("homecoming"),"留饭写进厨房存档")
	check(k.restore(str_to_var(var_to_str(snap))) and k.homecoming.waiting.size()==1,"带待发现留饭存读")
	_floor(sim,2,1)
	k.update(sim,0.1)
	check(k.homecoming.waiting[0].found==Diary.day(sim),"回家自动发现")
	check(_all_lines(sim).any(func(l):return l.kind=="留饭"),"发现写进家庭日记")
	check(k.homecoming._pause==3.,"发现后短暂停顿")
	for i in 4:k.update(sim,1.)
	check(k.entries[id].used==0 and k.packs.size()==1,"等待也不自动吃")
	sim.select(2)
	check(k.homecoming.hint(sim)=="有你的留饭","收礼人看到留饭提示")
	var words:String=k.homecoming.thanks(sim,k,k.packs[0])
	check(words!="" and words.contains(sim.HEROES[0]) and words.contains(Soup),"收礼人能读纸条")
	sim.select(0)
	check(k.homecoming.hint(sim)==sim.HEROES[2]+" 看到了","留饭人看到回执提示")
	sim.select(2)
	check(k.eat_pack(sim,0),"回家吃到留饭")
	check(k.packs.is_empty() and k.entries[id].used==1,"吃掉后份数入账")
	check(sim.dirty_dishes==1,"留饭记一只脏碗")
	check(k.homecoming.thanks(sim,k,{"box":"留饭","id":id,"who":2,"sender":0,"slot":0})=="","吃完没有纸条可读")
	check(k.homecoming.cards.size()==1,"吃完生成一张回礼")
	var card:Dictionary=k.homecoming.cards[0]
	check(card.who==2 and card.sender==0 and card.day==Diary.day(sim),"回礼记下当天两个人")
	check(not card.opened and not card.kept and card.title=="","回礼未拆未收藏")
	check(_all_lines(sim).any(func(l):return l.kind=="厨房"),"吃饭写进厨房日记")
	sim.select(0)
	check(k.homecoming.tomorrow(sim).contains("明天回家"),"吃完当天提示明天拆盒")
	check(k.homecoming.visible_cards(sim).is_empty() and not k.homecoming.open(sim,card),"当天不能拆盒")
	check(not k.homecoming.keep(sim,card) and not card.kept,"未拆不能收藏")
	_next_day(sim)
	sim.select(0)
	check(k.homecoming.awaiting_open(sim),"家里有等拆的饭盒")
	_away(sim,0)
	check(not k.homecoming.open(sim,card) and not card.opened,"留饭人不在家不能拆盒")
	_floor(sim,0,1)
	var wave:int=sim.days.wave
	check(k.homecoming.open(sim,card) and card.opened,"回家拆开回礼")
	check(sim.days.wave==wave+1,"拆盒翻一页")
	check(k.homecoming.open(sim,card) and sim.days.wave==wave+1,"重复打开不重复翻页")
	check(not k.homecoming.awaiting_open(sim),"拆后无待拆提示")
	sim.select(2)
	check(k.homecoming.visible_cards(sim).size()==1,"拆开后收礼人也能重读")
	var note:Dictionary=Thanks.page_text(sim,k.entries[card.id],card)
	check(note.heading in Thanks.HEADINGS,"回礼页有标题")
	check(note.food.contains(Soup),"回礼页写菜名")
	check(note.author==sim.HEROES[2] and note.sender==sim.HEROES[0],"回礼署名正确")
	sim.select(0)
	check(k.homecoming.keep(sim,card) and card.kept,"留饭人收藏回礼")
	check(k.homecoming.keep(sim,card) and not card.kept,"再点一次取消收藏")
	check(k.homecoming.keep(sim,card) and card.kept,"可再次收藏")
	sim.select(2)
	check(not k.homecoming.keep(sim,card) and card.kept,"只有留饭人能收藏")
	_away(sim,3)
	sim.select(0)
	var id2:int=_cook(sim,Soup)
	k.pack(sim,id2,3,"留饭",1)
	_floor(sim,3,1)
	sim.select(3)
	check(k.eat_pack(sim,0),"到家第一帧手动吃饭")
	check(k.homecoming.cards.size()==2,"手动吃也补上发现与回礼")
	check(k.homecoming.cards[0].who==3,"新回礼排最前")
	check(_all_lines(sim).any(func(l):return l.kind=="留饭" and sim.HEROES[3] in str(l.detail)),"手动吃补写发现日记")

func _hc_book() -> Dictionary:
	var plan:Dictionary=R.recipe("草莓奶油蛋糕")
	var entry:={"plan":plan.duplicate(true),"chef":0,"helper":-1,"title":"","cut":true,"used":4,"tasted":[0,2,3],"prints":[]}
	var waiting:={"id":0,"who":2,"sender":0,"slot":1,"left":20261224,"found":20261224}
	var pack:={"id":0,"who":2,"box":"留饭","slot":1,"sender":0}
	var card:={"id":0,"who":3,"sender":0,"slot":0,"left":20261223,"found":20261223,"day":20261224,"title":"","opened":true,"kept":false}
	return {"version":1,"entries":[entry],"packs":[pack],"favorites":{},
		"homecoming":{"waiting":[waiting],"cards":[card],"day":20261224,"seen":[2]}}

func _hc_many(count:int) -> Dictionary:
	var data:Dictionary=_hc_book()
	data.homecoming.cards=[]
	var entries:Array=[data.entries[0]]
	for spec in [[5],[5]]:
		var e:Dictionary=entries[0].duplicate(true)
		e.used=spec[0]
		e.tasted=[0,2]
		entries.append(e)
	data.entries=entries
	for i in count:
		var id:int=0 if i<4 else (1 if i<9 else 2)
		var day:int=20261201+i
		data.homecoming.cards.append({"id":id,"who":2,"sender":0,"slot":i%3,"left":day,"found":day,
			"day":day,"title":"","opened":true,"kept":true})
	return data

func _self_and_home() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var id:int=_cook(sim,Soup)
	sim.select(0)
	check(k.pack(sim,id,0,"留饭",0),"自留一格本身允许")
	check(k.homecoming.waiting.is_empty(),"自留不登记晚归")
	check(k.eat_pack(sim,0),"自己能吃自己的留饭")
	check(k.homecoming.cards.is_empty() and k.entries[id].used==1,"自留吃完不进回礼")
	sim.select(1)
	var id2:int=_cook(sim,Soup)
	check(k.pack(sim,id2,3,"留饭",0),"给在家伙伴装留饭")
	check(k.homecoming.waiting.is_empty(),"在家不登记晚归")
	sim.select(3)
	check(k.eat_pack(sim,0),"在家伙伴可吃自己的留饭")
	check(k.homecoming.cards.is_empty() and k.entries[id2].used==1,"在家留吃完无回礼")
	sim.select(0)
	check(k.homecoming.hint(sim)=="","没人晚归时生活页无提示")

func _reclaim() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	_away(sim,2)
	var id:int=_cook(sim,Soup)
	sim.select(0)
	k.pack(sim,id,2,"留饭",0)
	check(k.reclaim(sim,0),"发现前可取回")
	check(k.homecoming.waiting.is_empty() and k.packs.is_empty(),"取回撤销登记")
	_floor(sim,2,1)
	k.update(sim,0.1)
	check(k.homecoming.waiting.is_empty() and k.homecoming.cards.is_empty(),"已取回的饭不再发现")
	check(sim.days.bonds.history(0,2).is_empty(),"发现前取回没有回忆")
	_away(sim,2)
	k.pack(sim,id,2,"留饭",1)
	_floor(sim,2,1)
	k.update(sim,4.0)
	check(k.homecoming.waiting.size()==1 and k.homecoming.waiting[0].found>0,"重新留饭后正常发现")
	sim.select(0)
	check(k.reclaim(sim,0),"发现后仍可取回")
	check(k.homecoming.waiting.is_empty() and k.homecoming.cards.is_empty(),"发现后取回无回礼")
	var found:=sim.days.bonds.history(0,2)
	check(found.size()==1 and Recall.opening(found[0],0,2)==MEAL_LINES[0],"发现后取回只留发现回忆")
	sim.select(1)
	var id2:int=_cook(sim,Soup)
	check(k.pack(sim,id2,4,"兔耳盒",0),"给在家伙伴装便当")
	sim.select(2)
	check(not k.reclaim(sim,0),"他人便当不能取回")
	sim.select(4)
	_away(sim,4)
	check(not k.reclaim(sim,0),"远离厨房不能取回")
	_floor(sim,4,1)
	check(k.reclaim(sim,0),"本人回厨房可取回便当")

func _cross_day() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	_away(sim,2)
	var id:int=_cook(sim,Soup)
	sim.select(0)
	k.pack(sim,id,2,"留饭",0)
	_floor(sim,2,1)
	k.update(sim,0.1)
	var left_day:int=k.homecoming.waiting[0].found
	_next_day(sim)
	sim.select(2)
	check(k.eat_pack(sim,0),"留饭跨日仍能吃")
	var card:Dictionary=k.homecoming.cards[0]
	check(card.left==left_day and card.day==Diary.day(sim),"回礼记留饭日与吃掉日")
	_next_day(sim)
	sim.select(0)
	check(k.homecoming.visible_cards(sim).size()==1,"吃掉次日起可拆")
	_away(sim,3)
	sim.select(1)
	var id2:int=_cook(sim,Soup)
	k.pack(sim,id2,3,"留饭",0)
	_next_day(sim)
	_next_day(sim)
	k.update(sim,4.0)
	check(k.homecoming.waiting[0].found==0,"两天不回家不发现")
	_floor(sim,3,1)
	k.update(sim,4.0)
	check(k.homecoming.waiting[0].found==Diary.day(sim),"迟到回家仍发现")
	_away(sim,4)
	sim.select(3)
	var id3:int=_cook(sim,Soup)
	k.pack(sim,id3,4,"留饭",0)
	sim.people[4].zone=2
	k.update(sim,4.0)
	check(k.homecoming.waiting[1].found==Diary.day(sim),"二楼回家也算发现")
	sim.select(4)
	check(not k.eat_pack(sim,1),"二楼不能吃留饭")
	sim.people[4].zone=1
	check(k.eat_pack(sim,1),"一楼才能吃留饭")

func _daily_limit() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	_away(sim,1)
	_away(sim,2)
	var id:int=_cook(sim,Soup)
	sim.select(0)
	k.pack(sim,id,2,"留饭",0)
	sim.select(3)
	var id3:int=_cook(sim,Soup)
	k.pack(sim,id3,2,"留饭",1)
	_floor(sim,2,1)
	k.update(sim,0.1)
	check(k.homecoming.waiting.size()==1 and k.homecoming.waiting[0].sender==0,"同趟只发现第一格")
	check(k.homecoming.seen==[2],"当天回执记一次")
	k.update(sim,4.0)
	check(k.homecoming.waiting.size()==1,"其余格子不顺延发现")
	sim.select(2)
	check(k.eat_pack(sim,1),"被清掉的格子可手动吃")
	check(k.homecoming.cards.is_empty() and k.entries[id3].used==1,"手动吃不补回礼")
	check(k.eat_pack(sim,0),"第一格正常吃")
	check(k.homecoming.cards.size()==1,"第一格有回礼")
	check(_all_lines(sim).filter(func(l):return l.kind=="留饭").size()==1,"同趟只写一条发现日记")
	check(sim.days.bonds.history(0,2).filter(func(l):return l.kind=="留饭").size()==1,"多格不重复记回忆")
	var sim2 := _home()
	var k2 := sim2.days.kitchen
	_away(sim2,2)
	var idA:int=_cook(sim2,Soup)
	sim2.select(0)
	sim2.select(1)
	k2.pack(sim2,idA,2,"留饭",0)
	_floor(sim2,2,1)
	k2.update(sim2,0.1)
	check(k2.homecoming.waiting[0].found==Diary.day(sim2),"正向往返先发现")
	_away(sim2,1)
	sim2.select(2)
	var idB:int=_cook(sim2,Soup)
	k2.pack(sim2,idB,1,"留饭",0)
	_floor(sim2,1,1)
	k2.update(sim2,4.0)
	check(not k2.homecoming.waiting.any(func(r):return r.found==0),"反向同日被抑制")
	check(k2.homecoming.cards.is_empty(),"被抑制的格子暂无回礼")
	check(_all_lines(sim2).filter(func(l):return l.kind=="留饭").size()==1,"抑制不写日记")
	var first:=sim2.days.bonds.history(1,2).filter(func(l):return l.kind=="留饭")
	check(first.size()==1 and first[0].who==[1,2] and Recall.opening(first[0],1,2)==MEAL_LINES[1],"反向同日保留第一笔角色")
	sim2.select(1)
	check(k2.eat_pack(sim2,1),"被抑制的格子可手动吃")
	check(k2.homecoming.cards.is_empty() and k2.entries[idB].used==1,"抑制格吃完无回礼")
	sim2.select(2)
	check(k2.eat_pack(sim2,0),"正常格吃完")
	check(k2.homecoming.cards.size()==1,"正常格有回礼")
	var sim3 := _home()
	var k3 := sim3.days.kitchen
	_away(sim3,1)
	_away(sim3,2)
	var id5:int=_cook(sim3,"草莓奶油蛋糕")
	sim3.select(0)
	check(k3.cut(id5),"切分份餐")
	_away(sim3,1)
	_away(sim3,2)
	_away(sim3,3)
	_away(sim3,4)
	for pair in [[1,0],[2,0],[3,0],[4,0]]:
		check(k3.pack(sim3,id5,pair[0],"留饭",pair[1]),"留饭 0给%d"%pair[0])
	check(k3.pack(sim3,id5,1,"留饭",1),"第五格同日超出回执")
	for who in [1,2,3,4]:
		_floor(sim3,who,1)
	for i in 5:
		k3.update(sim3,4.0)
	check(k3.homecoming.seen.size()==4,"当天至多四次回执")
	check(k3.homecoming.waiting.size()==4 and not k3.homecoming.waiting.any(func(r):return r.found==0),"超额格子被清掉")
	check(_all_lines(sim3).filter(func(l):return l.kind=="留饭").size()==4,"日记只记四次发现")
	check(k3.homecoming.cards.is_empty(),"未吃无回礼")

func _quiet_guards() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	_away(sim,2)
	var id:int=_cook(sim,"草莓奶油蛋糕")
	sim.select(0)
	check(k.cut(id),"切分留饭菜")
	k.pack(sim,id,2,"留饭",0)
	_floor(sim,2,1)
	sim.story=1.
	k.update(sim,0.1)
	check(k.homecoming.waiting[0].found==0,"剧情演出中不发现")
	sim.story=0.
	sim.meeting=true
	k.update(sim,0.1)
	check(k.homecoming.waiting[0].found==0,"家庭会议中不发现")
	sim.meeting=false
	k.update(sim,0.1)
	check(k.homecoming.waiting[0].found==Diary.day(sim),"安静时正常发现")
	_away(sim,3)
	sim.select(0)
	k.pack(sim,id,3,"留饭",1)
	sim.days.night.active=0
	sim.days.night.elapsed=0.
	_floor(sim,3,1)
	k.update(sim,4.0)
	check(k.homecoming.waiting[1].found==0,"夜访演出中不发现")
	sim.days.night.active=-1
	sim.people[3].busy="睡觉"
	k.update(sim,4.0)
	check(k.homecoming.waiting[1].found==0,"睡觉时不发现")
	sim.people[3].busy=""
	sim.days.tale.key="coats"
	k.update(sim,4.0)
	check(k.homecoming.waiting[1].found==0,"剧本进行中不发现")
	sim.days.tale.away=true
	k.update(sim,4.0)
	check(k.homecoming.waiting[1].found==Diary.day(sim),"离队剧本不阻塞发现")
	_away(sim,4)
	sim.select(0)
	k.pack(sim,id,4,"留饭",2)
	sim.people[4].zone=1
	sim.people[4].stair=0.
	k.update(sim,4.0)
	check(k.homecoming.waiting[2].found==0,"上下楼途中不发现")
	sim.people[4].stair=-1.
	k.update(sim,0.)
	check(k.homecoming.waiting[2].found==0,"零步长不推进")
	k.update(sim,4.0)
	check(k.homecoming.waiting[2].found==Diary.day(sim),"空闲到家才发现")
	var sim4 := _home()
	var k4 := sim4.days.kitchen
	_away(sim4,1)
	_away(sim4,2)
	var idA:int=_cook(sim4,"草莓奶油蛋糕")
	sim4.select(0)
	check(k4.cut(idA),"切分两位留饭")
	k4.pack(sim4,idA,1,"留饭",0)
	check(k4.left(idA)>=1,"还有份数留第二格")
	k4.pack(sim4,idA,2,"留饭",0)
	_floor(sim4,1,1)
	_floor(sim4,2,1)
	k4.update(sim4,0.1)
	check(k4.homecoming.waiting[0].found>0 and k4.homecoming.waiting[1].found==0,"一次只处理一个到家")
	k4.update(sim4,4.0)
	check(k4.homecoming.waiting[1].found>0,"下一拍发现另一位")

func _month_loop() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	sim.month=12
	sim.date=1
	var kept_days:Array=[]
	var served := 0
	var soup_id:int=_cook(sim,"草莓奶油蛋糕")
	check(k.cut(soup_id),"第0天切分")
	for d in 35:
		var day:int=Diary.day(sim)
		var sender:int=d%5
		var who:int=(d+1)%5
		if d>0:
			var card:Dictionary=k.homecoming.cards[0]
			check(card.day<day,"第%d天有昨天的回礼"%d)
			sim.select(card.sender)
			if not card.opened:
				check(k.homecoming.open(sim,card),"第%d天拆昨天的回礼"%d)
			if d%2==1:
				var ok_keep:bool=k.homecoming.keep(sim,card)
				check(ok_keep or k.homecoming.cards.filter(func(c):return c.kept).size()>=12,"第%d天收藏尝试"%d)
				if ok_keep:kept_days.append(card.day)
		if d%5==0 and d>0:
			sim.select(sender)
			soup_id=_cook(sim,"草莓奶油蛋糕")
			check(k.cut(soup_id),"第%d天切分"%d)
		sim.select(sender)
		_away(sim,who)
		check(k.pack(sim,soup_id,who,"留饭",0),"第%d天留饭"%d)
		_floor(sim,who,1)
		k.update(sim,4.0)
		check(k.homecoming.waiting.size()==1 and k.homecoming.waiting[0].found==day,"第%d天回家发现"%d)
		sim.select(who)
		check(k.eat_pack(sim,0),"第%d天吃完"%d)
		served+=1
		check(k.homecoming.cards[0].day==day and k.homecoming.cards[0].who==who,"第%d天回礼最新"%d)
		check(k.homecoming.cards.size()==mini(d+1,24),"第%d天回礼页数"%d)
		check(sim.bag.money>=0,"第%d天余额不为负"%d)
		if day==20261231:
			_next_day(sim)
			check(Diary.day(sim)==20270101,"第%d天跨年翻日"%d)
			check(k.homecoming.cards.size()==mini(d+1,24) and k.homecoming.waiting.is_empty(),"跨年不重发")
			continue
		_next_day(sim)
	check(k.homecoming.cards.size()==24,"回礼页数封顶")
	check(k.homecoming.cards.filter(func(c):return c.kept).size()==12,"收藏恰好12张")
	check(kept_days.size()==12,"收藏尝试12次成功")
	for day in kept_days:
		check(k.homecoming.cards.any(func(c):return c.day==day and c.kept),"收藏页不被淘汰 %d"%day)
	sim.select(k.homecoming.cards[0].sender)
	check(k.homecoming.open(sim,k.homecoming.cards[0]),"最后一张回礼次日可拆")
	check(k.homecoming.cards.all(func(c):return c.opened),"全部回礼都已读")
	check(served==35,"35份全部吃完")
	var residue:int=0
	for i in k.entries.size():residue+=k.left(i)
	check(residue==0,"份数全部入账")
	check(sim.bag.money>=0,"预算未透支")

func _legacy_and_market() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	_away(sim,2)
	var id:int=_cook(sim,Soup)
	sim.select(0)
	k.pack(sim,id,2,"留饭",0)
	var data:Dictionary=k.save()
	data.erase("homecoming")
	check(k.restore(data),"旧厨房档无晚归记录可读")
	check(k.homecoming.waiting.is_empty() and k.packs.size()==1,"旧档恢复为无登记")
	_floor(sim,2,1)
	sim.select(2)
	check(k.eat_pack(sim,0),"旧档留饭仍能吃")
	check(k.homecoming.cards.is_empty(),"旧档吃饭不补发回礼")
	sim.select(0)
	var id2:int=_cook(sim,Soup)
	check(k.pack(sim,id2,1,"竹编盒",0),"装便当给在家伙伴")
	check(k.homecoming.waiting.is_empty() and k.homecoming.cards.is_empty(),"便当不进晚归流程")
	sim.select(1)
	_away(sim,1)
	check(not k.share_pack(sim,0,2) and k.packs.size()==1,"远处不能转交便当")
	_away(sim,2)
	sim.people[2].p=Vector2(58.3,-4.)
	check(k.share_pack(sim,0,2),"身边可以转交便当")
	check(k.favorites.get(2,-1)==id2 and k.entries[id2].tasted.has(2),"口味记给实际吃到的人")
	check(k.homecoming.cards.is_empty(),"转交不产生回礼")
	sim.select(0)
	var idc:int=_cook(sim,"草莓奶油蛋糕")
	check(k.cut(idc),"切开待售蛋糕")
	check(k.pack(sim,idc,3,"留饭",0),"留饭预留一格")
	var offer:Dictionary={}
	for o in k.market_items():
		if o.id==idc:offer=o
	check(not offer.is_empty() and offer.remaining==4 and not offer.whole,"集市排除装盒份数")
	check(k.sell(idc,2) and k.left(idc)==2,"集市只卖剩余份数")
	check(not k.sell(idc,3),"不能超卖")
	check(k.reclaim(sim,0),"取回留饭回到料理台")
	check(k.left(idc)==3 and k.sell(idc,3),"取回后可全部出售")
	var idw:int=_cook(sim,"草莓奶油蛋糕")
	check(k.cut(idw),"切分第二只")
	check(k.pack(sim,idw,4,"留饭",1),"蛋糕留饭一格")
	check(k.pack(sim,idw,3,"留饭",2),"蛋糕再留一格")
	var whole:Dictionary={}
	for o in k.market_items():
		if o.id==idw:whole=o
	check(not whole.whole and whole.remaining==3,"集市只看剩余三份")
	check(k.sell(idw,2) and k.left(idw)==1,"先卖两份")
	check(k.reclaim(sim,0),"取回一格留饭")
	check(k.left(idw)==2 and k.sell(idw,2),"取回后卖完剩余")
	sim.select(4)
	sim.select(3)
	check(k.eat_pack(sim,0) and k.entries[idw].used==5,"最后预留仍能吃且守恒")
	check(k.homecoming.cards.is_empty(),"在家预留吃完无回礼")
	check(k.restore(str_to_var(var_to_str(k.save()))),"便当、偏爱与集市状态存读")

class Host extends ScrollContainer:
	var sim:Sim
	var phone := false
	var content := VBoxContainer.new()
	var menu
	var kitchen_menu
	var daily
	var game := {}
	var page := ""
	var destination := ""
	var portable := false
	var bold:Font = Folio.RoundFace
	var regular:Font = Folio.RoundFace
	func build(source:Sim,touch:bool) -> void:
		sim=source
		phone=touch
		menu=Menu.new()
		kitchen_menu=menu
		daily=Daily.new()
		game={"sim":sim,"near_name":"客厅","celebrate":Callable(self,"_noop"),
			"after":{"go":Callable(self,"_noop")}}
		size=Vector2(420,540)
		horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		add_child(content)
	func _noop(_x=0) -> void: pass
	func button(parent:Node,words:String,action:Callable,_active:bool,pt:int=0) -> Button:
		var b := Button.new()
		b.text=words
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		parent.add_child(b)
		b.pressed.connect(action)
		return b
	func label(parent:Node,words:String,pt:int,color:String) -> Label:
		var l := Label.new()
		l.text=words
		l.add_theme_font_size_override("font_size",pt)
		l.add_theme_color_override("font_color",Color(color))
		parent.add_child(l)
		return l
	func style(color:String,radius:int) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color=Color(color)
		s.set_corner_radius_all(radius)
		s.set_border_width_all(0)
		return s
	func bar(parent:Node) -> HBoxContainer:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",4)
		parent.add_child(row)
		return row
	func show_page(where:String) -> void:
		page=where
		destination=where
		rebuild()
	func travel(place:String) -> void:
		destination=place
	func rebuild() -> void:
		for c in content.get_children():
			content.remove_child(c)
			c.queue_free()
		if portable:menu.packed_page(self)
		else:menu.page(self)
	func find_button(prefix:String) -> Button:
		for b in content.find_children("*","Button",true,false):
			if b.text.begins_with(prefix):return b
		return null

func _click_at(b:Button,item:String) -> void:
	var center:Vector2=b.get_global_rect().get_center()
	check(Rect2(Vector2.ZERO,Vector2(root.size)).has_point(center),item+" 屏内位置")
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=center
		click.global_position=center
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click,true)
		await process_frame
	await process_frame

func _touch_at(b:Button,item:String) -> bool:
	var center:Vector2=b.get_global_rect().get_center()
	var hit:=[false]
	b.pressed.connect(func():hit[0]=true)
	for down in [true,false]:
		var tap:=InputEventScreenTouch.new()
		tap.index=2
		tap.position=center
		tap.pressed=down
		root.push_input(tap,true)
		await process_frame
	await process_frame
	check(hit[0],item+" 触控可按下并触发")
	return hit[0]

func _clear(host) -> void:
	for c in host.content.get_children():
		host.content.remove_child(c)
		c.queue_free()

func _ui_flow() -> void:
	root.size=Vector2i(480,800)
	var sim := _home()
	var k := sim.days.kitchen
	_away(sim,2)
	var id:int=_cook(sim,Soup)
	sim.select(0)
	k.pack(sim,id,2,"留饭",0)
	var ui:Host=Host.new()
	root.add_child(ui)
	ui.build(sim,false)
	ui.daily.ui=ui
	ui.daily.sim=sim
	await process_frame
	await process_frame
	ui.daily._today()
	await process_frame
	check(ui.find_button("晚归的那份饭")==null,"未发现前生活页无晚归提示行")
	_floor(sim,2,1)
	k.update(sim,0.1)
	var hint:String=k.home_hint(sim)
	check(hint!="","发现后生活提示非空")
	_clear(ui)
	ui.daily._today()
	await process_frame
	var late:Button=ui.find_button("晚归的那份饭")
	check(late!=null,"生活页出现晚归提示行")
	if late!=null:
		for l in late.find_children("*","Label",true,false):
			check(l.text==hint,"提示行带详情 "+hint)
		await _click_at(late,"真实点击晚归提示行")
	check(ui.page=="家庭厨房" and ui.menu.screen=="饭盒","提示行进入饭盒页")
	check(ui.find_button("放回料理台")!=null and ui.find_button("吃这一份")==null,"留饭人视角可取回不可吃")
	sim.select(2)
	ui.menu.open_boxes(ui)
	await process_frame
	var eat:Button=ui.find_button("吃这一份")
	check(eat!=null and not eat.disabled,"收礼人在一楼可点吃")
	var note_label := false
	for l in ui.content.find_children("*","Label",true,false):
		if "发现" in l.text and Soup in l.text and sim.HEROES[0] in l.text and sim.HEROES[2] in l.text and "打开饭盒" not in l.text:note_label=true
	check(note_label and k.packs.size()==1 and k.entries[id].used==0 and k.homecoming.cards.is_empty(),"旧饭盒只展示实际发现，未领用")
	if eat!=null and not eat.disabled:eat.pressed.emit()
	await process_frame
	check(k.packs.is_empty() and k.homecoming.cards.size()==1,"饭盒页真实吃完留饭")
	check(ui.menu.message!="","饭后给出结果文字")
	_next_day(sim)
	_next_day(sim)
	sim.select(0)
	ui.menu.open_boxes(ui)
	await process_frame
	var open_b:Button=ui.find_button("打开饭盒")
	check(open_b!=null,"次日在饭盒页出现回礼")
	if open_b!=null:await _click_at(open_b,"真实点击打开饭盒")
	await process_frame
	check(ui.menu.screen=="回礼","进入回礼页")
	var texts:Array=[]
	for l in ui.content.find_children("*","Label",true,false):
		texts.append(str(l.text))
	check(texts.any(func(t):return t.contains(sim.HEROES[0])),"回礼页署名含留饭人")
	check(texts.any(func(t):return t.contains(sim.HEROES[2])),"回礼页署名含收礼人")
	check(texts.any(func(t):return t.contains(Soup)),"回礼页写菜名")
	check(texts.any(func(t):return t in Thanks.HEADINGS),"回礼页有标题")
	var keep_b:Button=ui.find_button("收藏这张")
	check(keep_b!=null,"回礼页可收藏")
	if keep_b!=null:keep_b.pressed.emit()
	await process_frame
	check(k.homecoming.cards[0].kept,"收藏生效")
	var only:Button=ui.find_button("只看收藏")
	check(only!=null,"收藏视图入口出现")
	if only!=null:
		only.pressed.emit()
		await process_frame
		var all_b:Button=ui.find_button("全部回礼")
		check(all_b!=null,"只看收藏可见")
		if all_b!=null:all_b.pressed.emit()
		await process_frame
	var back_b:Button=ui.find_button("返回饭盒")
	check(back_b!=null,"可返回饭盒")
	if back_b!=null:
		back_b.pressed.emit()
		await process_frame
	check(ui.menu.screen=="饭盒","回到饭盒页")
	check(ui.find_button("饭盒里的回礼")!=null,"饭盒页有翻看回礼入口")
	_clear(ui)
	ui.daily._today()
	await process_frame
	check(ui.find_button("晚归的那份饭")==null,"拆盒后生活页无晚归提示行")
	sim.select(1)
	var idb:int=_cook(sim,Soup)
	k.pack(sim,idb,1,"兔耳盒",0)
	_away(sim,1)
	var ui2:Host=Host.new()
	root.add_child(ui2)
	ui2.build(sim,true)
	ui2.size=Vector2(640,550)
	ui2.portable=true
	ui2.rebuild()
	await process_frame
	await process_frame
	var peat:Button=ui2.find_button("吃这一份")
	check(peat!=null and not peat.disabled,"户外便当可吃")
	if peat!=null and not peat.disabled:
		if not await _touch_at(peat,"触控吃便当"):
			peat.pressed.emit()
	await process_frame
	check(k.packs.is_empty() and k.entries[idb].used==1,"触控吃完随身便当")
	check(sim.dirty_dishes==1,"便当不记脏碗")
	check(sim.done.has("吃饭"),"便当计一次吃饭")

func _note_variants() -> void:
	var sim:=_home()
	var k:=sim.days.kitchen
	var id:=_cook(sim,Soup)
	var entry:Dictionary=k.entries[id]
	var seen:={}
	for who in 5:
		for sender in 5:
			if who==sender:continue
			var row:={"who":who,"sender":sender,"slot":1,"title":"","place":"冰箱"}
			var find:=Thanks.found(sim,entry,row)
			check(Thanks.FIND[who] in find and "打开" not in find and Soup in find,"只发现本人那格 "+sim.HEROES[who])
			var ate:=Thanks.eaten(sim,entry,row)
			check(Thanks.ATE[who] in ate and "冰箱" in ate and "空盒" not in ate,"吃一格回应 "+sim.HEROES[who])
			var kinds:={}
			for day in [20261229,20261230,20261231]:
				row.day=day
				var note:=Thanks.page_text(sim,entry,row)
				kinds[note.heading]=true
				check(note.author==sim.HEROES[who] and note.sender==sim.HEROES[sender] and note.food==Soup,"实际署名和菜名")
				check(Thanks._note(who,sender) in note.body and "空盒" not in note.body and "昨晚" not in note.body,"短笺只指这份饭")
				check(note==Thanks.page_text(sim,entry,row.duplicate(true)),"重读内容稳定")
				if note.heading==Thanks.HEADINGS[2]:seen[who]=note.body
			check(kinds.size()==3,"保留便条、菜单和故事")
	check("笑" in seen[0] and "数" in seen[1] and "两行" in seen[2] and "拍" in seen[3] and "张罗" in seen[4],"五种人物故事")
	var bibi:={"who":2,"sender":0,"slot":0,"place":"餐桌"}
	entry.tasted.append(2)
	check(k.prefer(id,2) and "读心" in Thanks.eaten(sim,entry,bibi),"已知偏爱才触发读心")

func _sealed_meal() -> void:
	var sim:=_home()
	var k:=sim.days.kitchen
	_away(sim,3)
	var id:=_cook(sim,Soup)
	var stock:Dictionary=sim.bag.dump()
	var dishes:int=sim.dirty_dishes
	check(k.pack_meal(sim,[{"id":id,"slot":1}],3,"留饭","餐桌",2),"实际预留左格")
	var point:Array=sim.Plan.PLACES["餐桌"]
	_floor(sim,3,1)
	sim.people[3].p=Vector2(point[1],point[2])
	k.update(sim,4.)
	var parcel:Dictionary=k.packs[0]
	var sealed:Dictionary=k.save()
	check(k.homecoming.waiting[0].unsealed==0 and k.entries[id].used==0 and k.homecoming.cards.is_empty(),"回家走近未开未吃未回信")
	sim.select(1)
	check(not k.open_leave(sim,parcel) and not k.eat_pack(sim,0) and not k.reclaim(sim,0) and k.save()==sealed,"旁人不能开、吃或收回")
	sim.select(3)
	check(not k.eat_pack(sim,0) and k.save()==sealed,"本人不能跳过开盒")
	_next_day(sim)
	check(k.restore(str_to_var(var_to_str(sealed))) and k.save()==sealed,"未开跨日重读")
	check(not k.open_leave(sim,parcel),"旧引用不能代开新档")
	parcel=k.packs[0]
	check(k.open_leave(sim,parcel) and k.homecoming.waiting[0].unsealed==Diary.day(sim),"本人确实在餐桌旁开盒")
	var opened:Dictionary=k.save()
	check(not k.open_leave(sim,parcel) and k.save()==opened and k.homecoming.cards.is_empty(),"重复开盒无谢意和回礼")
	check(sim.days.bonds.history(0,3).is_empty(),"纸条饭只开未吃没有回忆")
	sim.select(0)
	check(not k.reclaim(sim,0) and k.save()==opened,"已开不能收回")
	sim.select(3)
	check(k.restore(str_to_var(var_to_str(opened))) and k.save()==opened,"开盖状态重读")
	check(k.eat_pack(sim,0) and not k.eat_pack(sim,0),"只领用一份")
	check(k.entries[id].used==1 and k.entries[id].tasted==[3] and k.packs.is_empty() and k.homecoming.waiting.is_empty(),"仅实际领取人试吃")
	check(sim.dirty_dishes==dishes+1 and sim.bag.dump()==stock,"只增一只脏碗，不再扣料")
	var thanks:=_all_lines(sim).filter(func(l):return l.kind=="留饭")
	var meals:=sim.days.bonds.history(0,3)
	check(meals.size()==1 and thanks.size()==1 and meals[0].detail==thanks[0].detail and Recall.opening(meals[0],0,3)==MEAL_LINES[0],"实际吃一格后回忆对应同一笔纸条饭")
	check(thanks.size()==1 and thanks[0].who==[0,3] and Soup in thanks[0].detail and "餐桌" in thanks[0].detail and "这么贴心，害我都舍不得逗你了。" in thanks[0].detail,"一条谢意对应两人、地点、菜和吃后回应")
	check(k.homecoming.cards.size()==1 and k.homecoming.cards[0].slot==1 and k.homecoming.cards[0].sender==0 and k.homecoming.cards[0].who==3,"一张左格回信")
	var eaten:Dictionary=k.save()
	check(k.restore(str_to_var(var_to_str(eaten))) and k.save()==eaten,"用餐后重读不增发")
	_next_day(sim)
	var card:Dictionary=k.homecoming.cards[0]
	check(not k.homecoming.open(sim,card) and k.homecoming.visible_cards(sim).is_empty(),"作者不能先拆")
	sim.select(0)
	check(k.homecoming.open(sim,card) and k.homecoming.keep(sim,card),"本人拆信收藏")
	var note:=Thanks.page_text(sim,k.entries[id],card)
	var saved:Dictionary=k.save()
	check(k.restore(str_to_var(var_to_str(saved))) and k.save()==saved,"拆信收藏重读")
	sim.select(3)
	check(k.homecoming.visible_cards(sim,true).size()==1 and not k.homecoming.keep(sim,k.homecoming.cards[0]),"作者能回看，不能改收藏")
	check(Thanks.page_text(sim,k.entries[id],k.homecoming.cards[0])==note and "空盒" not in note.body,"同一张文字稳定，未推断空盒")

func _save_load() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	_away(sim,2)
	var id:int=_cook(sim,Soup)
	sim.select(0)
	k.pack(sim,id,2,"留饭",0)
	_floor(sim,2,1)
	k.update(sim,0.1)
	sim.select(2)
	k.eat_pack(sim,0)
	var snap:Dictionary=k.save()
	check(k.restore(str_to_var(var_to_str(snap))) and k.save()==snap,"留饭与回礼完整往返")
	check(k.homecoming.cards.size()==1 and k.homecoming.waiting.is_empty(),"读档保留回礼并清理待发现")
	var family:Dictionary=sim.days.save()
	check(sim.days.restore(str_to_var(var_to_str(family))),"家庭档往返")
	var k2 := sim.days.kitchen
	check(k2.homecoming.cards.size()==1 and k2.homecoming.cards[0].id==id,"家庭档带回晚归回礼")
	var no_kitchen:Dictionary=str_to_var(var_to_str(sim.days.save()))
	no_kitchen.erase("kitchen")
	check(sim.days.restore(no_kitchen) and sim.days.kitchen.entries.is_empty()
		and sim.days.kitchen.homecoming.waiting.is_empty() and sim.days.kitchen.homecoming.cards.is_empty(),
		"缺厨房的家庭档从空白开始")
	_bad_hc()

func _bad_hc() -> void:
	var kb := Book.new()
	var good:Dictionary=_hc_book()
	check(kb.restore(good.duplicate(true)),"构造的晚归档合法")
	var cases:Array=[]
	var d:Dictionary
	d=good.duplicate(true); d.homecoming.cards[0].kept=true; d.homecoming.cards[0].opened=false
	cases.append(["收藏页必须先拆开",d])
	d=good.duplicate(true); d.homecoming.waiting[0].found=20261225
	cases.append(["待发现日期越过当天",d])
	d=good.duplicate(true); d.homecoming.seen=[]
	cases.append(["当天缺回执",d])
	d=good.duplicate(true); d.homecoming.seen=[12]
	cases.append(["回执不能是自己",d])
	d=good.duplicate(true); d.homecoming.seen=[7]
	cases.append(["同日反向伙伴不重发",d])
	d=good.duplicate(true); d.homecoming.seen=[1,2,3,4,0]
	cases.append(["回执一天至多四条",d])
	d=good.duplicate(true)
	var rows:Array=[]
	for i in 16:rows.append(d.homecoming.waiting[0].duplicate(true))
	d.homecoming.waiting=rows
	cases.append(["待发现至多15格",d])
	d=good.duplicate(true)
	var many:Array=[]
	for i in 25:many.append(d.homecoming.cards[0].duplicate(true))
	d.homecoming.cards=many
	cases.append(["回礼至多24张",d])
	d=good.duplicate(true); d.homecoming.cards.append(d.homecoming.cards[0].duplicate(true))
	cases.append(["同对同日只有一张回礼",d])
	d=good.duplicate(true); d.homecoming.cards[0].title="一二三四五六七八九十一二三四五六七"
	cases.append(["题名限十六字",d])
	d=good.duplicate(true); d.homecoming.cards[0].day=20261222
	cases.append(["回礼不能先吃后留",d])
	d=good.duplicate(true); d.entries[0].used=0
	cases.append(["回礼必须有真实的一餐",d])
	d=good.duplicate(true); d.favorites={1:0}
	cases.append(["偏爱需先试吃",d])
	cases.append(["收藏至多12张",_hc_many(13)])
	var before:Dictionary=kb.save()
	for c in cases:
		check(not kb.restore(c[1].duplicate(true)) and kb.save()==before,"坏档拒绝且原样保留 "+c[0])
	check(kb.restore(_hc_many(12)),"12张收藏合法")
