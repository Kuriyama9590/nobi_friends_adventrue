extends RefCounted
## 上架只保存报价，不转移物品。打包后仍可反悔，找零正确才从原账本扣实物。
const Catalog = preload("res://snow_street/shop_catalog.gd")
const Recipes = preload("res://snow_street/kitchen_recipes.gd")
const Pantry = preload("res://snow_street/pantry.gd")
const Breakfast = preload("res://snow_street/weekend_breakfast_stall.gd")
const X := [-19.35,-16.65,-9.2,-6.55]
const HOURS := [9,17]
const CLOTH := ["莓红格","松叶绿","蜂蜜黄"]
const SIGNS := ["五只小铺","今天新鲜","手心礼物"]
const JOBS := ["帮忙打包","帮忙找零"]
const GUESTS := ["阿栗","小枫","花卷","布丁","松果","阿竹"]
const WANTS := ["料理","蔬果","手作","蛋糕","料理","蔬果"]
const TIPS := ["想带一份热乎的午饭。","给家里挑些新鲜的。","有适合送人的小礼物吗？","今天想和家人分蛋糕。","路上吃点什么好呢？","想挑点回去做晚饭。"]
# 商品键使用数组下标，已经摆上货架的旧货不能换编号。
const PRODUCE := ["胡萝卜","草莓","苹果","茶叶"]
# 熟客自己家的配比。名字写在纸条上，实际仍用厨房原有的做法、库存和成品。
const CARDS := {
	"阿栗":["松子南瓜粥","煮汤",{"米饭":1,"南瓜":2,"松子":1},"慢炖",
		"南瓜煮到快认不出样子，再撒几颗松子。","咦，你也把松子留到最后才放！"],
	"小枫":["橘子苹果茶","热饮",{"苹果":1,"蜜橘":1,"茶叶":1},"慢煮",
		"半个橘子放进茶里，剩下半个边等边吃。","我刚闻到橘子香，就知道是哪一壶了。"],
	"花卷":["苹果奶酪口袋","拌装",{"麦穗吐司":1,"苹果":1,"奶酪":1},"切丁",
		"苹果切成小丁，和奶酪一起藏进吐司里。","咬到苹果丁了！再给我包一张餐巾吧。"],
	"布丁":["方方苹果蛋糕","烘烤",Recipes.BASE,"金黄",
		"苹果做夹心，四个角各摆一块。这样谁都分得到。","有苹果的角角，今天我要留给奶奶。"],
	"松果":["核桃雪花酥饼","压模",{"面粉":2,"黄油":1,"核桃仁":1},"雪花",
		"核桃压碎再揉进面里，雪花尖就不会断啦。","六个尖都是好的，我得捧着走。"],
	"阿竹":["双菇汤面","煮汤",{"意面":1,"香菇":1,"蘑菇":1,"白菜":1},"留块",
		"香菇煮汤，蘑菇留片，最后下两片白菜。","我家的汤面！这次换我坐下来等开饭了。"]
}
const CAP := 6
const LIMIT := 3
const MAX_PRICE := 120
var day := 0
var cart := -1
var owner := -1
var helper := -1
var job := 0
var cloth := 0
var sign_id := 0
var turn := 0
var sold := 0
var revenue := 0
var shelf:Array = []
var regulars:Dictionary = {}
var recipe_cards:Dictionary = {}
var greeted := false
var ticket := ""
var error := ""
var message := ""
var revision := 0
var destination := -1
var traveler := -1
var breakfast := Breakfast.new()

static func date(sim) -> int:
	return sim.year*10000+sim.month*100+sim.date

static func _stamp(key:int) -> int:
	return Time.get_unix_time_from_datetime_dict({"year":floori(key/10000.),"month":floori(key/100.)%100,"day":key%100})

static func weekday(sim) -> int:
	return (floori(_stamp(date(sim))/86400.)+4)%7

static func daytime(sim) -> bool:
	return sim.minutes>=HOURS[0]*60 and sim.minutes<HOURS[1]*60 and weekday(sim) in [0,6] and not sim.days.tale.active()

static func landing(index:int) -> Vector2:
	return Vector2(X[index],-45.) if index in range(4) else Vector2.INF

