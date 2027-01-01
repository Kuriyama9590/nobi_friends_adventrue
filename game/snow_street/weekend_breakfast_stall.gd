extends RefCounted
## N03 两只一起开早餐铺。只在周末上午复用集市摊车和现有厨房成品，不碰备菜与留饭。
const START := 9*60
const END := 12*60
const MAX_ORDERS := 2
const MAX_PRICE := 120

# 只存 Neon NC043 正式回执原句，不下放给其他场合，也不补写新对白。
const PARTNER_LINES := [
	["咳，明明是我先伸的爪！", "盘子转顺了，回头分我吃！"],
	["慢些，咱俩倒像在抢糖。", "替你转过来了，怕你抢输。"],
	["差点撞上，还说我总走神？", "记着你顺手，我不止会看书。"],
	["别动呀，刚那表情真想拍！", "早转好啦，今天饶你不拍！"],
	["别小看我，这盘我够得着！", "稳稳转正，这回一步到位！"],
]
const REGULAR_LINES := [
	"今早一看是你俩，准还是这道！",
	"还是你俩，还是这口热乎的呀！",
]

var day := 0
var turn := 0
var sold := 0
var revenue := 0
var active := false
var cart := -1
var owner := -1
var helper := -1
var dish_key := ""
var dish_label := ""
var dish_flavor := ""
var dish_price := 0
var stage := 0
var practice := false
var credited := false
var line_turn := -1
var pairs:Dictionary = {}
var visits:Dictionary = {}

func _blank() -> Dictionary:
	return {"version":1,"day":0,"turn":0,"sold":0,"revenue":0,"active":false,
		"cart":-1,"owner":-1,"helper":-1,"dish_key":"","dish_label":"","dish_flavor":"",
		"dish_price":0,"stage":0,"practice":false,"credited":false,"line_turn":-1,
		"pairs":{},"visits":{}}

func save() -> Dictionary:
	var data:=_blank()
	data.day=day
	data.turn=turn
	data.sold=sold
	data.revenue=revenue
	data.active=active
	data.cart=cart
	data.owner=owner
	data.helper=helper
	data.dish_key=dish_key
	data.dish_label=dish_label
	data.dish_flavor=dish_flavor
	data.dish_price=dish_price
	data.stage=stage
	data.practice=practice
	data.credited=credited
	data.line_turn=line_turn
	data.pairs=pairs.duplicate()
	data.visits=visits.duplicate(true)
	return data

static func window(market,sim) -> bool:
	return bool(market.daytime(sim)) and sim.minutes>=START and sim.minutes<END

func _roll_day(market,sim) -> void:
	if active:
		return
	var today:int=int(market.date(sim))
	if day==today:
		return
	day=today
	turn=0
	sold=0
	revenue=0

func finished_today(market,sim) -> bool:
	_roll_day(market,sim)
	return turn>=MAX_ORDERS

func partners(market,sim) -> Array:
	var out:Array=[]
	for who in market.Pantry.CHARACTER_COUNT:
		if who==sim.selected:
			continue
		if sim.nearby(sim.selected,who) and sim.people[who].busy=="":
			out.append(who)
	return out

func dishes(market,sim) -> Array:
	var out:Array=[]
	for row in market.goods(sim):
		if row.get("source","")=="k" and int(row.get("remaining",0))>0:
			out.append(row)
	return out

func dish_row(market,sim) -> Dictionary:
	if dish_key=="":
		return {}
	var row:Dictionary=market.find_row(market.goods(sim),dish_key)
	if row.is_empty() or row.get("source","")!="k" or int(row.get("remaining",0))<1:
		return {}
	return row

func pair_key() -> String:
	if owner<0 or helper<0 or owner==helper:
		return ""
	return "%d:%d"%[mini(owner,helper),maxi(owner,helper)]

func _ready_error(market,sim) -> bool:
	if not active:
		market._fail("早餐铺还没开张。")
		return false
	if not window(market,sim):
		market._fail("早餐铺只在周末上午九点到十二点前营业。")
		return false
	if sim.selected!=owner:
		market._fail("先换回早餐铺摊主，再继续合作。")
		return false
	if market.cart!=cart or market.spot(sim)!=cart:
		market._fail("请摊主回到早餐铺摊前。")
		return false
	if helper<0 or helper>=5 or helper==owner:
		market._fail("今天的早餐搭档不在。")
		return false
	if not sim.nearby(owner,helper) or sim.people[helper].busy!="":
		market._fail("搭档暂时不在摊前，先等对方回来。")
		return false
	return true

