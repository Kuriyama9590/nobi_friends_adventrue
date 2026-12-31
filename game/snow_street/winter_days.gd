extends RefCounted
## 与生活存档同进同退。已支付、已交付和已拥有的记录只认账本。
const Ledger=preload("res://snow_street/errands.gd")
const LABELS={"globe":"雪夜水晶球","lamps":"星星灯串","tea":"冬青茶具","rose":"莓果来信","mint":"薄荷松林","ginger":"姜饼派对"}
const USE={"globe":["客厅","摇一摇水晶球"],"lamps":["圣诞树","拨亮星星灯"],"tea":["餐桌","一起喝茶"]}
const CLOTHES=["rose","mint","ginger"]
const HOT=["胡萝卜浓汤","热可可"]
const Visits=preload("res://snow_street/winter_visits.gd")
const EveMemory=preload("res://snow_street/eve_memory.gd")
const Tale=preload("res://snow_street/tale_state.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const Duet=preload("res://snow_street/duet_memory.gd")
const Kitchen=preload("res://snow_street/kitchen_book.gd")
const Garden=preload("res://snow_street/patch_garden.gd")
const Habits=preload("res://snow_street/friend_habits.gd")
const River=preload("res://snow_street/river_days.gd")
const Bonds=preload("res://snow_street/family_bonds.gd")
const Market=preload("res://snow_street/weekend_market.gd")
const Craft=preload("res://snow_street/family_craft.gd")
const Furniture=preload("res://snow_street/family_furniture.gd")
const Wall=preload("res://snow_street/photo_wall.gd")
const Mail=preload("res://snow_street/family_mail.gd")
const Games=preload("res://snow_street/home_games.gd")
const Calendar=preload("res://snow_street/family_calendar.gd")
const Tea=preload("res://snow_street/tea_neighbours.gd")
const Savings=preload("res://snow_street/family_savings.gd")
const Puzzle=preload("res://snow_street/family_puzzle.gd")
const FAMILY={
	"diary":Diary,"duet":Duet,"kitchen":Kitchen,"garden":Garden,"habits":Habits,"river":River,
	"bonds":Bonds,"market":Market,"craft":Craft,"furniture":Furniture,"mail":Mail,
	"games":Games,"calendar":Calendar,"tea":Tea,"savings":Savings,"puzzle":Puzzle,
	"wall":Wall,
}
var wall:=Wall.new()
var savings:=Savings.new()
var puzzle:=Puzzle.new()
var calendar:=Calendar.new()
var tea:=Tea.new()
var games:=Games.new()
var mail:=Mail.new()
var furniture:=Furniture.new()
var craft:=Craft.new()
var market:=Market.new()
var bonds:=Bonds.new()
var river:=River.new()
var habits:=Habits.new()
var garden:=Garden.new()
var diary:=Diary.new()
var duet:=Duet.new()
var kitchen:=Kitchen.new()
var night:=Visits.new()
var eve:=EveMemory.new()
var tale:=Tale.new()
const Purse=preload("res://snow_street/carrot_purse.gd")
var purse:=Purse.new()
var ledger:=Ledger.new(purse)
var placed:Array=[]
# 新开故事先只摆日常衣物，旧试玩中已经在用的款式随旧档保留。
var first_christmas:=false
const FESTIVE:=[1,2,3,5,6]
var favorite:Array=[]
var photos:Array=[]
var shared:=""
var visits:=0
var wishes:=true
var last_moment:=""
var using:=""
var until:=0.
# 自由留影也保留。主题在 8 个地点和 5 位伙伴之间轮转。
const TRAIL=["圣诞树","听雪亭","雪灯桥","游戏室","灯笼广场","温泉","静雪花园","客厅"]
# 原本的 40 张邀请按角色和地点轮换。额外雪景只附在照片上，不影响原进度。
const SNOW_CARDS=["小雪 · 日间 · Nobi 和 Bobo","纷雪 · 日间 · 任意三只","小雪 · 夜间 · Bibi 和 Yesbi","纷雪 · 夜间 · 五只到齐"]
static func snow_card(minutes:float)->int:
	return (2 if minutes<360. or minutes>=1140. else 0)+int(fmod(minutes,30.)>=15.)

static func earned_card(minutes:float,framed:int)->int:
	var card:=snow_card(minutes)
	var required:int=[3,0,20,31][card]
	if card==1:
		var count:=0
		for i in 5:
			if framed&(1<<i):count+=1
		return card if count>=3 else -1
	return card if (framed&required)==required else -1

func snow_collection()->Array:
	var collected:=[]
	for pic in photos:
		if pic.has("snow") and pic.snow not in collected:collected.append(pic.snow)
	return collected

var stamps:=0
var tracking:=false
# 只跟本次从手帐发出的任务。读档、路过同名地点或撤单都不自动摆拍。
var _photo_walk:Dictionary={}
var portrait:Dictionary={}
var wave:=0

func postcard(sim)->String:
	return sim.HEROES[stamps%5]+"  ·  "+TRAIL[stamps%TRAIL.size()]

# 邀约站在亭前石径、矮篱外和棋桌前。避开亭台、垂铃与玩具屋门边的半墙。
# 只改手帐邀请的目的地。拉铃、泡澡、玩小火车和旧档的主题半径仍按原地标。
const PHOTO_SPOTS:={"听雪亭":Vector2(5.46,55.43),"温泉":Vector2(12.6,-4.9),"游戏室":Vector2(13.66,6.26)}

func start_photo(sim,phone:=false)->bool:
	if sim.selected!=stamps%5:return false
	var name:String=TRAIL[stamps%TRAIL.size()]
	var loc:Array=sim.Plan.PLACES[name]
	var point:Vector2=PHOTO_SPOTS.get(name,Vector2(loc[1],loc[2]))
	if not sim.order(loc[0],point,name,true,"","",0.,true):return false
	portrait.clear()
	_photo_walk=sim.actor().tasks.back()
	tracking=true
	sim.say("到了以后，找个喜欢的角度，在菜单里点「拍照」。" if phone else "到了以后，找喜欢的角度按 P")
	wave+=1
	return true

func finish_walk(sim,i:int,task:Dictionary)->void:
	if not is_same(task,_photo_walk):return
	_photo_walk={}
	if not tracking or i!=sim.selected or not in_frame(sim) or not sim.actor().tasks.is_empty():return
	portrait={"who":i,"spot":sim.actor().p,"face":sim.actor().face,"aim":NAN,"time":0.}

func release_pose()->void:
	_photo_walk={}
	portrait.clear()

func in_frame(sim)->bool:
	if sim.selected!=stamps%5:return false
	var place:Array=sim.Plan.PLACES[TRAIL[stamps%TRAIL.size()]]
	var a:Dictionary=sim.actor()
	return a.zone==place[0] and a.stair<0. and a.p.distance_to(Vector2(place[1],place[2]))<2.6

func add_print(id:String,label:String,hit:bool,card:=-1)->void:
	if hit:
		label="★  "+label
		stamps+=1
		tracking=false
		release_pose()
	var photo:={"id":id,"label":label}
	if card>=0:photo.snow=card
	photos.push_front(photo)
	wave+=1

# 这轮只用现有菜谱和物品。记住招待过谁，无需玩家重新领取回礼。
const TASTES={
	"栗色小熊":{"dish":"胡萝卜浓汤","gift":"苹果","note":"把空碗又往锅边推了一点。"},
	"赤狐":{"dish":"热可可","gift":"牛奶","note":"把杯沿的可可胡子舔干净了。"},
	"三花猫":{"dish":"草莓牛奶","gift":"鸡蛋","note":"捞起杯底最后一粒草莓。"},
	"大熊猫":{"dish":"姜饼","gift":"茶叶","note":"把星星尖留到最后才吃。"},
	"垂耳犬":{"dish":"胡萝卜浓汤","gift":"面粉","note":"喝完才发现耳朵尖沾了汤。"},
	"花栗鼠":{"dish":"姜饼","gift":"草莓","note":"两边脸颊各藏了半块姜饼。"}
}
var treats:={}
var guest:=""
var visiting:=""
var focus_owner:=-1
var thanks:={}
const REPLIES={
	"栗色小熊":"亭子前干干净净，踩上去都舍不得！",
	"赤狐":"热可可送到的时候还冒着泡呢，下回换我请你们喝。",
	"三花猫":"花盆和小灯都排好队啦，晚上路过记得来看呀。",
	"大熊猫":"奖券整整齐齐码好啦，下回记得来换小夜灯哦。",
	"垂耳犬":"有你们在门口，我能去滑一小圈啦。",
	"花栗鼠":"桥上九盏小灯亮起来啦，晚上走过头顶亮晶晶的！"
}

func invite(who:String)->bool:
	if who!="" and who not in ledger.history:return false
	guest=who
	wave+=1
	return true


func daily_home()->bool:
	return tale.key==Tale.DAILY

func _soup_reserved(sim)->bool:
	return tale.key=="meal" and tale.line==0 and sim.done.get("tale_served",false) and not sim.done.get("tale_soup_shared",shared=="胡萝卜浓汤")

func _can_serve(sim,dish:String)->bool:
	var reserved:=1 if dish=="胡萝卜浓汤" and _soup_reserved(sim) else 0
	return sim.bag.quantity(7,dish)>reserved

func party_food(sim)->String:
	if guest!="":
		var dish:String=TASTES[guest].dish
		if _can_serve(sim,dish):return dish
	return warm(sim)

# 与厨房取料顺序一致。可可是直接摆上桌的饮品，只看本人和公共包。
func supper_plan(sim)->Dictionary:
	if guest=="":return {}
	var dish:String=TASTES[guest].dish
	var ready:=_can_serve(sim,dish)
	var needs:Dictionary=sim.Pantry.RECIPES.get(dish,{"热可可":1})
	var missing:=[]
	var cost:=0
	if not ready:
		for item in needs:
			var left:int=needs[item]
			for box in ([sim.selected,5] if dish=="热可可" else [sim.selected,5,6]):
				left-=sim.bag.items(box).get(item,0)
			for unit in maxi(0,left):
				missing.append(item)
				cost+=sim.Pantry.PRICES[item]
	var cook:=-1
	for i in 5:
		for step in sim.people[i].tasks:
			if (step.kind=="烹饪" and step.item==dish) or (step.kind=="摆热可可" and dish=="热可可"):
				cook=i
	return {"dish":dish,"ready":ready,"cost":cost,"missing":missing,"cook":cook}

func prepare_guest(sim)->bool:
	var plan:=supper_plan(sim)
	if plan.is_empty() or plan.ready or plan.cook>=0:return false
	if sim.bag.money<plan.cost:
		sim.say("萝卜币不够，先去帮个忙，或直接团聚吧")
		return false
	if sim.actor().tasks.size()+plan.missing.size()+1>24:
		sim.say("待办放不下，先完成几件吧")
		return false
	for item in plan.missing:
		sim.visit("便利店",true,"购物",item,1.1,true)
		sim.actor().tasks.back().supper=plan.dish
	if plan.dish=="热可可":sim.visit("餐桌",true,"摆热可可","",1.6,true)
	else:sim.visit("厨房",true,"烹饪",plan.dish,5.,true)
	sim.actor().tasks.back().supper=plan.dish
	sim.say(sim.HEROES[sim.selected]+" 来准备"+plan.dish)
	wave+=1
	return true

func has_look(index:int,who:=-1)->bool:
	if index==12:return true
	if index==11:return tale.has_christmas_clothes()
	if first_christmas and index in FESTIVE and not tale.has_christmas_clothes():return false
	if index==10:return who in range(5) and purse.unlocked and purse.has(who)
	return index>=0 and (index<7 or (index<10 and CLOTHES[index-7] in ledger.owned))

func buy(sim,key:String,who:=-1)->bool:
	if who not in range(-1,5):return false
	if not ledger.purchase(key,sim.bag):
		if key not in LABELS:sim.say("找不到这件东西了。")
		elif key in ledger.owned:sim.say(LABELS[key]+"已经买过啦。")
		else:sim.say(LABELS[key]+"要 %d 枚萝卜币，咱们还差 %d 枚。"%[Ledger.PRICES[key],Ledger.PRICES[key]-sim.bag.money])
		return false
	if key in USE:placed.append(key)
	else:sim.people[sim.selected if who<0 else who].look=7+CLOTHES.find(key)
	sim.note(("已摆好" if key in USE else "已穿上")+LABELS[key]+"  ·  全家可用")
	wave+=1
	return true

func toggle(sim,key:String)->void:
	if key not in ledger.owned or key not in USE:return
	if key in placed:
		placed.erase(key)
		if using==key:using=""
		sim.say("收好了，随时可以再摆出来")
	else:
		placed.append(key)
		sim.say("已摆好"+LABELS[key])
	wave+=1

func reserve(sim,token:String)->int:
	for i in 5:
		for task in sim.people[i].tasks:
			if task.kind=="街坊委托" and task.item==token:return i
	return -1

func offer(token:String)->Dictionary:
	for entry in ledger.offers():
		if entry.token==token:return entry
	return {}

func accept(sim,token:String)->bool:
	var job:=offer(token)
	if job.is_empty():
		sim.say("委托已经换了，请重新看看「街坊来信」。")
		return false
	if reserve(sim,token)>=0:
		sim.say("这封信已经有人接啦")
		return false
	var i:int=sim.selected
	var buy_first:bool=job.item!="" and not sim.bag.items(i).has(job.item) and not sim.bag.items(5).has(job.item)
	var n:=2 if buy_first else 1
	if sim.actor().tasks.size()+n>24:
		sim.say("待办放不下啦，先做完几件吧")
		return false
	if buy_first:
		if sim.bag.money<sim.Pantry.PRICES[job.item]:
			sim.say("萝卜币不足，可以先帮街坊做一件不用买东西的事")
			return false
		sim.visit("便利店",true,"购物",job.item,1.1,true)
		sim.actor().tasks.back()["delivery"]=token
	var p:Array=sim.Plan.PLACES[job.place]
	sim.queue(i,p[0],Vector2(p[1],p[2]),job.label,"街坊委托",token,2.4)
	sim.say(sim.HEROES[i]+(" 先去便利店，再去" if buy_first else " 去")+job.place+"找"+Ledger.name_of(job.who))
	wave+=1
	return true

func finish(sim,i:int,token:String)->bool:
	var job:=offer(token)
	if job.is_empty():
		sim.say("这张委托已经结清")
		return false
	var p:Array=sim.Plan.PLACES[job.place]
	var a:Dictionary=sim.people[i]
	if a.zone!=p[0] or a.p.distance_to(Vector2(p[1],p[2]))>.25:
		sim.say("还没到约好的地方")
		return false
	if not ledger.finish(token,i,sim.bag):
		sim.say(ledger.error)
		return false
	if job.place=="雪灯桥" and job.who=="花栗鼠":sim.done.bridge_lights=true
	thanks[i]={"name":job.who,"p":a.p,"end":sim.time+3.5}
	var old_serial:=mail.serial
	mail.thanks(sim,i,job)
	var again:bool=ledger.history.get(job.who,0)>1
	var message:String=Ledger.name_of(job.who)+"  「"+("又见到你啦，" if again else "谢谢你，")+sim.HEROES[i]+"！」  萝卜币 +%d"%job.pay
	if daily_home() and mail.serial>old_serial and Mail.enabled(sim) and Calendar.next_day(Diary.day(sim))>0:
		message+="　明天到玄关收信吧。"
	sim.note(message)
	wave+=1
	return true

func warm(sim)->String:
	for food in HOT:
		if _can_serve(sim,food):return food
	return ""

func promise(sim,phone:=false)->String:
	if sim.story>0:return "菜单 → 拍照，留一张团聚照" if phone or daily_home() else "按 P 留一张团聚照"
	if sim.meeting:return "等最后一只回家"
	if warm(sim)!="":return "热乎乎的，叫大家回家吧"
	for i in 5:
		if sim.bag.items(i).has("热可可"):return sim.HEROES[i]+" 带着热可可"
	if guest!="":return "等"+Ledger.name_of(guest)+"来做客"
	if last_moment!="":return "冬日手帐   ·   再聚一次"
	return "Bibi 想暖暖爪子"

func cocoa(sim)->bool:
	var i:int=sim.selected
	var held:bool=sim.bag.items(i).has("热可可") or sim.bag.items(5).has("热可可")
	if sim.actor().tasks.size()>(23 if held else 22):
		sim.say("待办太多，先做完几件吧")
		return false
	if not held:
		if sim.bag.money<sim.Pantry.PRICES["热可可"]:
			sim.say("萝卜币不够了，先去看看街坊来信吧")
			return false
		sim.visit("便利店",true,"购物","热可可",1.1,true)
	sim.visit("餐桌",true,"摆热可可","",1.6,true)
	sim.say(sim.HEROES[i]+" 会把热可可带到餐桌")
	return true

func serve(sim,i:int)->bool:
	var src:=i if sim.bag.items(i).has("热可可") else 5
	if not sim.bag.transfer(src,7,"热可可"):
		sim.say("没带热可可，去便利店买一份吧")
		return false
	sim.note(sim.HEROES[i]+" 给大家留了热可可")
	return true

func reunion(sim)->void:
	# 晚饭的汤和稍后自由活动招待客人的菜分开记。下一次围炉会覆盖 shared。
	var reserve:bool=_soup_reserved(sim) and not tale.away
	shared="胡萝卜浓汤" if reserve else party_food(sim)
	visiting="" if reserve else guest
	if not reserve:guest=""
	var taste:Dictionary=TASTES.get(visiting,{})
	var gift:String=taste.gift if visiting!="" and shared==taste.dish else ""
	if shared!="" and sim.bag.share_meal(shared,gift):
		sim.dirty_dishes+=1
		if daily_home():preload("res://snow_street/breakfast.gd").ate(sim,shared)
	else:shared=""
	if reserve and shared=="胡萝卜浓汤":sim.done.tale_soup_shared=true
	if visiting=="":
		last_moment={"热可可":"Bibi 把第一杯热可可递给了 Yesbi","胡萝卜浓汤":"大家分了一锅汤，Banban 舔干净了小碗","":"五小只挤在树旁，暖烘烘的"}[shared]
	elif shared!="" and gift!="":
		treats[visiting]=treats.get(visiting,0)+1
		last_moment=Ledger.name_of(visiting)+taste.note+"  公共包 +"+gift
	else:
		last_moment=Ledger.name_of(visiting)+"来做客，"+("大家一起喝了"+shared if shared!="" else "树下又挤进了一位朋友")
	visits+=1
	sim.note(last_moment)
	wave+=1

func use(sim,key:String,who:=-1)->bool:
	if key not in placed:
		sim.say("这件东西已经收起来了")
		return false
	using=key
	focus_owner=sim.selected if who<0 else who
	until=sim.time+7.
	sim.note({"globe":"小雪人身边下起了雪","lamps":"星星一盏一盏地亮了","tea":"小茶壶冒出了白汽"}[key])
	return true

func save()->Dictionary:
	var data:={"night":night.save(),"treats":treats.duplicate(),"stamps":stamps,"tracking":tracking,"guest":guest,"visiting":visiting,"ledger":ledger.dump(),"placed":placed.duplicate(),"favorite":favorite.duplicate(),"shared":shared,
		"visits":visits,"wishes":wishes,"last_moment":last_moment,"photos":photos.duplicate(true),"eve":eve.save(),"tale":tale.save(),"purse":purse.save(),"first_christmas":first_christmas}
	for key in FAMILY:data[key]=get(key).save()
	return data

func restore(data:Dictionary)->bool:
	if data.is_empty():return true
	var source:Dictionary=data.duplicate(true)
	var example:=save()
	example.erase("night")
	example.erase("eve")
	example.erase("tale")
	example.erase("purse")
	# 旧存档缺少新玩法时从空白开始。整份账本通过校验后才替换生活中的对象。
	var family:={}
	for key in FAMILY:
		example.erase(key)
		family[key]=FAMILY[key].new()
		if source.has(key) and (not source[key] is Dictionary or not family[key].restore(source[key])):return false
	if not source.has("first_christmas"):source.first_christmas=false
	var loaded:=Visits.new()
	if source.has("night") and not loaded.restore(source.night):return false
	var loaded_eve:=EveMemory.new()
	if source.has("eve") and not loaded_eve.restore(source.eve):return false
	var loaded_tale:=Tale.new()
	if source.has("tale") and not loaded_tale.restore(source.tale):return false
	var wallet:=Purse.new()
	if source.has("purse") and not wallet.restore(source.purse):return false
	if source.has("purse") and wallet.unlocked!=loaded_tale.at_leisure():return false
	if loaded_tale.key==Tale.DAILY and (not source.has("purse") or source.first_christmas):return false
	if loaded_tale.key=="end" and not source.has("purse"):wallet.unlock()
	if not source.has("treats"):source.treats={}
	if not source.has("stamps"):source.stamps=0
	if not source.has("tracking"):source.tracking=false
	for optional in ["guest","visiting"]:
		if not source.has(optional):source[optional]=""
	for key in example:
		if not source.has(key) or typeof(source[key])!=typeof(example[key]):return false
	var loaded_ledger:=Ledger.new(purse)
	if not loaded_ledger.restore(source.ledger):return false
	if not Mail.Travel.valid_receipts(family.mail,family.kitchen,wallet.unlocked):return false
	for row in family.mail.letters:
		if row.type=="neighbour" and row.sender not in loaded_ledger.history:return false
	if source.stamps<0 or source.stamps>source.photos.size():return false
	for key in ["guest","visiting"]:
		if source[key]!="" and not loaded_ledger.history.has(source[key]):return false
	var left:int=source.visits
	for who in source.treats:
		var count:Variant=source.treats[who]
		if who not in TASTES or who not in loaded_ledger.history or not count is int or count<=0 or count>left:return false
		left-=count
	if source.visits<0:return false
	if source.shared!="" and source.shared not in HOT and (source.visiting=="" or source.shared!=TASTES[source.visiting].dish):return false
	for key in source.placed:
		if key not in USE or key not in loaded_ledger.owned or source.placed.count(key)>1:return false
	if source.favorite.size() not in [0,5]:return false
	for who in source.favorite.size():
		var index:Variant=source.favorite[who]
		if not index is int or index<0:return false
		if index==12:continue
		if index==11 or source.first_christmas and index in FESTIVE:
			if not loaded_tale.has_christmas_clothes():return false
			continue
		if index==10:
			if not wallet.has(who):return false
		elif index>=7 and (index>=10 or CLOTHES[index-7] not in loaded_ledger.owned):return false
	var prints:={}
	for pic in source.photos:
		if not pic is Dictionary or not pic.has_all(["id","label"]):return false
		if pic.has("snow") and (not pic.snow is int or pic.snow not in range(SNOW_CARDS.size())):return false
		if not pic.id is String or not pic.id.is_valid_int() or not pic.label is String:return false
		if pic.has("image_sha256") and not Wall.valid_hash(pic.image_sha256):return false
		prints[pic.id]=true
	if not family.wall.linked(source.photos,loaded_tale.key==Tale.DAILY):return false
	if not family.puzzle.board.is_empty():
		var board:Dictionary=family.puzzle.board
		var picture:String=board.photo
		if board.has("work"):
			var original:Dictionary=family.craft.entry(board.work)
			if original.is_empty():return false
			picture=original.design.photo
		# 底图编号与相册记录一起存读。换机暂缺的照片文件只影响显示。
		if picture!="" and not prints.has(picture):return false
		if not Puzzle.unlocked(family.mail,board.scene):return false
	for side in Furniture.PRINTS:
		if family.furniture.details.has(side) and not prints.has(family.furniture.details[side]):return false
	for page in family.diary.pages.values():
		for id in page.photos:
			if not prints.has(id):return false
	# 背包和委托持有这个钱包。局部读回日程也要保留引用，不在这里叠加余额。
	if not purse.restore(wallet.save()):return false
	release_pose()
	for key in family:set(key,family[key])
	for key in example:
		if key!="ledger":set(key,source[key])
	ledger=loaded_ledger
	last_moment=Ledger.caption(last_moment)
	night=loaded
	eve=loaded_eve
	tale=loaded_tale
	return true
