extends RefCounted
## 两天故事的独立进度与买菜账本。不读写文件，不碰时钟、路径或界面。

const ORDER:=["paper","menu","scarf","market","milk","poster","kitchen","cook","pot","meal","bowl","star","coats","night","octopus","sweet","fish","candy","frame","photo","spring","pages","book","sewing","clock","midnight","quilt","morning","hearth","parcels","breakfast","stockings","prints","parcel","album","mantel","street","answer","encore","walk","lunch","end"]
# 独立日常不是故事章节。它没有通关记录，不参与 ORDER 推进或旧档的礼物补发。
const DAILY:="daily"
const FIELDS:=["key","line","away","auto_read","bear","puck","bowl"]
const RECIPE={"胡萝卜":2,"牛奶":1}
const SHOPS={"胡萝卜":"田野集","牛奶":"雪灯便利店"}
const CHEF:=4
const PUBLIC_BOX:=5
const TABLE_BOX:=7
const FRIDGE_BOX:=6
const Catalog=preload("res://snow_street/shop_catalog.gd")
const ShopPlan=preload("res://snow_street/shop_plan.gd")

var key:String=""
var line:int=0
var away:bool=false
var auto_read:bool=true
var bear:int=-1
var puck:int=-1
var bowl:int=-1
var error:String=""

func has_christmas_clothes()->bool:
	return ORDER.find(key)>ORDER.find("coats") or (key=="coats" and line>=4)

func active()->bool:
	return key!="" and not at_leisure()

func at_leisure()->bool:
	return key=="end" or key==DAILY

func advance()->void:
	if not active():return
	var at:=ORDER.find(key)
	if at<0 or at+1>=ORDER.size():return
	key=ORDER[at+1]
	line=0

func save()->Dictionary:
	return {"key":key,"line":line,"away":away,"auto_read":auto_read,"bear":bear,"puck":puck,"bowl":bowl}

func restore(data:Variant)->bool:
	if not data is Dictionary:
		return _bad("读档失败：故事进度不是字典")
	var source:Dictionary=data
	if source.size()!=FIELDS.size() or not source.has_all(FIELDS):
		return _bad("读档失败：故事进度字段缺失或包含多余字段")
	if typeof(source["key"])!=TYPE_STRING:
		return _bad("读档失败：故事节点不是字符串")
	var next_key:String=source["key"]
	if next_key!="" and next_key!=DAILY and next_key not in ORDER:
		return _bad("读档失败：未知故事节点「%s」"%next_key)
	if typeof(source["line"])!=TYPE_INT:
		return _bad("读档失败：故事行号不是整数")
	var next_line:int=int(source["line"])
	if next_line<0 or next_line>128:
		return _bad("读档失败：故事行号越界")
	if typeof(source["away"])!=TYPE_BOOL or typeof(source["auto_read"])!=TYPE_BOOL:
		return _bad("读档失败：故事开关类型损坏")
	if typeof(source["bear"])!=TYPE_INT or typeof(source["puck"])!=TYPE_INT or typeof(source["bowl"])!=TYPE_INT:
		return _bad("读档失败：故事结果类型损坏")
	var next_bear:int=int(source["bear"])
	var next_puck:int=int(source["puck"])
	var next_bowl:int=int(source["bowl"])
	if next_bear not in [-1,0,1] or next_puck not in [-1,0,1] or next_bowl not in [-1,0,1]:
		return _bad("读档失败：故事结果越界")
	if next_key==DAILY and (next_line!=0 or source.away or next_bear!=-1 or next_puck!=-1 or next_bowl!=-1):
		return _bad("读档失败：独立日常里含有故事进度")
	key=next_key
	line=next_line
	away=bool(source["away"])
	auto_read=bool(source["auto_read"])
	bear=next_bear
	puck=next_puck
	bowl=next_bowl
	error=""
	return true

func needed(sim,item:String)->int:
	if not RECIPE.has(item) or not _bag_ok(sim):
		return 0
	if _at(sim, TABLE_BOX, "胡萝卜浓汤")>0:
		return 0
	var have:=0
	for box in range(FRIDGE_BOX+1):
		have+=_at(sim,box,item)
	return maxi(0,int(RECIPE[item])-have)