func ready(market,sim) -> bool:
	if not active or not window(market,sim):
		return false
	if sim.selected!=owner or market.cart!=cart or market.spot(sim)!=cart:
		return false
	if helper<0 or helper>=5 or helper==owner:
		return false
	return sim.nearby(owner,helper) and sim.people[helper].busy==""

func greeter() -> int:
	return owner if turn%2==0 else helper

func plater() -> int:
	return helper if turn%2==0 else owner

func open(market,sim,index:int,mate:int,key:String) -> bool:
	if active:
		return market._fail("早餐铺已经开张了。")
	if not window(market,sim):
		return market._fail("早餐铺只在周末上午九点到十二点前开张。")
	if index not in range(4) or market.spot(sim)!=index:
		return market._fail("请先到摊车前再开早餐铺。")
	if market.cart>=0:
		return market._fail("先把原来的摊位收好。")
	var today:int=int(market.date(sim))
	var fresh_market:bool=market.day!=today
	if (0 if day!=today else turn)>=MAX_ORDERS:
		return market._fail("今天的早餐铺已经接待完两位客人啦。")
	if mate not in partners(market,sim):
		return market._fail("选一位在身边、有空的伙伴一起开早餐铺。")
	var row:Dictionary=market.find_row(dishes(market,sim),key)
	if row.is_empty():
		return market._fail("先准备一道厨房里真实可卖的成品早餐。")
	_roll_day(market,sim)
	if fresh_market:
		market.day=today
		market.turn=0
		market.sold=0
		market.revenue=0
	active=true
	cart=index
	owner=sim.selected
	helper=mate
	dish_key=key
	dish_label=str(row.label)
	dish_flavor=str(row.flavor)
	dish_price=int(row.suggested)
	stage=0
	practice=int(pairs.get(pair_key(),0))>0
	credited=false
	line_turn=-1
	market.cart=cart
	market.owner=owner
	market.helper=helper
	market.destination=-1
	market.traveler=-1
	market.shelf=[{"key":dish_key,"label":dish_label,"price":dish_price}]
	market.greeted=false
	market.ticket=""
	return market._change(sim,"早餐铺开张啦。%s 和 %s 一起守上午，最多接待两位客人。"%[
		sim.HEROES[owner],sim.HEROES[helper]])

func customer(market,offset:=0) -> Dictionary:
	if not active or offset<0 or turn+offset>=MAX_ORDERS:
		return {}
	var index:int=posmod(day+turn+offset,market.GUESTS.size())
	return {"index":index,"guest":market.GUESTS[index],"kind":market.WANTS[index],
		"wish":market.TIPS[index],"favorite":""}

func greet(market,sim) -> bool:
	if not _ready_error(market,sim):
		return false
	if stage!=0 or turn>=MAX_ORDERS:
		return market._fail("先完成眼前这一单，或收摊休息。")
	if dish_row(market,sim).is_empty():
		return market._fail("这道早餐已经售罄或库存变了，先收摊核对吧。")
	var guest:Dictionary=customer(market)
	if guest.is_empty():
		return market._fail("今天的客人已经接待完了。")
	stage=1
	market.greeted=true
	return market._change(sim,"%s 来到早餐铺前，%s 先上前招呼。"%[
		guest.guest,sim.HEROES[greeter()]])

func plate(market,sim) -> bool:
	if not _ready_error(market,sim):
		return false
	if stage!=1 or turn>=MAX_ORDERS:
		return market._fail("先招呼客人，再一起摆盘。")
	if dish_row(market,sim).is_empty():
		return market._fail("这道早餐已经售罄或库存变了，先收摊核对吧。")
	line_turn=turn
	stage=2
	market.greeted=true
	return market._change(sim,"%s 和 %s 一起把早餐装盘，等摊主确认找零。"%[
		sim.HEROES[owner],sim.HEROES[helper]])

func partner_line() -> String:
	if not active or stage!=2 or helper not in range(5) or line_turn!=turn:
		return ""
	return str(PARTNER_LINES[helper][1 if practice else 0])

func regular_line(guest:String) -> String:
	if not active or stage not in [1,2] or guest=="" or dish_flavor=="" or pair_key()=="":
		return ""
	var record:Dictionary=visits.get(guest,{})
	if record.is_empty() or str(record.get("pair",""))!=pair_key() or str(record.get("dish",""))!=dish_flavor:
		return ""
	var count:int=int(record.get("count",0))
	if count<=0:
		return ""
	return str(REGULAR_LINES[1 if count>=2 else 0])

