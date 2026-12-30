extends RefCounted
## 四只暖箱共用生活日历。只在玩家操作时写账，读进度、看模型、回拍都不发收成。
const Food=preload("res://snow_street/kitchen_recipes.gd")
const Choices=preload("res://snow_street/companion_choices.gd")
const PLACE:="后院菜园"
const LANDING:=Vector2(4.15,-4.75)
const CROPS:=["胡萝卜","草莓"]
# 木廊北沿 Z -2.0255，柴架南沿 Z -8.281。暖箱之间保留能揭盖的空隙。
const BOX_Z:=[-2.99,-4.06,-5.13,-6.20]
const DEPTH:=.66
const BOXES:=4
const TREE:=4
const TEA:=5
const SITES:=6
const PERENNIALS:=["苹果","茶叶"]
const NAMES:=["苹果树","茶花圃"]
const ROOTS:=[Vector3(.90,.032,-7.29),Vector3(1.84,.032,-7.29)]
const EMPTY:=0
const SEED:=1
const SPROUT:=2
const FLOWER:=3
const READY:=4
const YESBI:=4
const WATER_LINES:=[
	"我数过啦，一棵都没漏！",
	"我慢慢浇，别把小芽冲歪了。",
	"这边的土也变深了，刚刚好。",
	"快看，叶子上挂了一颗小水珠！",
	"我小时候也这么爱喝水吗？"]
const FIELDS:=["crop","planted","owner","water"]
var beds:Array=[{},{},{},{}]
var grove:Array=[{},{}]
var measured:=false
var error:=""
var message:=""
# 短动作随换人、离开和读档消失，不占用人物行程。
var event:={}
var revision:=0

static func _serial(year:int,month:int,day:int)->int:
	return int(Time.get_unix_time_from_datetime_dict({"year":year,"month":month,"day":day})/86400)

static func today(sim)->int:
	return _serial(sim.year,sim.month,sim.date)

static func yield_of(crop:String)->int:
	if crop=="胡萝卜":return Food.SOUP["胡萝卜"]
	return 3 if crop=="草莓" else 2

static func site(index:int)->String:
	return "%d 号箱"%[index+1] if index<BOXES else NAMES[index-BOXES]

func plot(index:int)->Dictionary:
	return beds[index] if index<BOXES else grove[index-BOXES]

static func near(a:Dictionary)->bool:
	return a.zone==3 and a.stair<0. and a.p.x>=3.5 and a.p.x<=5.45 and a.p.y>=-8. and a.p.y<=-1.5

static func nearby(sim)->Array:
	var ids:=[]
	for i in sim.people.size():
		var a:Dictionary=sim.people[i]
		if i!=sim.selected and a.zone==3 and sim.nearby(sim.selected,i) and Choices.free_to_play(a):
			ids.append(i)
	return ids

func save()->Dictionary:
	return {"version":2,"beds":beds.duplicate(true),"measured":measured,"grove":grove.duplicate(true)}

static func _valid_bed(b:Variant,allowed:Array)->bool:
	if not b is Dictionary:return false
	if b.is_empty():return true
	if b.size()!=FIELDS.size() or not b.has_all(FIELDS):return false
	if not b.crop is String or b.crop not in allowed or not b.owner is int or b.owner not in range(5):return false
	if not b.planted is int or b.planted<_serial(2026,1,1) or b.planted>_serial(9999,12,31):return false
	if not b.water is Array or b.water.size()>2:return false
	var prev:int=b.planted-1
	for d in b.water:
		if not d is int or d<=prev or d>_serial(9999,12,31) or d-b.planted>2:return false
		prev=d
	return true

func restore(d:Dictionary)->bool:
	if not d.is_empty():
		if not d.has_all(["version","beds","measured"]):return false
		if not d.version is int or d.version not in [1,2] or not d.measured is bool:return false
		if d.size()!=(3 if d.version==1 else 4):return false
		if not d.beds is Array or d.beds.size()!=BOXES:return false
		for bed in d.beds:
			if not _valid_bed(bed,CROPS):return false
		if d.version==2:
			if not d.get("grove") is Array or d.grove.size()!=PERENNIALS.size():return false
			for j in PERENNIALS.size():
				if not _valid_bed(d.grove[j],[PERENNIALS[j]]):return false
	beds=d.get("beds",[{},{},{},{}]).duplicate(true)
	grove=d.get("grove",[{},{}]).duplicate(true)
	measured=d.get("measured",false)
	error=""
	message=""
	event={}
	revision+=1
	return true

## 一夜算两格，浇水加一格，每天一次。连续两天照料，第二次跨日可收，否则第三次。
func growth_points(sim,index:int)->int:
	if index not in range(SITES) or plot(index).is_empty():return 0
	var bed:=plot(index)
	var day:=today(sim)
	var growth:=2*maxi(0,day-bed.planted)
	for d in bed.water:
		if d<=day:growth+=1
	return mini(6,growth)

func stage(sim,index:int)->int:
	if index not in range(SITES) or plot(index).is_empty():return EMPTY
	return SEED+growth_points(sim,index)/2