static func suggested(sim) -> int:
	var serial:=floori(_stamp(date(sim))/86400.)
	return posmod(floori((serial+5)/7.)*2+int(weekday(sim)==0),4)

static func _near(actor:Dictionary) -> int:
	if actor.zone!=0 or absf(actor.p.y+45.)>=1.17:return -1
	for i in X.size():
		if absf(actor.p.x-X[i])<1.261:return i
	return -1

static func spot(sim) -> int:
	var index:=_near(sim.actor())
	return index if index>=0 and daytime(sim) else -1

## 普通经过仍可看近景。只有主动前往或已开张的那辆车使用 F 管摊。
static func shortcut(sim) -> bool:
	var m=sim.days.market
	var here:=spot(sim)
	return here>=0 and (here==m.cart or (here==m.destination and m.traveler==sim.selected))

func travel(sim,index:int) -> bool:
	if index not in range(4) or not daytime(sim):return false
	var returning_breakfast:bool=breakfast.active
	if breakfast.active:
		if index!=breakfast.cart:return _fail("早餐铺正在营业，先收摊或回到原摊。")
	elif not available(sim):return false
	if sim.meeting or sim.story>0.:
		sim.say("等大家忙完，再去摆摊吧。")
		return false
	# 先让整队追加成功，再登记快捷入口。满载不能覆盖原行程或留下假目的地。
	if not sim.order(0,landing(index),"周末集市 · %d 号摊"%(index+1),true):return false
	if not returning_breakfast:
		destination=index
		traveler=sim.selected
	return true

func _fail(words:String) -> bool:
	error=words
	return false

func _change(sim,words:String) -> bool:
	error=""
	message=words
	revision+=1
	sim.days.wave+=1
	sim.say(words)
	return true

func _log(sim,words:String) -> void:
	var who:Array=[owner]
	if assisting(sim):who.append(helper)
	sim.days.diary.record(sim,"集市",who,words)

func assisting(sim) -> bool:
	return cart>=0 and helper in range(5) and sim.nearby(owner,helper) and sim.people[helper].busy==""

func _clear_stall() -> void:
	cart=-1
	destination=-1
	traveler=-1
	owner=-1
	helper=-1
	shelf=[]
	greeted=false
	ticket=""

func _close(sim,reason:String) -> bool:
	var words:="%s  今天卖出 %d 份，收入 %d 枚萝卜币。余货留在原处。"%[reason,sold,revenue]
	_log(sim,words)
	_clear_stall()
	return _change(sim,words)

func update(sim,_dt:float) -> void:
	if destination>=0 and (traveler!=sim.selected or not daytime(sim) or (sim.actor().tasks.is_empty() and _near(sim.actor())!=destination)):
		destination=-1
		traveler=-1
	if breakfast.active:
		breakfast.update(self,sim)
		return
	if cart<0:
		breakfast.update(self,sim)
		return
	if day!=date(sim) or sim.minutes>=HOURS[1]*60 or sim.minutes<HOURS[0]*60 or sim.days.tale.active():
		_close(sim,"集市收摊啦。")
	breakfast.update(self,sim)

func available(sim) -> bool:
	if breakfast.active:return false
	return day<=date(sim) and (day!=date(sim) or turn<CAP)

## 今天未开市或仍有客人就指向今天。周六收摊后仍可赶周日那一场。
func next_session(sim) -> int:
	var today:=date(sim)
	var start:=maxi(today,day)
	var stamp:=_stamp(start)
	for offset in 8:
		var civil:=Time.get_date_dict_from_unix_time(stamp+offset*86400)
		if civil.year>9999:return 0
		if civil.weekday not in [0,6]:continue
		var key:int=civil.year*10000+civil.month*100+civil.day
		if key==today and sim.minutes>=HOURS[1]*60:continue
		if key==day and turn>=CAP:continue
		return key
	return 0

func _check(sim) -> bool:
	update(sim,0.)
	if breakfast.active:return _fail("早餐铺正在营业，先在早餐页完成或收摊。")
	if cart<0:return _fail("今天还没开摊。")
	if owner!=sim.selected or spot(sim)!=cart:return _fail("请摊主回到自己的摊前。")
	if not available(sim):return _fail("今天的客人都逛完啦。")
	return true

