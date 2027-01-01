extends RefCounted
## 岸钓、鱼册和河畔小聚。鱼获在作决定之前只是一条待处理记录。
## 打开图鉴、换人和读档不会再次放进冰箱。水边等待按真实秒走，调速不缩短提竿窗口。
const Park=preload("res://snow_street/river_park.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const Exchange=preload("res://snow_street/river_exchange.gd")
const FISH:=[
	["麦穗鱼",4,11,"一小群挤在泛光的水面下。"],
	["鲫鱼",13,32,"鳞片亮亮的，像落在手心的碎银子。"],
	["红鳍鲤",23,54,"红尾巴在水里划了一个圆。"],
	["青背鱼",16,39,"青绿的背鳍一闪就游进芦苇里。"],
	["月光鲶",30,63,"两撇长胡须先露出了水面。"],
	["灯花鳑鲏",5,13,"从灯影里游来的小鱼，鳞片上有彩虹。"]]
const BAIT:=["米香团","小麦粒","叶片钩"]
const NOTE:=["鲫鱼和红鳍鲤常来尝一口。","麦穗鱼和红鳍鲤都爱追着它游。","青背鱼喜欢躲在水草旁。"]
const MATS:=["红莓格","薄荷格","晴天格"]
const DISHES:=["茶杯","搪瓷碗","木托盘"]
const PAVILION:=Vector2(58.,-4.)
const ANGLERS:=[Vector2.ZERO,Vector2(-.88,-1.22),Vector2(-2.06,-1.38),Vector2(-1.86,.02),Vector2(-1.08,1.23)]
const WINDOW:=3.8
const DURATIONS:=[3.15,4.2,3.64,2.86,4.8]
const KEYS:=["version","casts","book","catch","mat","dishes","dates"]
const OPTIONAL_KEYS:=["exchange"]
var casts:=0
var book:={}
var caught:={}
var mat:=0
var dishes:=0
var dates:=[]
# 竿线和铺开的野餐布都是当前场景的临时动作。关档前未提竿可以从原地再次抛竿。
var fisher:=-1
var launch:=Vector2.ZERO
var bait:=0
var waited:=0.
var delay:=0.
var party:=[]
var host:=-1
var since:=0.
var serving:=-1
var snack_at:=-100.
var error:=""
var exchange=Exchange.new()

static func on_bank(a:Dictionary)->bool:
	if a.zone!=0 or a.stair>=0. or a.p.y<7. or a.p.y>11.:return false
	var inland:float=Park.shore_x(a.p.y)-a.p.x
	return inland>=-.0001 and inland<=3.7 and Park.allows(a.p)

static func at_shelter(a:Dictionary)->bool:
	return a.zone==0 and a.stair<0. and a.p.distance_to(PAVILION)<=2.93

static func _free(a:Dictionary)->bool:
	return a.busy=="" and a.tasks.is_empty() and not a.moving and a.stair<0.

func _no(text:String)->bool:
	error=text
	return false

func active(sim)->bool:
	return self==sim.days.river and not sim.meeting and sim.story<=0. and not sim.days.night.playing() and (not sim.days.tale.active() or sim.days.tale.away)

func cast(sim,which:int)->bool:
	var a:Dictionary=sim.actor()
	if not active(sim) or not on_bank(a):return _no("先在浅湾北边的砂岸上站稳吧。")
	if not _free(a):return _no("等手里的事忙完、站稳了再抛竿吧。")
	if sim.pace<=0.:return _no("让时间继续走，再来抛竿吧。")
	if not caught.is_empty():return _no("先看看上一竿的收获。")
	if fisher>=0 or which not in range(BAIT.size()):return _no("浮漂已经在水里啦。")
	fisher=sim.selected
	launch=a.p
	bait=which
	casts+=1
	waited=0.
	delay=DURATIONS[(casts+which*2+sim.date)%DURATIONS.size()]
	sim.days.wave+=1
	sim.say("等浮漂沉下去，再提竿。")
	error=""
	return true

func stop(sim)->void:
	if fisher<0:return
	fisher=-1
	waited=0.
	sim.days.wave+=1

func biting()->bool:
	return fisher>=0 and waited>=delay and waited<=delay+WINDOW

func line_action()->String:
	if fisher<0:return "岸边钓鱼" if caught.is_empty() else "看看鱼获"
	if biting():return "咬钩了！提竿"
	if waited>=delay-.63:return "浮漂动了，再等等"
	return "等咬钩  ·  收竿"

func _species(sim)->int:
	var day:=Diary.day(sim)
	var night:bool=sim.minutes<360. or sim.minutes>=1110.
	var choices:Array=[[1,2,1,0,3],[0,1,2,0,2],[3,0,3,1,2]][bait]
	if night:choices=[4,5,choices[1],4,choices[4]]
	elif fmod(sim.minutes,30.)>=15.:choices=[choices[0],5,choices[2],choices[3],choices[4]]
	return choices[(casts+day+fisher)%choices.size()]

func reel(sim)->bool:
	if fisher<0 or sim.selected!=fisher:return _no("先抛竿吧。")
	if not active(sim):return _no("等忙完再回来钓鱼吧。")
	if sim.pace<=0.:return _no("让时间继续走，鱼还在水里等你。")
	if not on_bank(sim.actor()) or sim.actor().p.distance_to(launch)>.08 or not _free(sim.actor()):
		stop(sim)
		return _no("挪了位置，先收起鱼线。")
	if not biting():
		stop(sim)
		return _no("鱼饵还挂着，再抛一竿吧。")
	var k:=_species(sim)
	var specimen:Array=FISH[k]
	var length:int=specimen[1]+posmod(casts*13+sim.date+fisher*3,specimen[2]-specimen[1]+1)
	caught={"species":k,"cm":length,"who":fisher,"day":Diary.day(sim)}
	stop(sim)
	error=""
	return true

func decide(sim,keep:bool)->bool:
	if caught.is_empty():return _no("这条鱼已经安顿好啦。")
	if not active(sim):return _no("稍后再来看看鱼获吧。")
	var k:int=caught.species
	var actor:int=caught.who
	if keep and not sim.bag.store_harvest("鲜鱼",1):return _no(sim.bag.error)
	var row:Dictionary=book.get(k,{"first":caught.day,"who":actor,"max":0,"kept":0,"released":0})
	row.max=maxi(row.max,caught.cm)
	row["kept" if keep else "released"]+=1
	book[k]=row
	var words:String="钓到一条 %d 厘米的%s，"%[caught.cm,FISH[k][0]]+("把鲜鱼收进了冰箱。" if keep else "看着它游回了河里。")
	caught={}
	sim.days.diary.record(sim,"岸钓",[actor],words)
	sim.note(words)
	sim.days.wave+=1
	error=""
	return true

func set_out(sim,cloth:int,plates:int)->bool:
	if not active(sim) or not at_shelter(sim.actor()):return _no("到河畔野餐亭里再铺开吧。")
	if not _free(sim.actor()):return _no("等手里的事忙完再来铺布吧。")
	if cloth not in range(MATS.size()) or plates not in range(DISHES.size()):return _no("选好野餐布和餐具。")
	exchange.reset_transient()
	mat=cloth
	dishes=plates
	host=sim.selected
	since=sim.time
	serving=-1
	party=[host]
	for i in 5:
		if i!=host and at_shelter(sim.people[i]) and _free(sim.people[i]):party.append(i)
	sim.days.wave+=1
	error=""
	return true

func clear_mat(sim)->void:
	exchange.reset_transient()
	if host<0:return
	host=-1
	party.clear()
	serving=-1
	sim.days.wave+=1

func seated(sim,who:int)->bool:
	return who in party and at_shelter(sim.people[who]) and _free(sim.people[who])

func eat(sim,packet:Dictionary,guest:int)->bool:
	# 按钮按下到松开之间可能已经派了新任务，不能等下一次 update 才检查离席。
	if not active(sim) or host<0 or not seated(sim,host):return _no("等大家坐好了再分吧。")
	if not seated(sim,sim.selected) or not seated(sim,guest):return _no("等两位都回到野餐布上再分吧。")
	var kitchen=sim.days.kitchen
	var index:=-1
	for i in kitchen.packs.size():
		if is_same(kitchen.packs[i],packet):index=i
	if index<0 or packet.box=="留饭" or packet.who!=sim.selected:return _no("没有带上这一份便当。")
	if guest==sim.selected:
		if not kitchen.eat_pack(sim,index):return _no(kitchen.error)
	elif not kitchen.share_pack(sim,index,guest):return _no(kitchen.error)
	exchange.cancel()
	serving=guest
	snack_at=sim.time
	var today:=Diary.day(sim)
	if not today in dates:dates.append(today)
	var people:Array=[sim.selected] if sim.selected==guest else [sim.selected,guest]
	var words:String="铺开%s野餐布，拿出%s，在河畔分了便当。"%[MATS[mat],DISHES[dishes]]
	sim.days.diary.record(sim,"野餐",people,words)
	sim.days.wave+=1
	error=""
	return true

func exchange_partners(sim)->Array:
	var out:Array=[]
	if not active(sim) or host<0 or not seated(sim,sim.selected):return out
	var packs=sim.days.kitchen.packs
	if exchange.box_kind(packs,sim.selected)=="":return out
	for i in party:
		if i==sim.selected or not seated(sim,i):continue
		if exchange.box_kind(packs,i)!="":out.append(i)
	return out

func exchange_preview(sim,partner:int,own_slot:int)->bool:
	error=""
	if not exchange.preview(sim,self,sim.days.kitchen,partner,own_slot):return _no(exchange.error)
	return true

func exchange_confirm(sim,token:int,guard:Callable=Callable())->bool:
	error=""
	if not exchange.confirm(sim,self,sim.days.kitchen,token,guard):return _no(exchange.error)
	sim.days.wave+=1
	return true

func update(sim,dt:float)->void:
	if host>=0:
		if not active(sim) or not seated(sim,host) or not seated(sim,sim.selected):
			clear_mat(sim)
		else:
			for who in party.duplicate():
				if not seated(sim,who):
					party.erase(who)
					exchange.cancel()
					if serving==who:serving=-1
					sim.days.wave+=1
	if fisher<0:return
	var a:Dictionary=sim.people[fisher]
	if not active(sim) or sim.selected!=fisher or not on_bank(a) or not _free(a) or a.p.distance_to(launch)>.08:
		stop(sim)
		return
	var before:=biting()
	waited+=dt/maxf(.01,sim.pace)
	if not before and biting():
		sim.say("浮漂沉下去啦，快提竿！")
		sim.days.wave+=1
	elif waited>delay+WINDOW:
		stop(sim)
		sim.say("鱼尾巴一摆，游远了。再试试吧。")

func save()->Dictionary:
	var data:={"version":1,"casts":casts,"book":book.duplicate(true),"catch":caught.duplicate(true),"mat":mat,"dishes":dishes,"dates":dates.duplicate()}
	var swapped:=exchange.save()
	if not swapped.is_empty():data["exchange"]=swapped
	return data

func restore(data:Dictionary)->bool:
	if data.is_empty():data={"version":1,"casts":0,"book":{},"catch":{},"mat":0,"dishes":0,"dates":[]}
	if data.size()<KEYS.size() or data.size()>KEYS.size()+OPTIONAL_KEYS.size() or not data.has_all(KEYS) or not is_same(data.version,1):return false
	for key in data:
		if key not in KEYS and key not in OPTIONAL_KEYS:return false
	if not data.casts is int or data.casts<0 or data.casts>2147483647 or not data.book is Dictionary:return false
	if not data.mat is int or data.mat not in range(MATS.size()) or not data.dishes is int or data.dishes not in range(DISHES.size()):return false
	if not data.dates is Array or not data["catch"] is Dictionary:return false
	var seen:={}
	for key in data.dates:
		if not Diary._date_ok(key) or seen.has(key):return false
		seen[key]=true
	var remaining:int=data.casts
	for i in data.book:
		if not i is int or i not in range(FISH.size()):return false
		var item:Variant=data.book[i]
		if not item is Dictionary or item.size()!=5 or not item.has_all(["first","who","max","kept","released"]):return false
		if not Diary._date_ok(item.first) or not item.who is int or item.who not in range(5):return false
		if not item.max is int or item.max<FISH[i][1] or item.max>FISH[i][2]:return false
		if not item.kept is int or item.kept<0 or item.kept>remaining:return false
		remaining-=item.kept
		if not item.released is int or item.released<0 or item.released>remaining or item.kept+item.released==0:return false
		remaining-=item.released
	var fish:Dictionary=data["catch"]
	if not fish.is_empty():
		if remaining<1 or fish.size()!=4 or not fish.has_all(["who","day","species","cm"]):return false
		if not Diary._date_ok(fish.day) or not fish.who is int or fish.who not in range(5):return false
		if not fish.species is int or fish.species not in range(FISH.size()):return false
		if not fish.cm is int or fish.cm<FISH[fish.species][1] or fish.cm>FISH[fish.species][2]:return false
	var loaded_exchange=Exchange.new()
	if data.has("exchange") and not loaded_exchange.restore(data.exchange):return _no(loaded_exchange.error)
	casts=data.casts
	mat=data.mat
	dishes=data.dishes
	dates=data.dates.duplicate()
	book=data.book.duplicate(true)
	caught=fish.duplicate(true)
	exchange=loaded_exchange
	# 直接复用账本读档时也要收起旧现场，校验失败则保持原状。
	fisher=-1
	waited=0.
	host=-1
	party.clear()
	serving=-1
	error=""
	return true
