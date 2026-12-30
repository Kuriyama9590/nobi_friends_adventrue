extends RefCounted
## 只登记装盒时尚未到家的伙伴。份数仍由厨房的 packs 和 entries 管理。
const Diary=preload("res://snow_street/family_diary.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Words=preload("res://snow_street/kitchen_thanks.gd")
const DAILY_LIMIT:=4
const CARD_LIMIT:=24
const KEEP_LIMIT:=12
const PLACES:=["餐桌","冰箱"]
const PAPERS:=["回来啦？先坐下吃点吧。","这一份特意给你留的。","慢慢吃，等你讲今天的事。"]
var waiting:Array=[]
var cards:Array=[]
var seen_day:=0
var seen:Array=[]
var _pause:=0.

static func home(person:Dictionary)->bool:
	return person.zone in [1,2]

static func _same(row:Dictionary,parcel:Dictionary)->bool:
	return parcel.box=="留饭" and row.id==parcel.id and row.who==parcel.who and row.sender==parcel.sender and row.slot==parcel.slot

func _match(parcel:Dictionary)->Dictionary:
	if parcel.box=="留饭":
		for row in waiting:
			if _same(row,parcel):return row
	return {}

func leave(sim,parcel:Dictionary,paper:=-1)->void:
	if parcel.box!="留饭" or parcel.who==parcel.sender or home(sim.people[parcel.who]):return
	var row:={"id":parcel.id,"who":parcel.who,"sender":parcel.sender,"slot":parcel.slot,
		"left":Diary.day(sim),"found":0}
	if parcel.has("place"):
		row.paper=paper
		row.unsealed=0
	waiting.append(row)

# 近身范围与生活页访问冰箱、餐桌一致。进屋、走近或看菜单都不代开。
static func near(sim,place:String)->bool:
	if place not in PLACES:return false
	var point:Array=sim.Plan.PLACES[place]
	var actor:Dictionary=sim.actor()
	return actor.zone==point[0] and actor.p.distance_to(Vector2(point[1],point[2]))<2.8

func late_error(sim,parcel:Dictionary,action:String)->String:
	var row:=_match(parcel)
	if not row.has("paper"):return "这份留饭已经收走了。"
	if action=="取回":
		if parcel.sender!=sim.selected:return "只有留饭的人能取回。"
		if row.unsealed!=0:return "盒子已经打开，留给对方慢慢吃吧。"
	else:
		if parcel.who!=sim.selected:return "这是留给别人的。"
		if not near(sim,parcel.place):return "到一楼的%s旁再%s吧。"%[parcel.place,action]
		if action=="开盒" and row.unsealed!=0:return "已经打开了。"
		if action=="吃饭" and row.unsealed==0:return "先亲手打开饭盒吧。"
	if not _ready(sim.actor()) or _quiet(sim):return "等手头的事忙完再来吧。"
	if Diary.day(sim)<maxi(row.left,row.unsealed):return "留饭的日期还没到。"
	return ""

func _unseal(sim,parcel:Dictionary)->void:
	var row:=_match(parcel)
	row.unsealed=Diary.day(sim)
	sim.days.wave+=1
	sim.note("%s 在%s旁打开饭盒，%s 写着「%s」"%[
		sim.HEROES[row.who],parcel.place,sim.HEROES[row.sender],PAPERS[row.paper]])

func forget(parcel:Dictionary)->void:
	var row:=_match(parcel)
	if not row.is_empty():waiting.erase(row)

static func _pair(row:Dictionary)->int:
	return mini(row.who,row.sender)*5+maxi(row.who,row.sender)

static func _limited(codes:Array,code:int)->bool:
	# 每人每天道谢一次，同一对伙伴交换位置也不会重复触发。
	for other in codes:
		if other%5==code%5 or other==(code%5)*5+floori(code/5.):return true
	return codes.size()>=DAILY_LIMIT

static func _ready(person:Dictionary)->bool:
	return home(person) and person.stair<0. and person.busy==""

static func _quiet(sim)->bool:
	return sim.story>0. or sim.meeting or sim.days.night.playing() or (sim.days.tale.active() and not sim.days.tale.away)

func _discover(sim,book,row:Dictionary)->bool:
	# 自动发现由 update 等到空闲。手动吃饭已经通过 eat_pack 的归属和一楼限制。
	if not home(sim.people[row.who]):return false
	var day:=Diary.day(sim)
	if day<row.left or day<seen_day:return false
	var code:int=row.sender*5+row.who
	if day!=seen_day:
		seen_day=day
		seen.clear()
	if _limited(seen,code):
		# 同次回家发现多格时只为第一格留故事。其余仍是可吃、可取回的普通留饭。
		waiting.erase(row)
		return false
	row.found=day
	# 同一趟进门只发现一次，临近午夜时也不让剩下的格子顺延成第二天的事件。
	# 有纸条的各格要等本人吃完才结算。旧盒的自动发现不能抹掉它们的归属。
	waiting=waiting.filter(func(other):return other.has("paper") or other.who!=row.who or other.found!=0)
	seen.append(code)
	var words:=Words.found(sim,book.entries[row.id],row)
	# 不改当前对白、行动队列或选中角色。家庭日记同时刷新生活页的饭盒提示。
	sim.days.diary.record(sim,"留饭",[row.sender,row.who],words.replace("\n"," "))
	_pause=3.
	return true

func update(sim,book,dt:float)->void:
	if dt<=0.:return
	_pause=maxf(0.,_pause-dt)
	if waiting.is_empty() or _pause>0. or _quiet(sim):return
	for row in waiting:
		if row.has("paper") or row.found!=0 or not _ready(sim.people[row.who]):continue
		# 每次只处理一个到家事件，避免几个伙伴同帧把日记挤满。
		_discover(sim,book,row)
		return

func thanks(sim,book,parcel:Dictionary)->String:
	var row:=_match(parcel)
	if row.is_empty() or row.found==0 or sim.selected not in [row.sender,row.who]:return ""
	if row.found>Diary.day(sim):return ""
	return Words.found(sim,book.entries[row.id],row)

func eaten(sim,book,parcel:Dictionary)->void:
	var row:=_match(parcel)
	if row.is_empty():return
	# 有纸条的格子由本人开盒。旧盒自动发现占用的日记名额不能代替新格的用餐。
	if row.has("paper"):
		if row.unsealed==0 or sim.selected!=row.who or book.packs.any(func(p):return _same(row,p)):return
		row.found=row.unsealed
	elif row.found==0:_discover(sim,book,row)
	waiting.erase(row)
	var day:=Diary.day(sim)
	if row.found==0 or day<row.found:return
	for card in cards:
		if card.day==day and _pair(card)==_pair(row):return
	# 同一对每天一张，保留真正吃到的第一格。纸条仍按编号重现。
	var note:=row.duplicate()
	if row.has("paper"):
		note.erase("unsealed")
		note.place=parcel.place
		var words:String="%s 吃完了%s留的%s。「谢谢你给我留饭！」"%[
			sim.HEROES[row.who],sim.HEROES[row.sender],Recipes.resolve(book.entries[row.id].plan).dish]
		sim.days.diary.record(sim,"留饭",[row.sender,row.who],words)
	note.day=day
	note.title=book.entries[row.id].title
	note.opened=false
	note.kept=false
	cards.push_front(note)
	if cards.size()>CARD_LIMIT:
		# 先腾出已读普通页，收藏页不会被淘汰。
		var remove:=-1
		for i in range(cards.size()-1,0,-1):
			if cards[i].kept:continue
			if remove<0:remove=i
			if cards[i].opened:
				remove=i
				break
		cards.remove_at(remove)

func _available(sim,card:Dictionary)->bool:
	if Diary.day(sim)<=card.day:return false
	if card.opened:return sim.selected in [card.sender,card.who]
	return sim.selected==card.sender and home(sim.actor())

func visible_cards(sim,stars_only:=false)->Array:
	var result:=[]
	for card in cards:
		if _available(sim,card) and (not stars_only or card.kept):result.append(card)
	return result

func _owned(sim,card:Dictionary)->bool:
	for actual in cards:
		if is_same(actual,card):return _available(sim,actual)
	return false

func open(sim,card:Dictionary)->bool:
	if not _owned(sim,card):return false
	if not card.opened:
		card.opened=true
		sim.days.wave+=1
	return true

func keep(sim,card:Dictionary)->bool:
	if not _owned(sim,card) or not card.opened or card.sender!=sim.selected:return false
	if not card.kept and cards.filter(func(c):return c.kept).size()>=KEEP_LIMIT:return false
	card.kept=not card.kept
	sim.days.wave+=1
	return true

func tomorrow(sim)->String:
	var today:=Diary.day(sim)
	for card in cards:
		if card.day!=today:continue
		if sim.selected==card.sender:
			return "%s 吃完了那份饭。明天回家，再来看看饭盒吧。"%sim.HEROES[card.who]
		if sim.selected==card.who:
			return "这份饭吃完了。明天让 %s 回家看看饭盒吧。"%sim.HEROES[card.sender]
	return ""

func awaiting_open(sim)->bool:
	var today:=Diary.day(sim)
	for card in cards:
		if not card.opened and card.sender==sim.selected and card.day<today:return true
	return false

func hint(sim)->String:
	var day:=Diary.day(sim)
	for row in waiting:
		if row.has("paper") and row.left<=day and row.who==sim.selected and home(sim.actor()):
			return "有你的留饭" if row.unsealed==0 else "饭盒打开了"
		if row.found>0 and row.found<=day and row.who==sim.selected and home(sim.actor()):
			return "有你的留饭"
	for card in cards:
		if card.sender==sim.selected and not card.opened and day>card.day:
			return "盒里有回礼" if home(sim.actor()) else "回家看看饭盒"
	for row in waiting:
		if row.found>0 and row.found<=day and row.sender==sim.selected:
			return sim.HEROES[row.who]+" 看到了"
	return ""

func save()->Dictionary:
	if waiting.is_empty() and cards.is_empty() and seen_day==0:return {}
	return {"waiting":waiting.duplicate(true),"cards":cards.duplicate(true),"day":seen_day,"seen":seen.duplicate()}

static func _valid_row(row:Variant,entries:Array)->bool:
	if not row is Dictionary:return false
	for key in ["id","who","sender","slot","left","found"]:
		if not row.get(key) is int:return false
	if row.id<0 or row.id>=entries.size() or row.slot not in range(3):return false
	if row.who not in range(5) or row.sender not in range(5) or row.who==row.sender:return false
	if not Diary._date_ok(row.left):return false
	return row.found==0 or (Diary._date_ok(row.found) and row.found>=row.left)

static func _valid_paper(row:Dictionary)->bool:
	return row.get("paper") is int and row.paper in range(PAPERS.size())

func restore(data:Dictionary,entries:Array,packs:Array)->bool:
	if data.is_empty():return not packs.any(func(p):return p.has("place"))
	if data.size()!=4 or not data.get("waiting") is Array or not data.get("cards") is Array or not data.get("seen") is Array or not data.get("day") is int:return false
	if data.waiting.size()>15 or data.cards.size()>CARD_LIMIT or data.seen.size()>DAILY_LIMIT:return false
	if data.day!=0 and not Diary._date_ok(data.day):return false
	if (data.day==0)!=data.seen.is_empty():return false
	var codes:=[]
	for code in data.seen:
		if not code is int or code<0 or code>=25 or floori(code/5.)==code%5 or _limited(codes,code):return false
		codes.append(code)
	var slots:={}
	var arrivals:={}
	var pairs:={}
	var served:={}
	var kept:=0
	for row in data.waiting+data.cards:
		if not _valid_row(row,entries):return false
		# 新回信的 found 是本人开盒日，不是旧流程的自动发现日。
		if row.found==0 or row.has("place"):continue
		var code:int=row.sender*5+row.who
		if row.found>data.day or (row.found==data.day and code not in codes):return false
		var on_day:Array=arrivals.get(row.found,[])
		if _limited(on_day,code):return false
		on_day.append(code)
		arrivals[row.found]=on_day
	for row in data.waiting:
		var index:=packs.find_custom(func(p):return _same(row,p))
		if index<0:return false
		if packs[index].has("place"):
			if row.size()!=8 or row.found!=0 or not _valid_paper(row):return false
			if not row.get("unsealed") is int or (row.unsealed!=0 and (not Diary._date_ok(row.unsealed) or row.unsealed<row.left)):return false
		elif row.size()!=6:return false
		var slot:int=row.who*3+row.slot
		if slots.has(slot):return false
		slots[slot]=true
	for parcel in packs:
		if parcel.has("place") and not slots.has(parcel.who*3+parcel.slot):return false
	for card in data.cards:
		if card.has("place"):
			if card.size()!=12 or card.place not in PLACES or not _valid_paper(card):return false
		elif card.size()!=10:return false
		if not Diary._date_ok(card.get("day")) or card.found==0 or card.day<card.found:return false
		if not card.get("opened") is bool or not card.get("kept") is bool or (card.kept and not card.opened):return false
		if not card.get("title") is String or card.title.length()>16 or "\n" in card.title or "\r" in card.title or "\t" in card.title:return false
		var entry:Dictionary=entries[card.id]
		if card.who not in entry.tasted or Recipes.resolve(entry.plan).dish in [Recipes.DARK,Recipes.SUNKEN]:return false
		var key:int=card.day*25+_pair(card)
		if pairs.has(key):return false
		pairs[key]=true
		served[card.id]=served.get(card.id,0)+1
		if served[card.id]>entry.used:return false
		if card.kept:kept+=1
	if kept>KEEP_LIMIT:return false
	waiting=data.waiting.duplicate(true)
	cards=data.cards.duplicate(true)
	seen_day=data.day
	seen=codes
	return true