func open_stall(sim,index:int,palette:=0,board:=0,mate:=-1,role:=0) -> bool:
	update(sim,0.)
	if breakfast.active:return _fail("早餐铺正在营业，先收摊再摆普通摊。")
	if index not in range(4) or spot(sim)!=index:return _fail("周六、周日 9 点到 17 点，在西段摊车前开张。")
	if cart>=0:return _fail("先把原来的摊位收好。")
	if not available(sim):return _fail("今天的客人都逛完啦，下一场再来吧。")
	if palette not in range(CLOTH.size()) or board not in range(SIGNS.size()) or role not in range(JOBS.size()):
		return _fail("先选好摊布、招牌和分工。")
	if mate!=-1 and (mate not in range(5) or mate==sim.selected or not sim.nearby(sim.selected,mate) or sim.people[mate].busy!=""):
		return _fail("等搭档来到身边再一起开张。")
	if goods(sim).is_empty():return _fail("没有能卖的货。先做点菜，或带些蔬果和手作来吧。")
	if day!=date(sim):
		day=date(sim)
		turn=0
		sold=0
		revenue=0
	cart=index
	destination=-1
	traveler=-1
	owner=sim.selected
	helper=mate
	job=role
	cloth=palette
	sign_id=board
	_log(sim,"在北口 %d 号摊挂上「%s」，铺好%s。"%[cart+1,SIGNS[board],CLOTH[palette]])
	return _change(sim,"开张啦！先选几样摆上来，不收摊位费。")

func close(sim) -> bool:
	if breakfast.active:return breakfast.close(self,sim,"早餐铺收摊啦")
	if cart<0:return _fail("摊位已经收好了。")
	return _close(sim,"收好摊布，回家啦。")

static func _craft(sim):
	if not "craft" in sim.days:return null
	var source=sim.days.craft
	if not source is Object or not source.has_method("market_items") or not source.has_method("sell"):return null
	return source

static func _cost(plan:Dictionary) -> int:
	var total:=0
	var needs:=Recipes.needs(plan)
	for item in needs:
		var price:int=Catalog.KITCHEN_ORDER.get(item,0)
		if price==0:
			for shop in Catalog.SHOPS:
				if Catalog.sells(shop,item):
					price=Catalog.price(shop,item)
					break
		total+=price*int(needs[item])
	return total

static func _row(src:String,id:int,label:String,kind:String,stock:int,whole:bool,price:int,cap:int,flavor:String) -> Dictionary:
	return {"key":"%s:%d:%d"%[src,id,int(whole)],"source":src,"id":id,"label":label,
		"kind":kind,"remaining":stock,"whole":whole,"suggested":price,"cap":cap,"flavor":flavor}

func goods(sim) -> Array:
	var result:Array=[]
	var kitchen=sim.days.kitchen
	for item in kitchen.market_items():
		var plan:Dictionary=kitchen.entries[item.id].plan
		var dish:Dictionary=Recipes.resolve(plan)
		if dish.is_empty() or dish.dish in [Recipes.DARK,Recipes.SUNKEN] or item.remaining<1:continue
		var cake:bool=dish.portions>1
		var value:=_cost(plan)+ (8 if cake else 4)
		if cake and not item.whole:value=ceili(value/float(dish.portions))
		var price:=clampi(value,2,MAX_PRICE)
		var label:String=item.label+(" · 整只" if item.whole else (" · 切片" if cake else ""))
		result.append(_row("k",item.id,label,"蛋糕" if cake else "料理",item.remaining,item.whole,price,mini(MAX_PRICE,price+5),dish.dish))
	# 收成与购入的同种蔬果共用库存，售价不高于店价，防止原地倒卖。
	var who:int=owner if cart>=0 else sim.selected
	for i in PRODUCE.size():
		var crop:String=PRODUCE[i]
		var n:int=sim.bag.kitchen_stock(who,crop)
		if n>0:
			var price:int=Catalog.BASICS[crop]
			result.append(_row("g",i,crop,"蔬果",n,false,price,price,crop))
	var craft=_craft(sim)
	if craft!=null:
		for item in craft.market_items():
			if not item is Dictionary or not item.get("id") is int or item.id<0 or not item.get("label") is String:continue
			if item.label.is_empty() or item.label.length()>80 or item.get("remaining")!=1 or item.get("whole")!=false:continue
			result.append(_row("c",item.id,item.label,"手作",1,false,16,23,item.label))
	return result