func reject(market,sim) -> bool:
	if not _ready_error(market,sim):
		return false
	if turn>=MAX_ORDERS or stage not in [0,1,2]:
		return market._fail("这一单已经结束，或该收摊了。")
	var guest:Dictionary=customer(market)
	if guest.is_empty():
		return market._fail("摊前没有正在接待的客人。")
	turn+=1
	stage=3 if turn>=MAX_ORDERS else 0
	market.greeted=false
	market.ticket=""
	_refresh_offer(market,sim)
	return market._change(sim,"%s 这次没有买，早餐一份没少。"%guest.guest)

func change_due() -> int:
	return -1 if dish_price<=0 else (10-dish_price%10)%10

func checkout(market,sim,change:int) -> bool:
	if not _ready_error(market,sim):
		return false
	if stage!=2 or turn>=MAX_ORDERS:
		return market._fail("先和搭档摆好盘，再由摊主确认找零。")
	if change!=change_due():
		return market._fail("找给客人的萝卜币数目不对，再数一遍吧。")
	var row:Dictionary=dish_row(market,sim)
	if row.is_empty() or str(row.flavor)!=dish_flavor:
		return market._fail("这道早餐已经售罄或做法变了，钱和库存都没有动。")
	if int(row.suggested)!=dish_price:
		return market._fail("这道早餐的卖价变了，先收摊重新核对吧。")
	if sim.bag.money>9223372036854775807-dish_price:
		return market._fail("钱包放不下，暂时不能成交。")
	var guest:Dictionary=customer(market)
	if guest.is_empty():
		return market._fail("今天的客人已经接待完了。")
	var heard_partner:String=partner_line()
	var heard_regular:String=regular_line(str(guest.guest))
	var ok:bool=sim.days.kitchen.sell(int(row.id),1)
	if not ok:
		return market._fail("没能取出这份早餐，萝卜币和库存都没有动。")
	sim.bag.money+=dish_price
	var count:int=1
	var old:Dictionary=visits.get(str(guest.guest),{})
	if not old.is_empty() and str(old.get("pair",""))==pair_key() and str(old.get("dish",""))==dish_flavor:
		count=int(old.get("count",0))+1
	visits[str(guest.guest)]={"pair":pair_key(),"dish":dish_flavor,"count":count}
	if not credited:
		pairs[pair_key()]=int(pairs.get(pair_key(),0))+1
		credited=true
	turn+=1
	sold+=1
	revenue+=dish_price
	stage=3 if turn>=MAX_ORDERS else 0
	market.greeted=false
	market.ticket=""
	_refresh_offer(market,sim)
	var words:String="%s 买了%s，收到 %d 枚萝卜币。"%[guest.guest,dish_label,dish_price]
	if heard_regular!="":
		words+="「%s」"%heard_regular
	if heard_partner!="":
		words+="「%s」"%heard_partner
	sim.days.diary.record(sim,"集市",[owner,helper],words)
	return market._change(sim,words)

func _refresh_offer(market,sim) -> void:
	market.shelf=[]
	if not active:
		return
	var row:Dictionary=dish_row(market,sim)
	if not row.is_empty():
		dish_label=str(row.label)
		market.shelf=[{"key":dish_key,"label":dish_label,"price":dish_price}]

func close(market,sim,reason:="早餐铺收摊啦") -> bool:
	if not active:
		return market._fail("早餐铺已经收好了。")
	var old_owner:=owner
	var old_helper:=helper
	var words:String="%s  卖出 %d 份，收入 %d 枚萝卜币。余货留在原处。"%[reason,sold,revenue]
	if old_owner in range(5) and old_helper in range(5):
		sim.days.diary.record(sim,"集市",[old_owner,old_helper],words)
	active=false
	stage=0
	cart=-1
	owner=-1
	helper=-1
	dish_key=""
	dish_label=""
	dish_flavor=""
	dish_price=0
	practice=false
	credited=false
	line_turn=-1
	market.cart=-1
	market.owner=-1
	market.helper=-1
	market.shelf=[]
	market.greeted=false
	market.ticket=""
	market.destination=-1
	market.traveler=-1
	return market._change(sim,words)

