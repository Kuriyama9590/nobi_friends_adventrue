extends RefCounted
## 玄关木插袋。信和单据均只用游戏日期，离线不计时，不补发每日任务。
const Diary=preload("res://snow_street/family_diary.gd")
const Ledger=preload("res://snow_street/errands.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Travel=preload("res://snow_street/travel_post.gd")
const STAND:=Vector2(11.13,12.72)
const PARCELS:=[
	["一锅暖汤",{"胡萝卜":2,"牛奶":1}],
	["草莓蛋糕篮",{"草莓":2,"鸡蛋":2,"面粉":2,"牛奶":1,"奶油":1,"黄油":1}],
	["海苔便当盒",{"海苔":2,"米饭":2,"鸡蛋":2}],
	["山里的晚餐",{"蘑菇":2,"南瓜":1,"玉米":1,"番茄":1}],
	["下午茶小包",{"苹果":2,"茶叶":2,"肉桂":1,"浓可可":1}],
	["顺路带的早餐",{"燕麦":1,"牛奶":2,"草莓":2}],
]
const PARTY:=["厨房","野餐","玩水","合奏","菜园","玩雪","集市","合影","围桌","手工"]
const NOTES:=[
	["还好你也在。我本来想再说一句的。嗯……下回还一起去吧。","牛奶"],
	["你的那一份放在最上面。拆的时候轻一点，别压坏了。","草莓"],
	["我把那天夹在了书里。翻到这一页，我就知道该叫上谁啦。","茶叶"],
	["猜猜是谁送的？信封上那四个爪印不算提示。好啦，是我！","苹果"],
	["把两根胡萝卜排好队送过去了。记得开门，队长要先进去。","胡萝卜"],
]
const REPLY:=["下次再一起玩","也请你来家里吃饭"]
const MAX_ON_WAY:=6
const HISTORY:=24
const LAST_ID:=2147483647
const LETTER_FIELDS:=["id","date","type","sender","owner","detail","opened","reply","favourite"]
var letters:Array=[]
var serial:=0
var error:=""

static func enabled(sim)->bool:
	return sim.days.purse.unlocked and not sim.days.tale.active()

static func near(sim)->bool:
	var a:Dictionary=sim.actor()
	return enabled(sim) and a.zone==1 and a.stair<0. and a.p.distance_to(STAND)<1.06

static func price(index:int)->int:
	if index not in range(PARCELS.size()):return 0
	var total:=0
	var pack:Dictionary=PARCELS[index][1]
	for name in pack:
		total+=int(Catalog.BASICS.get(name,Catalog.KITCHEN_ORDER.get(name,0)))*int(pack[name])
	return total

func quote(sim,index:int)->int:
	var amount:=price(index)
	if amount>0 and Travel.wednesday(Diary.day(sim)) and Travel.collected(self,index):
		return maxi(1,amount-2)
	return amount

static func description(items:Dictionary)->String:
	var line:=PackedStringArray()
	for k in items:line.append(k+" ×"+str(items[k]))
	return "、".join(line)

static func sender(sim,row:Dictionary)->String:
	match row.type:
		"travel":return "旅行商人 · "+Travel.TITLES[row.sender]
		"parcel":return PARCELS[row.sender][0]
		"buddy":return sim.HEROES[row.sender]
		_:return Ledger.name_of(row.sender)

static func body(sim,row:Dictionary)->String:
	match row.type:
		"travel":
			var entry:Dictionary=sim.days.kitchen.entries[row.detail.to_int()]
			var dish:String=Travel.Recipes.resolve(entry.plan).dish
			return "谢谢 "+sim.HEROES[row.owner]+" 的"+dish+"！\n"+Travel.LINES[row.sender]
		"parcel":return "按订货单装好了。拆开就替你放进冰箱。"
		"buddy":return "给 "+sim.HEROES[row.owner]+"\n"+NOTES[row.sender][0]+"\n\n那天的事  ·  "+row.detail
		_:
			match row.detail:
				"雪灯桥苹果":return "回去路上咬了一口苹果。咔嚓那一声，桥上好像又亮了一盏灯。"
				"街角歇脚处茶叶":return "茶已经泡上啦。我留了一罐最香的，下次过来坐一坐吧。"
				"灯笼广场":return "广场上的灯笼挂好了。最小的那一盏，正好照亮回家的路。"
			return sim.days.REPLIES[row.sender]

static func goods(sim,row:Dictionary)->Dictionary:
	match row.type:
		"parcel","travel":return PARCELS[row.sender][1].duplicate()
		"buddy":return {NOTES[row.sender][1]:2 if row.sender==4 else 1}
		_:return {sim.days.TASTES[row.sender].gift:1}

func _fail(s:String)->bool:
	error=s
	return false

func _mark(sim,line:String)->bool:
	error=""
	sim.days.wave+=1
	sim.dirt=true
	sim.say(line)
	return true

func _add(sim,type:String,from:Variant,who:int,note:String="")->void:
	if serial>=LAST_ID:return
	serial+=1
	letters.push_front({"id":serial,"date":Diary.day(sim),"type":type,"sender":from,"owner":who,"detail":note.left(120),"opened":false,"reply":-1,"favourite":false})
	sim.days.wave+=1
	sim.dirt=true

func thanks(sim,who:int,job:Dictionary)->void:
	var person:String=job.who
	if person not in Ledger.NEIGHBORS or person not in sim.days.ledger.history:return
	if letters.any(func(l):return l.type=="neighbour" and l.sender==person):return
	var special:String=job.place+job.item
	_add(sim,"neighbour",person,who,special if special in ["雪灯桥苹果","街角歇脚处茶叶","灯笼广场"] else "")

func remember(sim,kind:String,who:Array,detail:String)->void:
	if not enabled(sim) or kind not in PARTY or who.size()<2 or not Diary._valid_people(who):return
	# 只有一起参与过的两只会互留纸条。一位伙伴只寄一次，不让信箱变成签到表。
	var owner:int=sim.selected if sim.selected in who else who[0]
	for i in who:
		if i==owner or letters.any(func(l):return l.type=="buddy" and l.sender==i):continue
		_add(sim,"buddy",i,owner,detail)
		return

func order(sim,index:int,expected:=-1)->bool:
	if not enabled(sim) or index not in range(PARCELS.size()):return _fail("这份目录还没开放。")
	if serial>=LAST_ID:return _fail("信袋编号已满，暂时不能订货。")
	if not Travel.Calendar.next_day(Diary.day(sim)):return _fail("已到日历最后一天，无法安排次日送达。")
	if letters.filter(func(l):return not l.opened and l.type=="parcel").size()>=MAX_ON_WAY:return _fail("先回玄关拆几件包裹吧。")
	var cost:=quote(sim,index)
	if expected>=0 and cost!=expected:return _fail("订价有变化，看看今天的价格再决定吧。")
	if sim.bag.money<cost:return _fail("还差 %d 枚萝卜币。"%(cost-sim.bag.money))
	sim.bag.money-=cost
	_add(sim,"parcel",index,sim.selected)
	return _mark(sim,"订好了，明天送到玄关。")

func find(id:int)->Dictionary:
	for row in letters:
		if row.id==id:return row
	return {}

func unread(sim)->int:
	var count:=0
	var today:=Diary.day(sim)
	for row in letters:
		if not row.opened and row.date<today:count+=1
	return count

func open(sim,id:int)->bool:
	var row:=find(id)
	if not near(sim):return _fail("到玄关的信袋前拆开吧。")
	if row.is_empty() or row.opened:return _fail("这份已经收下啦。")
	if row.date>=Diary.day(sim):return _fail("明天才能送到。")
	var items:=goods(sim,row)
	if not sim.bag.receive_parcel(items):return _fail(sim.bag.error)
	row.opened=true
	var line:=("拆开了" if row.type=="parcel" else "收到了"+sender(sim,row)+"的信，带来")+"「"+(sender(sim,row) if row.type=="parcel" else description(items))+"」。"
	if row.type=="travel":line="收到了《"+Travel.TITLES[row.sender]+"》明信片和"+PARCELS[row.sender][0]+"。"
	sim.days.diary.record(sim,"信箱",[sim.selected],line)
	var old:=letters.filter(func(l):return l.type=="parcel" and l.opened)
	if old.size()>HISTORY:letters.erase(old.back())
	return _mark(sim,"已放进冰箱  ·  "+description(items))

func respond(sim,id:int,choice:int)->bool:
	var row:=find(id)
	if not enabled(sim) or row.is_empty() or not row.opened or row.type in ["parcel","travel"] or choice not in [0,1]:return _fail("先把信读完吧。")
	if row.reply>=0:return _fail("回信已经寄出了。")
	if choice==1:
		if row.type!="neighbour":return _fail("伙伴就在家里呀。")
		if sim.days.guest!="" and sim.days.guest!=row.sender:return _fail("还有一位客人要来，先留好这封信。")
		if not sim.days.invite(row.sender):return _fail("先和这位邻居打声招呼。")
	row.reply=choice
	var line:String="给"+sender(sim,row)+"写了回信，"+REPLY[choice]+"。"
	sim.days.diary.record(sim,"回信",[sim.selected],line)
	return _mark(sim,"回信寄好了。" if choice==0 else sender(sim,row)+"答应来吃饭啦！")

func pin(sim,id:int)->bool:
	var row:=find(id)
	if not enabled(sim) or row.is_empty() or not row.opened or row.type=="parcel":return false
	row.favourite=not row.favourite
	return _mark(sim,"收进纪念夹了。" if row.favourite else "放回信袋里了。")

func save()->Dictionary:
	return {"version":1,"serial":serial,"letters":letters.duplicate(true)}

func restore(data:Dictionary)->bool:
	if data.size()!=3 or not data.get("version") is int or data.version!=1 or not data.get("serial") is int or data.serial<0 or data.serial>LAST_ID:return false
	if not data.get("letters") is Array or data.letters.size()>HISTORY+MAX_ON_WAY+11+Travel.TITLES.size():return false
	var last:int=data.serial+1
	var seen:=[]
	var routes:=[]
	var dates:=[]
	var waiting:=0
	var old:=0
	for row in data.letters:
		if not row is Dictionary or row.size()!=LETTER_FIELDS.size() or not row.has_all(LETTER_FIELDS):return false
		if not row.id is int or row.id<1 or row.id>=last or not Diary._date_ok(row.date):return false
		last=row.id
		if not row.owner is int or row.owner not in range(5) or not row.detail is String or row.detail.length()>120:return false
		if not row.opened is bool or not row.favourite is bool or not row.reply is int or row.reply not in [-1,0,1]:return false
		if not row.opened and (row.reply!=-1 or row.favourite):return false
		match row.type:
			"travel":
				if not Travel.valid_letter(row,routes,dates):return false
			"parcel":
				if not row.sender is int or row.sender not in range(PARCELS.size()) or row.detail!="" or row.reply!=-1 or row.favourite:return false
				if row.opened:old+=1
				else:waiting+=1
			"buddy":
				if not row.sender is int or row.sender not in range(5) or row.sender==row.owner or row.sender in seen or row.detail.is_empty() or row.reply==1:return false
				seen.append(row.sender)
			"neighbour":
				if not row.sender is String or row.sender not in Ledger.NEIGHBORS or row.sender in seen:return false
				if row.detail!="" and row.detail!={"花栗鼠":"雪灯桥苹果","大熊猫":"街角歇脚处茶叶","三花猫":"灯笼广场"}.get(row.sender):return false
				seen.append(row.sender)
			_:return false
	if waiting>MAX_ON_WAY or old>HISTORY:return false
	serial=data.serial
	letters=data.letters.duplicate(true)
	error=""
	return true