static func find_row(rows:Array,key:String) -> Dictionary:
	for row in rows:
		if row.key==key:return row
	return {}

func list_good(sim,key:String,price:int) -> bool:
	if not _check(sim):return false
	if ticket!="":return _fail("先放回已经包好的商品。")
	var row:=find_row(goods(sim),key)
	if row.is_empty():return _fail("这件货已不在了，重新看看库存吧。")
	if price<1 or price>row.cap:return _fail("这件货的价格要在 1 到 %d 枚萝卜币之间。"%row.cap)
	var offer:=find_row(shelf,key)
	if offer.is_empty():
		if shelf.size()>=LIMIT:return _fail("摊上只摆三样，先撤下一样吧。")
		shelf.append({"key":key,"label":row.label,"price":price})
	else:
		offer.price=price
		offer.label=row.label
	return _change(sim,"挂好价签，成交时才取一份。")

func unlist(sim,key:String) -> bool:
	if not _check(sim):return false
	if ticket!="":return _fail("先放回打包的商品。")
	var offer:=find_row(shelf,key)
	if offer.is_empty():return _fail("这件货已经撤下了。")
	shelf.erase(offer)
	return _change(sim,"撤下了价签，东西还在原处。")

func customer(offset:=0) -> Dictionary:
	if breakfast.active:return breakfast.customer(self,offset)
	if cart<0 or turn+offset>=CAP or offset<0:return {}
	var index:=posmod(day+turn+offset,GUESTS.size())
	var guest:String=GUESTS[index]
	var favorite:String=regulars.get(guest,"")
	return {"index":index,"guest":guest,"kind":WANTS[index],"wish":TIPS[index],"favorite":favorite}

func greet(sim) -> bool:
	if not _check(sim):return false
	if greeted:return _fail("客人已经在挑选了。")
	var rows:=goods(sim)
	for offer in shelf:
		if not find_row(rows,offer.key).is_empty():
			greeted=true
			return _change(sim,customer().guest+" 走到了摊前。")
	return _fail("先摆上有货的商品。")

func card_plan(guest:String) -> Dictionary:
	if not recipe_cards.has(guest) or not CARDS.has(guest):return {}
	var card:Array=CARDS[guest]
	var plan:=Recipes.plan(card[1],card[2])
	plan.finish=card[3]
	if guest=="布丁":
		plan.mold="方形"
		plan.filling="苹果"
		plan.art={"turn":0,"marks":[]}
		for x in [-550,550]:
			for y in [-550,550]:
				plan.art.marks.append({"kind":"苹果","x":x,"y":y,"text":""})
	return plan

func familiar(sim,guest:String,row:Dictionary) -> bool:
	if sim==null or not recipe_cards.has(guest) or row.get("source")!="k":return false
	var entries:Array=sim.days.kitchen.entries
	if row.id<0 or row.id>=entries.size():return false
	var made:Dictionary=entries[row.id].plan
	var home:=card_plan(guest)
	# 允许改裱花和搭档分工。换食材、夹心、模具或做法就成了另一道。
	for key in ["items","method","finish","mold","filling"]:
		if made[key]!=home[key]:return false
	return true

## 对口味的客人愿意按建议价买，熟客愿意多付一点，其他商品也能用试吃价推荐。
func budget(row:Dictionary,sim=null) -> int:
	var guest:=customer()
	if guest.is_empty():return 0
	var value:int=row.suggested
	if row.flavor==guest.favorite or familiar(sim,guest.guest,row):value+=4
	elif guest.kind==row.kind:value+=2
	else:value-=mini(3,maxi(1,floori(value*.15)))
	if sim!=null and job==0 and assisting(sim):value+=1
	return clampi(value,1,row.cap)