func update(market,sim) -> void:
	var today:int=int(market.date(sim))
	if active:
		if day!=today:
			close(market,sim,"第二天开始了，早餐铺收摊啦")
			_roll_day(market,sim)
		elif not window(market,sim):
			close(market,sim,"早餐时段结束了，早餐铺收摊啦")
	else:
		_roll_day(market,sim)

func _valid_pair_key(key:String) -> bool:
	var parts:PackedStringArray=key.split(":")
	if parts.size()!=2:
		return false
	for part in parts:
		if part=="" or str(int(part))!=part:
			return false
	var a:=int(parts[0])
	var b:=int(parts[1])
	return a in range(5) and b in range(5) and a<b

func _valid_dish_key(key:String) -> bool:
	var parts:PackedStringArray=key.split(":")
	if parts.size()!=3 or parts[0]!="k" or parts[2] not in ["0","1"]:
		return false
	return parts[1]!="" and str(int(parts[1]))==parts[1] and int(parts[1])>=0

func restore(data:Dictionary) -> bool:
	var template:Dictionary=_blank()
	var d:Dictionary=template if data.is_empty() else data
	if d.size()!=template.size():
		return false
	for key in template:
		if not d.has(key) or typeof(d[key])!=typeof(template[key]):
			return false
	if d.version!=1 or d.day<0 or d.turn<0 or d.turn>MAX_ORDERS:
		return false
	if d.sold<0 or d.sold>d.turn or d.revenue<d.sold or d.revenue>d.sold*MAX_PRICE:
		return false
	if d.day==0 and (d.turn>0 or d.sold>0 or d.revenue>0 or not d.pairs.is_empty() or not d.visits.is_empty()):
		return false
	if d.active:
		if d.day<=0:
			return false
		if d.cart not in range(4) or d.owner not in range(5) or d.helper not in range(5) or d.owner==d.helper:
			return false
		if not _valid_dish_key(d.dish_key) or d.dish_label.is_empty() or d.dish_label.length()>96:
			return false
		if d.dish_flavor.is_empty() or d.dish_flavor.length()>80 or d.dish_price<1 or d.dish_price>MAX_PRICE:
			return false
		if d.stage not in range(4) or d.line_turn<-1 or d.line_turn>=MAX_ORDERS or d.line_turn>d.turn:
			return false
		if (d.stage==2)!=(d.line_turn==d.turn):
			return false
		if d.turn>=MAX_ORDERS and d.stage!=3:
			return false
		if d.turn<MAX_ORDERS and d.stage==3:
			return false
		if d.credited and (d.sold<1 or d.turn<1 or not d.pairs.has("%d:%d"%[mini(d.owner,d.helper),maxi(d.owner,d.helper)])):
			return false
	else:
		if d.cart!=-1 or d.owner!=-1 or d.helper!=-1 or d.dish_key!="" or d.dish_label!="" \
				or d.dish_flavor!="" or d.dish_price!=0 or d.stage!=0 or d.practice or d.credited or d.line_turn!=-1:
			return false
	var next_pairs:Dictionary={}
	for key_variant in d.pairs:
		if not key_variant is String or not _valid_pair_key(key_variant):
			return false
		var value:Variant=d.pairs[key_variant]
		if not value is int or value<1 or value>1000000:
			return false
		next_pairs[key_variant]=value
	var next_visits:Dictionary={}
	for guest_variant in d.visits:
		if not guest_variant is String or guest_variant.is_empty() or guest_variant.length()>24:
			return false
		var record:Variant=d.visits[guest_variant]
		if not record is Dictionary or record.size()!=3 or not record.has_all(["pair","dish","count"]):
			return false
		if not record.pair is String or not _valid_pair_key(record.pair):
			return false
		if not record.dish is String or record.dish.is_empty() or record.dish.length()>80:
			return false
		if not record.count is int or record.count<1 or record.count>1000000:
			return false
		next_visits[guest_variant]={"pair":record.pair,"dish":record.dish,"count":record.count}
	day=d.day
	turn=d.turn
	sold=d.sold
	revenue=d.revenue
	active=d.active
	cart=d.cart
	owner=d.owner
	helper=d.helper
	dish_key=d.dish_key
	dish_label=d.dish_label
	dish_flavor=d.dish_flavor
	dish_price=d.dish_price
	stage=d.stage
	practice=d.practice
	credited=d.credited
	line_turn=d.line_turn
	pairs=next_pairs
	visits=next_visits
	return true