func cost(sim,item:String)->int:
	if not RECIPE.has(item) or not _bag_ok(sim):
		return 0
	var missing:=needed(sim,item)
	if missing<=0:
		return 0
	var price:int=Catalog.price(String(SHOPS[item]),item)
	return missing*maxi(0,price)

func purchase(sim,item:String)->bool:
	var shop:=""
	if key=="market" and item=="胡萝卜":
		shop="田野集"
	elif key=="milk" and item=="牛奶":
		shop="雪灯便利店"
	else:
		return _bad("当前不能买这份菜")
	if not _bag_ok(sim) or not sim.has_method("actor"):
		return _bad("买菜的账本无效")
	var shop_zone:int=ShopPlan.NAMES.find(shop)+ShopPlan.FIRST
	var actor:Variant=sim.call("actor")
	if not (actor is Dictionary) or int((actor as Dictionary).get("zone",-1))!=shop_zone:
		return _bad("还没到"+shop)
	if not _open(sim,shop):
		return _bad(shop+"现在没营业")
	var missing:=needed(sim,item)
	if missing<=0:
		error=""
		return true
	var price:int=Catalog.price(shop,item)
	if price<0:
		return _bad(shop+"没有"+item+"的价格")
	var total:=missing*price
	var bag:Variant=sim.get("bag")
	if int(bag.get("money"))<total:
		return _bad("萝卜币不够，买%s要 %d 枚" % [item,total])
	var who:Variant=sim.get("selected")
	if typeof(who)!=TYPE_INT:
		return _bad("买菜的账本无效")
	var snapshot:Variant=bag.dump() if bag.has_method("dump") else null
	for _step in missing:
		if not bag.buy(int(who),item,shop):
			_rollback(bag,snapshot)
			return _bad("购买%s失败" % item)
		if not bag.transfer(int(who),PUBLIC_BOX,item):
			_rollback(bag,snapshot)
			return _bad("把%s放进公共包失败" % item)
	error=""
	return true

func gather_food(sim)->bool:
	if not _bag_ok(sim):
		return _bad("买菜的账本无效")
	var bag:Variant=sim.get("bag")
	var moves:Array=[]
	for item in RECIPE:
		var need:int=int(RECIPE[item])
		var total:=0
		for box in range(FRIDGE_BOX+1):
			total+=_at(sim,box,item)
		if total<need:
			return _bad("材料还不齐：%s 需要 %d 份，现有 %d 份" % [item,need,total])
		var visible:=_at(sim,CHEF,item)+_at(sim,PUBLIC_BOX,item)+_at(sim,FRIDGE_BOX,item)
		var left:=need-visible
		if left<=0:
			continue
		for src in range(CHEF):
			if left<=0:
				break
			var take:=mini(left,_at(sim,src,item))
			if take<=0:
				continue
			moves.append({"src":src,"item":item,"count":take})
			left-=take
		if left>0:
			return _bad("材料还不齐：%s 缺 %d 份" % [item,left])
	if moves.is_empty():
		error=""
		return true
	var snapshot:Variant=bag.dump() if bag.has_method("dump") else null
	for move in moves:
		for _unit in int(move["count"]):
			if not bag.transfer(int(move["src"]),PUBLIC_BOX,String(move["item"])):
				_rollback(bag,snapshot)
				return _bad("把%s放进公共包失败" % String(move["item"]))
	error=""
	return true

func _bag_ok(sim)->bool:
	if not (sim is Object):
		return false
	var bag:Variant=sim.get("bag")
	return bag is Object and (bag.has_method("quantity") or bag.has_method("items"))

func _at(sim,box:int,item:String)->int:
	var bag:Variant=sim.get("bag")
	if bag.has_method("quantity"):
		return int(bag.quantity(box,item))
	if not bag.has_method("items"):
		return 0
	var content:Variant=bag.items(box)
	return int((content as Dictionary).get(item,0)) if content is Dictionary else 0

func _open(sim,shop:String)->bool:
	if sim.has_method("open"):
		return bool(sim.call("open",shop))
	var hours:Array=Catalog.hours(shop)
	if hours.size()<2:
		return false
	var minutes:=float(sim.get("minutes"))
	return minutes>=float(hours[0])*60. and minutes<float(hours[1])*60.

func _rollback(bag,snapshot:Variant)->void:
	if snapshot!=null and bag.has_method("restore"):
		bag.restore(snapshot)

func _bad(message:String)->bool:
	error=message
	return false