func _quote(sim,key:String) -> Dictionary:
	var offer:=find_row(shelf,key)
	var row:=find_row(goods(sim),key)
	if offer.is_empty() or row.is_empty() or offer.label!=row.label or offer.price>row.cap:
		_fail("库存或做法变了，先放回商品，再核对价签。")
		return {}
	var limit:=budget(row,sim)
	if offer.price>limit:
		_fail("%s 摇了摇头，最多愿意付 %d 枚萝卜币。"%[customer().guest,limit])
		return {}
	return row

func pack(sim,key:String) -> bool:
	if not _check(sim):return false
	if not greeted or ticket!="":return _fail("先招呼下一位，或把手里的包放回。")
	if _quote(sim,key).is_empty():return false
	ticket=key
	return _change(sim,"包好了，核对找零再交给客人。")

func unpack(sim) -> bool:
	if not _check(sim):return false
	if ticket=="":return _fail("还没有打包。")
	ticket=""
	return _change(sim,"先放回去，没有扣货。")

func change_due() -> int:
	var offer:=find_row(shelf,ticket)
	return -1 if offer.is_empty() else (10-int(offer.price)%10)%10

func _next() -> void:
	turn+=1
	greeted=false
	ticket=""

func pass_guest(sim) -> bool:
	if not _check(sim):return false
	if not greeted:return _fail("还没有客人进来。")
	var guest:String=customer().guest
	_next()
	return _change(sim,guest+" 又去别处逛逛了，没有扣货。")

func checkout(sim,change:int) -> bool:
	if not _check(sim):return false
	if not greeted or ticket=="":return _fail("先选一份货打包。")
	if change!=change_due():return _fail("找回的萝卜币数目不对，再数一遍吧。")
	var row:=_quote(sim,ticket)
	if row.is_empty():return false
	var offer:=find_row(shelf,ticket)
	var price:int=offer.price
	if sim.bag.money>9223372036854775807-price:return _fail("钱包放不下，暂时不能成交。")
	var ok:=false
	match row.source:
		"k":ok=sim.days.kitchen.sell(row.id,1)
		"g":ok=sim.bag.take_ingredients(owner,{row.flavor:1})
		"c":
			var craft=_craft(sim)
			if craft!=null:ok=craft.sell(row.id,1)
	if not ok:return _fail("没能交货，萝卜币和订单都没有动。")
	sim.bag.money+=price
	var guest:String=customer().guest
	var shared:bool=not recipe_cards.has(guest) and regulars.get(guest,"")==row.flavor
	var remembered:=familiar(sim,guest,row)
	regulars[guest]=row.flavor
	sold+=1
	revenue+=price
	if row.remaining==1:shelf.erase(offer)
	_next()
	var words:="%s 买了%s，收到 %d 枚萝卜币。"%[guest,row.label,price]
	if shared:
		recipe_cards[guest]=day
		words+="送你的「%s」收进了厨房的集市食谱。"%CARDS[guest][0]
	elif remembered:
		words+="「%s」"%CARDS[guest][5]
	_log(sim,words)
	return _change(sim,words)

func save() -> Dictionary:
	return {"version":1,"day":day,"cart":cart,"owner":owner,"helper":helper,"job":job,"cloth":cloth,
		"destination":destination,"traveler":traveler,
		"sign_id":sign_id,"turn":turn,"sold":sold,"revenue":revenue,"shelf":shelf.duplicate(true),
		"regulars":regulars.duplicate(),"recipe_cards":recipe_cards.duplicate(),"greeted":greeted,
		"ticket":ticket,"breakfast":breakfast.save()}

static func _valid_day(value:int) -> bool:
	if value<20260101 or value>99991231:return false
	var month:=floori(value/100.)%100
	var year:=floori(value/10000.)
	var leap:=year%4==0 and (year%100!=0 or year%400==0)
	var lengths:=[31,29 if leap else 28,31,30,31,30,31,31,30,31,30,31]
	if month<1 or month>12 or value%100<1 or value%100>lengths[month-1]:return false
	var civil:=Time.get_date_dict_from_unix_time(_stamp(value))
	return civil.weekday in [0,6] and civil.year*10000+civil.month*100+civil.day==value

static func _valid_key(key:String) -> bool:
	var parts:=key.split(":")
	if parts.size()!=3 or parts[0] not in ["k","c","g"] or parts[1]!=str(int(parts[1])) or int(parts[1])<0:return false
	if parts[0]=="g" and int(parts[1])>=PRODUCE.size():return false
	return parts[2]=="0" or (parts[0]=="k" and parts[2]=="1")

