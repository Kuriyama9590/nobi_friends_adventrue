extends RefCounted
## 青岚的交接簿按来客记口味，茶杯和邀约全家共享。试茶不生成订单。
const Round=preload("res://snow_street/craft_round.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Choices=preload("res://snow_street/companion_choices.gd")
const SHOP:="青岚茶行"
const PAGE:="青岚常客"
const ROOM:=7
const TEAS:=["青岚龙井","桂花乌龙","陈皮白茶"]
const NOTES:=["茶尖立起来了，闻着像刚剥开的嫩豆子。","先闻见桂花，喝完再闻闻杯底，还有一点甜。","那片橘皮慢慢舒展开，手心也跟着暖了。"]
const TALK:=[
	"「桂花这么香，我都想咬一口了。」店员笑着把茶样推近了些，「再闻闻，像不像刚蒸好的糕？」",
	"「我替糖罐问问，它今天有活儿吗？」店员也压低声音，「请它放半天假，先尝尝茶的回甘。」",
	"「同一壶茶，第二杯好像更香。」店员轻轻揭开壶盖，「你听，茶叶刚刚才舒展开呢。」",
	"「别动，茶雾给你画了两撇胡子！」店员举高茶杯，「这样拍，胡子就长到眉毛上啦。」",
	"「五只杯子，我来分！」店员把壶把递过来，「每杯先倒一点，再绕回来，大家喝到的一样浓。」"]
const SPOTS:=["收在家中","沙发圆几","餐桌"]
const MORNING:=360
const EVENING:=1350
const LIMIT:=999999
const EMPTY:={"last":0,"days":0,"friendship":0,"chat":0,"taste":0,"help":0,"paid":0,
	"orders":[0,0,0],"recent":-1,"choice":-1}
var customers:={}
var appointment:={}
var hosted:=0
var souvenir:=-1
var last_cup:=-1
var message:=""
var error:=""
var revision:=0
var _legacy:=true
var _show_until:=-1.
var _served_by:=-1
var _served_day:=-1
var _seen:=false
var _round:Round
var _helper:=-1
var _brew_day:=-1
var guest_spot:=Vector2.ZERO

static func today(sim)->int:
	return int(Time.get_unix_time_from_datetime_dict({"year":sim.year,"month":sim.month,"day":sim.date})/86400)

static func enabled(sim)->bool:
	return sim.days.purse.unlocked and not sim.days.tale.active()

static func at_shop(a:Dictionary)->bool:
	return a.zone==ROOM or (a.zone==0 and Shops.nearby(a.p)==ROOM)

static func at_home(a:Dictionary)->bool:
	return a.zone==1 and a.stair<0.

static func _quiet(sim)->bool:
	return enabled(sim) and not sim.meeting and sim.story<=0. and sim.days.night.active<0 and Choices.free_to_play(sim.actor())

static func counter(sim)->bool:
	return at_shop(sim.actor()) and sim.open(SHOP) and _quiet(sim)

static func date_text(day:int)->String:
	var d:=Time.get_date_dict_from_unix_time(day*86400)
	return "%d 月 %d 日"%[d.month,d.day]

func save()->Dictionary:
	return {"version":1,"customers":customers.duplicate(true),"appointment":appointment.duplicate(),
		"hosted":hosted,"souvenir":souvenir,"last_cup":last_cup,"legacy":_legacy}

static func _between(n:Variant,lo:int,hi:int)->bool:
	return n is int and n>=lo and n<=hi

static func _day(n:Variant)->bool:
	return _between(n,20454,2932896)

static func _valid_card(c:Variant)->bool:
	if not c is Dictionary or c.size()!=EMPTY.size() or not c.has_all(EMPTY.keys()):return false
	if not _between(c.days,0,LIMIT) or not _between(c.friendship,0,LIMIT):return false
	if not c.last is int or (c.last!=0 and not _day(c.last)) or (c.last==0)!=(c.days==0):return false
	var activities:=0
	for key in ["chat","taste","help","paid"]:
		if not c[key] is int or (c[key]!=0 and (not _day(c[key]) or c[key]>c.last)):return false
		if c[key]!=0:activities+=1
	if c.friendship<activities or c.friendship>c.days*activities:return false
	if not c.orders is Array or c.orders.size()!=TEAS.size():return false
	for n in c.orders:
		if not _between(n,0,LIMIT):return false
	if not _between(c.recent,-1,2) or not _between(c.choice,-1,2):return false
	if c.days==0 and c.choice>=0:return false
	if c.recent<0:return c.orders.max()==0
	return c.orders[c.recent]>0

func restore(data:Dictionary)->bool:
	if not data.is_empty():
		if data.size()!=7 or not data.has_all(["version","customers","appointment","hosted","souvenir","last_cup","legacy"]):return false
		if not _between(data.version,1,1) or not data.legacy is bool:return false
		if not data.customers is Dictionary or data.customers.size()>5 or not data.appointment is Dictionary:return false
		if not _between(data.souvenir,-1,2) or not data.hosted is int or (data.hosted!=0 and not _day(data.hosted)):return false
		var helped:=false
		for id in data.customers:
			if not _between(id,0,4) or not _valid_card(data.customers[id]):return false
			if data.customers[id].help>0:helped=true
		if helped!=(data.souvenir>=0):return false
		if not _between(data.last_cup,-1,2) or (data.last_cup>=0 and (not helped or data.hosted==0)):return false
		if data.hosted>0 and not data.customers.values().any(func(c):return c.friendship>=2):return false
		var a:Dictionary=data.appointment
		if not a.is_empty():
			if a.size()!=3 or not a.has_all(["host","day","start"]) or not _day(a.day):return false
			if not _between(a.host,0,4) or not a.start is int or a.start not in [MORNING,EVENING]:return false
			if not data.customers.has(a.host) or data.customers[a.host].friendship<2 or a.day<=data.hosted:return false
	customers=data.get("customers",{}).duplicate(true)
	appointment=data.get("appointment",{}).duplicate()
	_legacy=data.get("legacy",true)
	hosted=data.get("hosted",0)
	souvenir=data.get("souvenir",-1)
	last_cup=data.get("last_cup",-1)
	_round=null
	_show_until=-1.
	_seen=false
	message=""
	error=""
	revision+=1
	return true

func _row(who:int)->Dictionary:
	if not customers.has(who):customers[who]=EMPTY.duplicate(true)
	return customers[who]

func card(who:int)->Dictionary:
	return customers.get(who,EMPTY).duplicate(true)

func favorite(who:int)->String:
	var c:Dictionary=customers.get(who,EMPTY)
	if c.choice>=0:return TEAS[c.choice]
	if c.recent<0:return ""
	var high:int=c.orders.max()
	return TEAS[c.recent if c.orders[c.recent]==high else c.orders.find(high)]

func _order(who:int,index:int)->void:
	var c:=_row(who)
	c.orders[index]=mini(LIMIT,c.orders[index]+1)
	c.recent=index

# 旧手帐只有时分。只认实名、店名和装包成功的完整行，不据此补天数、亲密度或奖励。
func _import_book(sim)->void:
	if not _legacy:return
	_legacy=false
	for j in range(sim.book.size()-1,-1,-1):
		var text:String=sim.book[j]
		if text.substr(5,2)!="  " or text.substr(2,1)!=":":continue
		var clock:=text.left(5)
		if not clock.left(2).is_valid_int() or not clock.right(2).is_valid_int():continue
		if clock!="%02d:%02d"%[clock.left(2).to_int(),clock.right(2).to_int()]:continue
		if clock.left(2).to_int() not in range(9,21) or clock.right(2).to_int() not in range(60):continue
		var cells:=text.substr(7).split(" · ")
		if cells.size()!=3 or cells[1]!=SHOP:continue
		var who:int=sim.HEROES.find(cells[0])
		if who<0:continue
		for i in TEAS.size():
			if cells[2]==TEAS[i]+" 已装进背包":_order(who,i)

func _visit(who:int,day:int)->Dictionary:
	var c:=_row(who)
	if c.last<day:
		c.last=day
		c.days=mini(LIMIT,c.days+1)
		revision+=1
	return c

func bought(sim,who:int,shop:String,item:String)->void:
	if shop!=SHOP or who not in range(5) or not Catalog.sells(SHOP,item):return
	if not sim.open(SHOP) or not at_shop(sim.people[who]):return
	_import_book(sim)
	var day:=today(sim)
	var c:=_visit(who,day)
	# 多件一起结账也只多一次熟悉度，故事里的采购只记口味。
	if enabled(sim) and c.paid<day:
		c.paid=day
		c.friendship=mini(LIMIT,c.friendship+1)
	var i:=TEAS.find(item)
	if i>=0:_order(who,i)
	revision+=1

func arrive(sim)->void:
	_import_book(sim)
	if counter(sim):_visit(sim.selected,today(sim))

func greeting(sim)->String:
	var id:int=sim.selected
	var c:Dictionary=customers.get(id,EMPTY)
	var name:String=sim.HEROES[id]
	var taste:=favorite(id)
	if c.days>1 or (c.days>0 and c.last<today(sim)) or taste!="":
		if taste!="":return name+"，交接簿上记着"+taste+"。今天还喝这一款吗？"
		return name+"，又见面啦。上回留的那只杯子，已经烫好了。"
	return "头一回来吧，"+name+"？先暖暖手。试一小杯也好，坐下聊聊也好。"

func _fail(words:String)->bool:
	error=words
	return false

func _done(sim,words:String,detail:="")->bool:
	error=""
	message=words
	revision+=1
	sim.days.wave+=1
	if detail!="":sim.days.diary.record(sim,"邻里",[sim.selected],detail)
	sim.say(words)
	return true

func _available(sim,action:String)->bool:
	if not counter(sim):return _fail("等茶行开门，手头的事忙完再来吧。")
	var c:Dictionary=customers.get(sim.selected,EMPTY)
	if c[action]>=today(sim):return _fail("今天已经做过啦，明天再来吧。")
	return true

func _credit(sim,action:String)->void:
	var c:=_visit(sim.selected,today(sim))
	c[action]=today(sim)
	c.friendship=mini(LIMIT,c.friendship+1)

func chat(sim)->bool:
	if not _available(sim,"chat"):return false
	var c:Dictionary=customers.get(sim.selected,EMPTY)
	var words:String=TALK[sim.selected]
	if last_cup>0 and c.chat>0:
		words="「上次在你家"+SPOTS[last_cup]+"上看到的那只杯子，用着还顺手吗？」"+sim.HEROES[sim.selected]+"捧起杯子，比了比大小。"
	elif c.chat>0:
		var taste_name:=favorite(sim.selected)
		words="「上回聊到一半，水就开了。今天慢慢说。」店员先把水壶搁到一旁。"
		if taste_name!="":words+="「你爱喝的"+taste_name+"刚到，闻闻看？」"
	_credit(sim,"chat")
	return _done(sim,words,"在青岚茶行和当班店员聊了会儿天。")

func choose(sim,index:int)->bool:
	if not counter(sim) or index not in range(TEAS.size()):return _fail("先来青岚坐坐吧。")
	var c:=_visit(sim.selected,today(sim))
	if c.choice==index:return _fail("这款已经记下了。")
	c.choice=index
	return _done(sim,"记好了，"+sim.HEROES[sim.selected]+"喜欢"+TEAS[index]+"。换班时也会告诉下一位。")

func sample_index(sim)->int:
	var start:=posmod(today(sim)+sim.selected,TEAS.size())
	return (start+1)%TEAS.size() if TEAS[start]==favorite(sim.selected) else start

func taste(sim)->bool:
	if not _available(sim,"taste"):return false
	var i:=sample_index(sim)
	_credit(sim,"taste")
	return _done(sim,TEAS[i]+"　"+NOTES[i],"在青岚试了一小盏"+TEAS[i]+"。")

func begin_help(sim)->Round:
	if not _available(sim,"help"):return null
	_helper=sim.selected
	_brew_day=today(sim)
	_round=Round.new()
	_round.begin(SHOP,_brew_day+_helper)
	return _round

func help(sim,r:Round)->bool:
	if not _available(sim,"help"):return false
	if not r or r.shop!=SHOP or r.kind!="tea" or not r.ready():return _fail("请把水添到金线，再递给店员。")
	if _round!=r or _helper!=sim.selected or _brew_day!=today(sim):return _fail("茶样已经换了，请重新沏一壶。")
	var reference:=Round.new()
	reference.begin(SHOP,_brew_day+_helper)
	if r.steep!=reference.steep or r.s.target!=reference.s.target or r.s.items!=reference.s.items:return _fail("茶样已经换了，请重新沏一壶。")
	var item:String=TEAS[r.steep]
	_round=null
	_credit(sim,"help")
	var words:="水量刚好！这壶"+item+"可以分给客人尝了。"
	if souvenir<0:
		souvenir=0
		words+=" 这只青岚纪念杯送给你，回家挑个地方摆吧。"
	return _done(sim,words,"帮青岚茶行沏了一壶"+item+"。")

func place(sim,slot:int)->bool:
	if not _quiet(sim) or not at_home(sim.actor()) or souvenir<0 or slot not in range(3):return _fail("带上小茶杯回家再摆吧。")
	if souvenir==slot:return _fail("小茶杯就在这里。")
	var old:=souvenir
	souvenir=slot
	var words:String="把青岚纪念杯收好了。" if slot==0 else "把青岚纪念杯"+("从"+SPOTS[old]+"搬到" if old>0 else "摆在")+SPOTS[slot]+"上。"
	return _done(sim,words,words)

func invite(sim,morning:bool)->bool:
	if not _quiet(sim) or not appointment.is_empty() or today(sim)<=hosted:return _fail("今天先不另约了。")
	if not counter(sim) or card(sim.selected).friendship<2:return _fail("再多聊聊，或是帮忙沏壶茶吧。")
	if not _day(today(sim)+int(morning)):return _fail("这天的日历还没有呢。")
	_seen=false
	appointment={"host":sim.selected,"day":today(sim)+int(morning),"start":MORNING if morning else EVENING}
	return _done(sim,"记在交接簿上了。"+when()+"，到家后点「迎客喝茶」就好。")

func when()->String:
	if appointment.is_empty():return ""
	return date_text(appointment.day)+(" 早上 6:00–7:30" if appointment.start==MORNING else " 晚上 22:30–24:00")

func due(sim)->bool:
	if appointment.is_empty() or today(sim)!=appointment.day or sim.open(SHOP):return false
	return sim.minutes>=appointment.start and sim.minutes<appointment.start+90

func change(sim,postpone:bool)->bool:
	if appointment.is_empty() or not enabled(sim):return _fail("现在没有约定。")
	if postpone and not _day(maxi(today(sim),appointment.day)+1):return _fail("这天的日历还没有呢。")
	_seen=false
	if not postpone:
		appointment={}
		return _done(sim,"已经捎话给茶行，这回先不约了。")
	appointment.day=maxi(today(sim),appointment.day)+1
	return _done(sim,"挪到"+when()+"。")

func host(sim)->bool:
	if not due(sim) or not at_home(sim.actor()) or sim.selected!=appointment.host:return _fail("等约好的伙伴在家、店员下了班再迎客吧。")
	# visiting 保存上一场聚会的留影信息。真正的聚会由 story、meeting 和 night 判定。
	if not _quiet(sim) or sim.days.guest!="":return _fail("先招呼好家里的客人吧，茶约还留着。")
	if sim.actor().p.distance_to(Vector2(5.6,5.2))>2.5:return _fail("到客厅，留个位置给客人吧。")
	guest_spot=Vector2.ZERO
	var nearest:=INF
	for spot:Vector2 in [Vector2(5.4,3.65),Vector2(6.7,3.3),Vector2(4.,3.45),Vector2(8.18,4.31),Vector2(3.35,5.65),Vector2(5.38,7.42)]:
		var distance:float=spot.distance_to(sim.actor().p)
		if distance>=nearest or not sim.nav.clear(1,spot,sim.actor().p):continue
		if sim.people.any(func(a):return a.zone==1 and a.p.distance_to(spot)<1.18):continue
		nearest=distance
		guest_spot=spot
	if guest_spot==Vector2.ZERO:return _fail("客厅有点挤，往旁边挪一步再迎客吧。")
	var item:=favorite(sim.selected)
	if item=="":item=TEAS[sample_index(sim)]
	var words:="青岚的店员带来"+item+"，两只杯子碰了一下。"
	if souvenir>0:
		if last_cup>0 and last_cup!=souvenir:words+="「小茶杯从"+SPOTS[last_cup]+"搬到"+SPOTS[souvenir]+"上啦！」"
		else:words+="「小茶杯摆在"+SPOTS[souvenir]+"上啦！」"
	last_cup=souvenir
	hosted=today(sim)
	appointment={}
	_served_by=sim.selected
	_served_day=hosted
	_show_until=sim.time+24.
	return _done(sim,words,"在家招待青岚茶行的店员，一起喝了"+item+"。")

func visiting(sim)->bool:
	if _show_until<=sim.time or _served_by!=sim.selected or not at_home(sim.actor()) or not _quiet(sim):return false
	if sim.days.guest!="" or today(sim)!=_served_day or sim.open(SHOP):return false
	return (sim.minutes>=MORNING and sim.minutes<MORNING+90) or sim.minutes>=EVENING

func update(sim,dt:float)->void:
	if dt<=0.:return
	_import_book(sim)
	if _show_until>0. and not visiting(sim):_show_until=-1.
	if not _seen and due(sim) and at_home(sim.actor()) and sim.selected==appointment.host and _quiet(sim) and sim.days.guest=="":
		sim.say("到了和青岚约好的时间，来客厅迎客喝茶吧。")
		_seen=true