## 每种只列到足够本次用量。这里只指路，不挪走收成，也不把未采摘的原料算进冰箱。
func ready_for(sim,missing:Dictionary)->Array[int]:
	var ids:Array[int]=[]
	if not sim.days.purse.unlocked or sim.days.tale.active():return ids
	var wanted:=missing.duplicate()
	for i in SITES:
		if stage(sim,i)!=READY:continue
		var name:String=plot(i).crop
		if wanted.get(name,0)<=0:continue
		ids.append(i)
		wanted[name]-=yield_of(name)
	return ids

func watered(sim,index:int)->bool:
	return index in range(SITES) and not plot(index).is_empty() and today(sim) in plot(index).water

func caption(sim,index:int)->String:
	if index in [TREE,TEA]:
		return ["等照料","养枝中","发新芽","开花了","可摘果" if index==TREE else "可采茶"][stage(sim,index)]
	match stage(sim,index):
		EMPTY:return "空箱"
		SEED:return "等发芽"
		SPROUT:return "冒芽了"
		FLOWER:return "开花了" if beds[index].crop=="草莓" else "长叶了"
	return "可收获"

func _fail(reason:String)->bool:
	error=reason
	return false

func _check(sim,index:int,helpers:Array)->bool:
	if index not in range(SITES):return _fail("找不到这块地。")
	if not sim.days.purse.unlocked or sim.days.tale.active():return _fail("等圣诞午饭后，再来种点什么吧。")
	if sim.meeting or sim.story>0. or sim.days.night.active>=0:return _fail("先陪大家忙完吧。")
	if not near(sim.actor()):return _fail("先到后院菜园的田埂上吧。")
	if not Choices.free_to_play(sim.actor()):return _fail("等手头的事忙完再来吧。")
	var present:=nearby(sim)
	for i in helpers:
		if not i is int or i not in present or helpers.count(i)!=1:return _fail("搭档没在身边或正忙，换一位或自己来吧。")
	return true

func _record(sim,index:int,people:Array,kind:String,crop:String,words:String)->bool:
	error=""
	message=words
	event={"kind":kind,"bed":index,"people":people,"crop":crop,"book":false}
	revision+=1
	sim.days.diary.record(sim,"菜园",people,site(index)+" · "+words)
	sim.days.wave+=1
	sim.say(words)
	return true

func plant(sim,index:int,crop:String)->bool:
	if not _check(sim,index,[]):return false
	if index>=BOXES:return _fail("这里已有树苗，给它浇水吧。")
	if not beds[index].is_empty():return _fail("这只箱子已经种好了。")
	if crop not in CROPS or crop not in Food.MATERIALS:return _fail("种子袋里没有这一种。")
	beds[index]={"crop":crop,"planted":today(sim),"owner":sim.selected,"water":[]}
	return _record(sim,index,[sim.selected],"plant",crop,"种下了"+crop+"，明天来看看小芽吧。")

func water(sim,index:int,helper:=-1)->bool:
	var helpers:Array=[] if helper==-1 else [helper]
	if not _check(sim,index,helpers):return false
	var stage_now:=stage(sim,index)
	if stage_now==EMPTY:
		if index<BOXES:return _fail("先挑一袋种子吧。")
		# 旧档进入时已有树苗，第一次浇水才开始计算这一茬。
		grove[index-BOXES]={"crop":PERENNIALS[index-BOXES],"planted":today(sim),"owner":sim.selected,"water":[]}
	if stage_now==READY:return _fail("已经长好啦，直接收吧。")
	var bed:=plot(index)
	var day:=today(sim)
	if day<bed.planted or (not bed.water.is_empty() and bed.water.back()>=day):return _fail("泥土还是湿的，留到明天再浇吧。")
	bed.water.append(day)
	var words:String="给"+(site(index) if index>=BOXES else bed.crop)+"浇好了水。"
	if helper>=0:words+="\n"+sim.HEROES[helper]+"　"+WATER_LINES[helper]
	return _record(sim,index,[sim.selected]+helpers,"water",bed.crop,words)

func harvest(sim,index:int,helpers:Array=[])->bool:
	if not _check(sim,index,helpers):return false
	if stage(sim,index)!=READY:return _fail("等长好了再来收吧。")
	var crop:String=plot(index).crop
	var amount:=yield_of(crop)
	var people:Array=[sim.selected]+helpers
	if not sim.bag.store_harvest(crop,amount):
		return _fail("冰箱没能收下，先留在地里。")
	if index<BOXES:beds[index]={}
	else:
		# 只摘果和嫩叶，原树留在地里，自然进入下一茬。
		var bed:=plot(index)
		bed.planted=today(sim)
		bed.water=[]
	var words:="收了 %d 份%s，放进了冰箱。"%[amount,crop]
	if crop=="胡萝卜" and YESBI in people:
		measured=true
		words+="Yesbi 拿来一把尺子，要跟大萝卜比身高。"
	return _record(sim,index,people,"harvest",crop,words)

## 比身高摆拍只借出道具，不再结算收成。第一次踮脚，重赛让大萝卜也垫本书。
func portrait(sim,book:bool)->bool:
	if not measured:return _fail("下次约 Yesbi 一起拔萝卜吧。")
	var helpers:Array=[] if sim.selected==YESBI else [YESBI]
	if not _check(sim,0,helpers):return false
	event={"kind":"portrait","bed":0,"people":[sim.selected]+helpers,"crop":"胡萝卜","book":book}
	error=""
	message="Yesbi　它也可以垫一本书。我们再量一次！" if book else "Yesbi　我也是萝卜，叶子当然要算！"
	sim.say(message)
	return true