func restore(data:Dictionary) -> bool:
	var d:Dictionary= get_script().new().save() if data.is_empty() else data
	# 旧档只知道上次买过什么，不能推断客人已经给过食谱。
	if not d.has("recipe_cards"):
		d=d.duplicate()
		d.recipe_cards={}
	# 旧档没有主动前往的记录。不要凭角色离摊车近就接管原来的近景互动。
	if not d.has("destination") and not d.has("traveler"):
		d=d.duplicate()
		d.destination=-1
		d.traveler=-1
	if not d.has("breakfast"):
		d=d.duplicate()
		d.breakfast={}
	var example:=save()
	if d.size()!=example.size():return false
	for key in example:
		if not d.has(key) or typeof(d[key])!=typeof(example[key]):return false
	var next_breakfast:=Breakfast.new()
	if not next_breakfast.restore(d.breakfast):return false
	if d.version!=1 or (d.day!=0 and not _valid_day(d.day)):return false
	if d.destination not in range(-1,X.size()) or d.traveler not in range(-1,5):return false
	if (d.destination==-1)!=(d.traveler==-1):return false
	if d.cart not in range(-1,4) or d.owner not in range(-1,5) or d.helper not in range(-1,5):return false
	if d.job not in range(JOBS.size()) or d.sign_id not in range(SIGNS.size()) or d.cloth not in range(CLOTH.size()):return false
	if d.turn<0 or d.turn>CAP or d.sold<0 or d.sold>d.turn or d.revenue<d.sold or d.revenue>d.sold*MAX_PRICE:return false
	if d.day==0 and (d.cart!=-1 or d.turn>0 or not d.regulars.is_empty()):return false
	if d.cart<0:
		if d.owner!=-1 or d.helper!=-1 or not d.shelf.is_empty() or d.greeted:return false
	elif d.owner<0 or d.owner==d.helper:return false
	if next_breakfast.active:
		if d.day!=next_breakfast.day or d.destination!=-1 or d.traveler!=-1:return false
		if d.cart!=next_breakfast.cart or d.owner!=next_breakfast.owner or d.helper!=next_breakfast.helper or d.ticket!="":return false
		if d.greeted!=(next_breakfast.stage in [1,2]):return false
		if d.shelf.size()>1:return false
		if next_breakfast.stage in [1,2] and d.shelf.size()!=1:return false
		if d.turn==0 and d.shelf.size()!=1:return false
		if not d.shelf.is_empty():
			var current:Dictionary=d.shelf[0]
			if current.key!=next_breakfast.dish_key or current.label!=next_breakfast.dish_label or current.price!=next_breakfast.dish_price:return false
		if next_breakfast.practice and not next_breakfast.pairs.has(next_breakfast.pair_key()):return false
	if d.shelf.size()>LIMIT or (not next_breakfast.active and d.greeted and d.turn>=CAP):return false
	var listed:={}
	for row in d.shelf:
		if not row is Dictionary or row.size()!=3 or not row.get("key") is String or not _valid_key(row.key) or listed.has(row.key):return false
		if not row.get("price") is int or row.price<1 or row.price>MAX_PRICE or not row.get("label") is String or row.label.is_empty() or row.label.length()>96:return false
		listed[row.key]=true
	if d.ticket!="" and (not d.greeted or not listed.has(d.ticket)):return false
	for guest in d.regulars:
		if not guest is String or guest not in GUESTS or not d.regulars[guest] is String or d.regulars[guest].is_empty() or d.regulars[guest].length()>80:return false
	for guest in d.recipe_cards:
		if not guest is String or not CARDS.has(guest) or not d.regulars.has(guest):return false
		var when:Variant=d.recipe_cards[guest]
		if not when is int or not _valid_day(when) or when>d.day:return false
	for key in example:
		if key!="version" and key!="breakfast":set(key,d[key].duplicate(true) if d[key] is Array or d[key] is Dictionary else d[key])
	breakfast=next_breakfast
	message=""
	error=""
	revision+=1
	return true
