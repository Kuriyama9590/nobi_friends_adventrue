extends RefCounted
## 河畔野餐交换盒。交换只改两条便当记录的携带者和落位，不动配方、份数或切片。
const Diary=preload("res://snow_street/family_diary.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const PORTABLE:=["竹编盒","兔耳盒"]
const SLOTS:=["主格","左格","右格"]
const MAX_SWAPS:=2147483647
const REACTIONS:=[
	{"picnic":"早盯上你这格了，看着最管饱。","again":"才不是贪吃，就想再跟你换嘛。"},
	{"picnic":"这格最合我眼缘，先归我保管。","again":"又来找我，你这算回头客了吧？"},
	{"picnic":"猜你舍不得这格，我偏挑它。","again":"怎么又来换，惦记我剩下的？"},
	{"picnic":"就冲这格最上镜，先留着拍照。","again":"还专找我换，行，我憋着不笑。"},
	{"picnic":"挨个看过才选你这格，准没错！","again":"再换一回也行，我肯定接得住！"}]
const FIELDS:=["version","history"]

var history:={}
var session:={}
var receipt:={}
var error:=""
var _serial:=0

static func portable(parcel:Dictionary)->bool:
	return parcel.get("box","") in PORTABLE and not parcel.has("place")

static func _pair_key(first:int,second:int)->String:
	return "%d:%d"%[mini(first,second),maxi(first,second)]

func _fail(text:String)->bool:
	error=text
	return false

func box_kind(packs:Array,who:int)->String:
	var found:=""
	for parcel:Dictionary in packs:
		if parcel.get("who",-1)!=who or not portable(parcel):continue
		if found=="" : found=parcel.box
		elif found!=parcel.box:return ""
	return found

func slots(packs:Array,who:int)->Array:
	var result:Array=[]
	for parcel:Dictionary in packs:
		if parcel.get("who",-1)==who and portable(parcel) and parcel.get("slot",-1) in range(SLOTS.size()):
			result.append(parcel)
	result.sort_custom(func(a,b):return int(a.slot)<int(b.slot))
	return result

func partner_choice(packs:Array,who:int)->Dictionary:
	var occupied:=slots(packs,who)
	if occupied.is_empty():return {}
	return occupied[posmod(who,occupied.size())]

func _parcel_at(packs:Array,who:int,box:String,slot:int)->Dictionary:
	for parcel:Dictionary in packs:
		if parcel.get("who",-1)==who and parcel.get("box","")==box and parcel.get("slot",-1)==slot and portable(parcel):
			return parcel
	return {}

static func _entry_snapshot(entry:Dictionary)->Dictionary:
	var data:Dictionary={}
	for key in ["plan","chef","helper","title","cut","used","tasted","prints"]:
		if entry.has(key):data[key]=entry[key].duplicate(true) if entry[key] is Dictionary or entry[key] is Array else entry[key]
	for key in ["prepared","slice_order","harvest","relay"]:
		if entry.has(key):data[key]=entry[key].duplicate(true) if entry[key] is Dictionary or entry[key] is Array else entry[key]
	return data

func _snapshot(kitchen,parcel:Dictionary)->Dictionary:
	var id:Variant=parcel.get("id",-1)
	if not id is int or id<0 or id>=kitchen.entries.size():return {}
	var entry:Dictionary=kitchen.entries[id]
	var plan:Variant=entry.get("plan",{})
	if not plan is Dictionary or not Recipes.valid(plan):return {}
	var result:=Recipes.resolve(plan)
	if result.is_empty() or not Recipes.table_food(result.dish):return {}
	var pieces:Dictionary=kitchen.box_pieces(parcel.who,parcel.box)
	return {"packet":parcel.duplicate(true),"entry":_entry_snapshot(entry),"id":id,
		"dish":result.dish,"plan":plan.duplicate(true),"cut":entry.cut,
		"has_piece":pieces.has(parcel.slot),"piece":int(pieces.get(parcel.slot,-1))}

func _menu_snapshot(river)->Dictionary:
	return {"host":river.host,"mat":river.mat,"dishes":river.dishes,"since":river.since,
		"party":river.party.duplicate()}

func _seated(sim,river,who:int)->bool:
	return who in range(5) and river.host>=0 and river.seated(sim,who) and river.seated(sim,river.host)

func preview(sim,river,kitchen,partner:int,own_slot:int)->bool:
	error=""
	var player:int=sim.selected
	if not is_same(river,sim.days.river) or not is_same(kitchen,sim.days.kitchen):
		return _fail("厨房或河畔菜单已经换了，请重新打开。")
	if not river.active(sim) or partner not in range(5) or partner==player \
			or not _seated(sim,river,player) or not _seated(sim,river,partner):
		return _fail("两位都坐好以后，才能交换一格。")
	if own_slot not in range(SLOTS.size()):
		return _fail("先挑自己要换出去的一格。")
	var packs:Array=kitchen.packs
	if box_kind(packs,player)=="" or box_kind(packs,partner)=="":
		return _fail("两位各带一只随身便当盒，才能交换。")
	var own:Dictionary=_parcel_at(packs,player,box_kind(packs,player),own_slot)
	var theirs:Dictionary=partner_choice(packs,partner)
	if own.is_empty():return _fail("这一格已经没有便当了，重新选一格吧。")
	if theirs.is_empty():return _fail("伙伴的随身便当盒里没有可换的菜。")
	var left:=_snapshot(kitchen,own)
	var right:=_snapshot(kitchen,theirs)
	if left.is_empty() or right.is_empty():return _fail("这一格暂时不能交换，再看看别的便当。")
	_serial+=1
	session={"token":_serial,"player":player,"partner":partner,"kitchen":kitchen.get_instance_id(),
		"river":river.get_instance_id(),"menu":_menu_snapshot(river),"pack_count":packs.size(),
		"packs":packs.duplicate(true),"entries":kitchen.entries.duplicate(true),
		"_left":own,"_right":theirs,"left":left,"right":right}
	return true

func _unchanged(sim,river,kitchen,token:int)->bool:
	if session.is_empty() or token!=session.get("token",-1):
		return _fail("这次交换已经结束或换过了，重新选一格吧。")
	if not is_same(river,sim.days.river) or not is_same(kitchen,sim.days.kitchen) \
			or kitchen.get_instance_id()!=session.kitchen or river.get_instance_id()!=session.river:
		return _fail("厨房或河畔菜单已经换了，请重新打开。")
	var player:int=session.player
	var partner:int=session.partner
	if sim.selected!=player or not river.active(sim) \
			or not _seated(sim,river,player) or not _seated(sim,river,partner):
		return _fail("人物或席位变了，这次交换没有动便当。")
	if _menu_snapshot(river)!=session.menu:
		return _fail("野餐布或菜单变了，请重新选一格。")
	var packs:Array=kitchen.packs
	if packs.size()!=session.pack_count:
		return _fail("随身便当变了，请重新选一格。")
	if packs!=session.packs:
		return _fail("便当格位或来源变了，请重新选一格。")
	if kitchen.entries!=session.entries:
		return _fail("料理台成品或份数变了，请重新选一格。")
	var old_left:Dictionary=session.left
	var old_right:Dictionary=session.right
	var left:=_parcel_at(packs,player,old_left.packet.box,old_left.packet.slot)
	var right:=_parcel_at(packs,partner,old_right.packet.box,old_right.packet.slot)
	if left.is_empty() or right.is_empty() or not is_same(left,session._left) or not is_same(right,session._right) \
			or is_same(left,right):
		return _fail("格位里的便当变了，请重新选一格。")
	if left!=old_left.packet or right!=old_right.packet:
		return _fail("便当记录变了，请重新选一格。")
	var check_left:=_snapshot(kitchen,left)
	var check_right:=_snapshot(kitchen,right)
	if check_left.is_empty() or check_right.is_empty() or check_left!=old_left or check_right!=old_right:
		return _fail("菜或切片的位置变了，请重新选一格。")
	return true

func _brief(snapshot:Dictionary)->Dictionary:
	return {"id":snapshot.id,"dish":snapshot.dish,"plan":snapshot.plan.duplicate(true),
		"box":snapshot.packet.box,"slot":snapshot.packet.slot,"sender":snapshot.packet.sender}

func _spec(snapshot:Dictionary)->Dictionary:
	return {"id":snapshot.id,"dish":snapshot.dish,"plan":snapshot.plan.duplicate(true)}

func _remember(sim,player:int,partner:int,left:Dictionary,right:Dictionary)->Dictionary:
	var low:=mini(player,partner)
	var high:=maxi(player,partner)
	var key:=_pair_key(player,partner)
	var count:=int(history.get(key,{}).get("swaps",0))+1
	var player_spec:=_spec(left)
	var partner_spec:=_spec(right)
	history[key]={"day":Diary.day(sim),"low":low,"high":high,"swaps":count,
		"low_gave":player_spec if player==low else partner_spec,
		"high_gave":partner_spec if player==low else player_spec}
	return history[key]

func confirm(sim,river,kitchen,token:int,guard:Callable=Callable())->bool:
	error=""
	if guard.is_valid() and not guard.call():
		session={}
		return _fail("交换菜单已经变了，请重新打开。")
	if not _unchanged(sim,river,kitchen,token):
		session={}
		return false
	var player:int=session.player
	var partner:int=session.partner
	var left:Dictionary=session.left
	var right:Dictionary=session.right
	var before_count:int=int(history.get(_pair_key(player,partner),{}).get("swaps",0))
	if before_count>=MAX_SWAPS:
		session={}
		return _fail("这对伙伴的交换次数已到上限，这次没有动便当。")
	var packet_left:Dictionary=session._left
	var packet_right:Dictionary=session._right
	# 两项校验全部完成后才写入；数组位置也不动，同菜切片的 _in_box 序号随之保留。
	packet_left.who=partner
	packet_left.box=right.packet.box
	packet_left.slot=right.packet.slot
	packet_right.who=player
	packet_right.box=left.packet.box
	packet_right.slot=left.packet.slot
	var record:=_remember(sim,player,partner,left,right)
	var line:String=REACTIONS[partner].again if before_count>0 else REACTIONS[partner].picnic
	receipt={"token":token,"player":player,"partner":partner,"day":record.day,"swaps":record.swaps,
		"out":{"id":left.id,"dish":left.dish,"from_box":left.packet.box,"from_slot":left.packet.slot,
			"to_box":right.packet.box,"to_slot":right.packet.slot},
		"in":{"id":right.id,"dish":right.dish,"from_box":right.packet.box,"from_slot":right.packet.slot,
			"to_box":left.packet.box,"to_slot":left.packet.slot},
		"line":line,"again":before_count>0}
	session={}
	return true

func cancel()->void:
	session={}
	error=""

func dismiss_receipt()->void:
	receipt={}

func reset_transient()->void:
	session={}
	receipt={}
	error=""

func previous(first:int,second:int)->Dictionary:
	return history.get(_pair_key(first,second),{})

func last(first:int,second:int)->Dictionary:
	var record:=previous(first,second)
	if record.is_empty():return {}
	var low:int=record.low
	var first_gave:Dictionary=record.low_gave if first==low else record.high_gave
	var second_gave:Dictionary=record.low_gave if second==low else record.high_gave
	return {"day":record.day,"swaps":record.swaps,"given":first_gave,"received":second_gave}

func recognized(first:int,second:int,source:Dictionary)->Array:
	var out:Array=[]
	var last_row:=last(first,second)
	if last_row.is_empty():return out
	var source_id:Variant=source.get("id",-1)
	var source_plan:Variant=source.get("plan",{})
	if not source_id is int or source_id<0 or not source_plan is Dictionary:return out
	for key in ["given","received"]:
		var spec:Dictionary=last_row[key]
		if spec.id==source_id and spec.plan==source_plan and not spec.dish in out:out.append(spec.dish)
	return out

func _valid_spec(value:Variant)->bool:
	if not value is Dictionary or value.size()!=3 or not value.has_all(["id","dish","plan"]):return false
	if not value.id is int or value.id<0 or not value.dish is String or value.dish.is_empty():return false
	if not value.plan is Dictionary or not Recipes.valid(value.plan):return false
	return Recipes.resolve(value.plan).get("dish","")==value.dish

func save()->Dictionary:
	if history.is_empty():return {}
	return {"version":1,"history":history.duplicate(true)}

func restore(data:Variant)->bool:
	var next={}
	if data is Dictionary and data.is_empty():
		history=next
		reset_transient()
		return true
	if not data is Dictionary or data.size()!=FIELDS.size() or not data.has_all(FIELDS) \
			or not data.version is int or data.version!=1 or not data.history is Dictionary \
			or data.history.size()>10:
		return _fail("河畔交换盒记录格式有误。")
	for key in data.history:
		var row:Variant=data.history[key]
		if not key is String or not row is Dictionary or row.size()!=6 \
				or not row.has_all(["day","low","high","low_gave","high_gave","swaps"]):
			return _fail("河畔交换盒记录不完整。")
		if not row.day is int or not Diary._date_ok(row.day) or not row.low is int or not row.high is int:
			return _fail("河畔交换盒日期或人物有误。")
		if row.low<0 or row.high>=5 or row.low>=row.high or key!=_pair_key(row.low,row.high):
			return _fail("河畔交换盒人物有误。")
		if not row.swaps is int or row.swaps<1 or row.swaps>MAX_SWAPS:
			return _fail("河畔交换盒次数有误。")
		if not _valid_spec(row.low_gave) or not _valid_spec(row.high_gave):
			return _fail("河畔交换盒菜品有误。")
		next[key]={"day":row.day,"low":row.low,"high":row.high,"swaps":row.swaps,
			"low_gave":row.low_gave.duplicate(true),"high_gave":row.high_gave.duplicate(true)}
	history=next
	reset_transient()
	return true
