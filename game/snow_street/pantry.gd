extends RefCounted

signal purchased(who:int,item:String)

## 雪灯街坊生活物品系统：纯内存账本，不读写文件。
## 容器 0～4 为五小只的随身包，5 为公共包，6 为冰箱，7 为餐桌，共 8 个容器。
## 所有失败操作保持原状态不变，并在 error 写入中文提示；成功操作清空 error。

const BOX_COUNT := 8
const CHARACTER_COUNT := 5
const PUBLIC_BOX := 5
const FRIDGE_BOX := 6
const TABLE_BOX := 7
const SAVE_VERSION := 1
const SHARED_VERSION := 2
const Purse = preload("res://snow_street/carrot_purse.gd")
const DRINKS := ["橘子汽水","草莓奶昔","石磨豆浆"]
var taken: Dictionary = {}

func take_drink(who:int,item:String,date:int)->bool:
	if not _valid_person(who) or not item in DRINKS or taken.get(item,0)==date:return false
	if not _room(who,item):return false
	_add(who,item,1)
	taken[item]=date
	error=""
	return true
const INITIAL_MONEY := 150
const HARVEST := ["胡萝卜","草莓","鲜鱼","苹果","茶叶"]
const MAX_AMOUNT := 9223372036854775807

const Catalog=preload("res://snow_street/shop_catalog.gd")
const PRICES=Catalog.BASICS

const RECIPES := {
	"胡萝卜浓汤": Catalog.Kitchen.SOUP,
	"姜饼": Catalog.Kitchen.GINGER,
	"草莓牛奶": Catalog.Kitchen.BERRY,
}


var _purse: Purse
var money: int:
	get:
		return _purse.coins
	set(value):
		_purse.coins = value
var error: String = ""
var _boxes: Array[Dictionary] = []
# 收成是容器内已有食材的子集。取物仍按原有容器顺序，同一格优先用自家收成。
var _harvest: Dictionary = {}


func _init(wallet: Purse = null) -> void:
	_purse = wallet if wallet != null else Purse.new()
	_purse.bind_to_bag()
	money = INITIAL_MONEY
	for _i in BOX_COUNT:
		_boxes.append({})
	# 冰箱初始材料刚好能做一碗胡萝卜浓汤。
	_boxes[FRIDGE_BOX]["胡萝卜"] = 2
	_boxes[FRIDGE_BOX]["牛奶"] = 1


func items(box: int) -> Dictionary:
	if not _valid_box(box):
		error = "容器编号无效：%d（应为 0～7）" % box
		return {}
	error = ""
	return _boxes[box].duplicate(true)


# 只读查询。待机时不复制整个背包，也不清空上一笔交易的错误提示。
func quantity(box: int, item: String) -> int:
	return _count(box, item) if _valid_box(box) else 0


func harvested(box:int,item:String)->int:
	return int(_harvest.get(box,{}).get(item,0))


func _mark(box:int,item:String,n:int)->void:
	if n<=0:
		if _harvest.has(box):
			_harvest[box].erase(item)
			if _harvest[box].is_empty():_harvest.erase(box)
		return
	if not _harvest.has(box):_harvest[box]={}
	_harvest[box][item]=n


static func valid_harvest(mark:Variant,stock:Dictionary)->bool:
	if not mark is Dictionary or mark.is_empty() or mark.size()>HARVEST.size():return false
	for item in mark:
		if not item is String or item not in HARVEST or not mark[item] is int or mark[item]<=0 or mark[item]>stock.get(item,0):return false
	return true


static func harvest_note(used:Dictionary)->String:
	var text:=PackedStringArray()
	for item in HARVEST:
		if used.has(item):text.append("%s%s ×%d"%["岸钓的" if item=="鲜鱼" else "后院的",item,used[item]])
	return "、".join(text)


func _room(box:int,item:String)->bool:
	if _count(box,item)<MAX_AMOUNT:return true
	error="这里放不下更多"+item+"了"
	return false


func buy(who: int, item: String, shop: String = "") -> bool:
	if not _valid_person(who):
		error = "人物编号无效：%d（应为 0～4）" % who
		return false
	var price:=Catalog.price(shop,item) if shop!="" else int(PRICES.get(item,-1))
	if price<0:
		error = "商店不出售「%s」" % item
		return false
	if money < price:
		error = "萝卜币不够，购买「%s」需要 %d 枚，现有 %d 枚" % [item, price, money]
		return false
	if not _room(who,item):return false
	error = ""
	money -= price
	_add(who, item, 1)
	purchased.emit(who,item)
	return true


func transfer(src: int, dst: int, item: String) -> bool:
	if not _valid_box(src) or not _valid_box(dst):
		error = "容器编号无效：来源 %d，目标 %d（应为 0～7）" % [src, dst]
		return false
	if src == dst:
		error = "来源和目标是同一个容器：%d" % src
		return false
	if _count(src, item) <= 0:
		error = "来源容器 %d 中没有「%s」" % [src, item]
		return false
	if not _room(dst,item):return false
	var local:=harvested(src,item)>0
	error = ""
	_remove(src, item, 1)
	_add(dst, item, 1)
	if local:_mark(dst,item,harvested(dst,item)+1)
	return true


## 只从厨师本人、公共包和冰箱取材料，按「本人 → 公共包 → 冰箱」顺序消耗。
## 材料不足时不扣任何材料，也不往餐桌放成品。
func cook(who: int, recipe: String, receipt:Dictionary={}) -> bool:
	if not _valid_person(who):
		error = "人物编号无效：%d（应为 0～4）" % who
		return false
	if not RECIPES.has(recipe):
		error = "没有「%s」这道菜谱" % recipe
		return false
	if not _room(TABLE_BOX,recipe) or not take_ingredients(who, RECIPES[recipe],receipt):
		return false
	_add(TABLE_BOX, recipe, 1)
	return true


func kitchen_stock(who:int, item:String) -> int:
	if not _valid_person(who):
		return 0
	var count:=0
	for box:int in [who,PUBLIC_BOX,FRIDGE_BOX]:
		var amount:=_count(box,item)
		if amount>MAX_AMOUNT-count:return MAX_AMOUNT
		count+=amount
	return count


## 订货与查看食谱都按本人、公共包、冰箱合计。其他队员的背包不会被挪用。
func kitchen_shortfall(who:int,needs:Dictionary)->Dictionary:
	var missing:={}
	for item in needs:
		var amount:int=needs[item]-kitchen_stock(who,item)
		if amount>0:missing[item]=amount
	return missing


## 只报价散装订货。商店、菜园和岸钓的货源不能混进这张单。
static func kitchen_price(pack:Dictionary)->int:
	var total:=0
	for item in pack:
		if not item is String or not Catalog.KITCHEN_ORDER.has(item):return -1
		if not pack[item] is int or pack[item]<1:return -1
		var unit:int=Catalog.KITCHEN_ORDER[item]
		if pack[item]>(MAX_AMOUNT-total)/unit:return -1
		total+=unit*int(pack[item])
	return total

## 菜园与钓鱼共用。仅在确已收获时调用，不触发商店购买信号。
func store_harvest(crop:String, amount:int) -> bool:
	if crop not in HARVEST or amount<=0:
		error = "请核对本次收成的种类和数量"
		return false
	if _count(FRIDGE_BOX,crop)>9223372036854775807-amount:
		error = "冰箱里放不下这么多食材"
		return false
	_add(FRIDGE_BOX,crop,amount)
	_mark(FRIDGE_BOX,crop,harvested(FRIDGE_BOX,crop)+amount)
	error = ""
	return true


## 一次验完整包再放进冰箱，坏单据和溢出不能留下半件货。
func receive_parcel(pack:Dictionary) -> bool:
	if pack.is_empty():
		error="包裹里没有物品"
		return false
	for item in pack:
		if not item is String or (item not in Catalog.BASICS and item not in Catalog.KITCHEN_ORDER) or not pack[item] is int or pack[item]<=0:
			error="包裹清单有误"
			return false
		if _count(FRIDGE_BOX,item)>9223372036854775807-pack[item]:
			error="这件包裹在冰箱里放不下了"
			return false
	for item in pack:_add(FRIDGE_BOX,item,pack[item])
	error=""
	return true


func kitchen_order(who:int, item:String) -> bool:
	return deliver_kitchen_order(who,{item:1})


func deliver_kitchen_order(who:int,pack:Dictionary)->bool:
	var price:=kitchen_price(pack)
	if not _valid_person(who) or price<=0:
		error = "订货单上没有这项原料"
		return false
	if money < price:
		error = "萝卜币不够，还差 %d 枚" % (price-money)
		return false
	if pack.size()==1 and not _room(FRIDGE_BOX,pack.keys()[0]):return false
	# receive_parcel 会在写入前核完整张单。余额不足或任一样放不下，整单原样退回。
	if not receive_parcel(pack):return false
	money-=price
	return true


## 看配方和实际取料走同一条路径，原料不足时不改变背包或成品。
func _take(who:int,needs:Dictionary,consume:bool)->Dictionary:
	var local:={}
	for ingredient:String in needs:
		var left:int=needs[ingredient]
		for box:int in [who,PUBLIC_BOX,FRIDGE_BOX]:
			if left<=0:break
			var amount:=mini(left,_count(box,ingredient))
			if amount<=0:continue
			var picked:=mini(amount,harvested(box,ingredient))
			if picked>0:local[ingredient]=int(local.get(ingredient,0))+picked
			if consume:_remove(box,ingredient,amount)
			left-=amount
	return local


func preview_harvest(who:int,needs:Dictionary)->Dictionary:
	if not _valid_person(who):return {}
	for item in needs:
		if not item is String or not needs[item] is int or needs[item]<=0 or kitchen_stock(who,item)<needs[item]:return {}
	return _take(who,needs,false)


func take_ingredients(who:int, needs:Dictionary, receipt:Dictionary={}) -> bool:
	if not _valid_person(who) or needs.is_empty():
		error = "先选厨师和原料"
		return false
	for key in needs:
		if not key is String or key not in Catalog.Kitchen.MATERIALS or not needs[key] is int or needs[key] <= 0:
			error = "请核对食材和份量"
			return false
		var ingredient: String = String(key)
		var need: int = int(needs[key])
		var have := kitchen_stock(who,ingredient)
		if have < need:
			error = "材料不足：%s 需要 %d 份，现有 %d 份" % [ingredient, need, have]
			return false
	var used:=_take(who,needs,true)
	receipt.clear()
	receipt.merge(used)
	error = ""
	return true


## 只接收厨房转出的单份成品。自取名、黑暗料理均不可充作菜名。
func plate_kitchen_dish(dish:String) -> bool:
	if not Catalog.Kitchen.table_food(dish):
		error = "这道菜不能上桌"
		return false
	if not _room(TABLE_BOX,dish):return false
	_add(TABLE_BOX,dish,1)
	error = ""
	return true


func eat(box: int, item: String) -> bool:
	if not _valid_box(box):
		error = "容器编号无效：%d（应为 0～7）" % box
		return false
	if _count(box, item) <= 0:
		error = "容器 %d 中没有「%s」" % [box, item]
		return false
	if not Catalog.is_food(item):
		error = "「%s」不能吃" % item
		return false
	error = ""
	_remove(box, item, 1)
	return true


## 团聚只从餐桌分一份。先检查回礼，分餐成功才入公共包。
func share_meal(dish: String, gift: String) -> bool:
	if gift!="" and gift not in PRICES:
		error="没有这种回礼"
		return false
	if gift!="" and not _room(PUBLIC_BOX,gift):return false
	if not eat(TABLE_BOX,dish):return false
	if gift!="":_add(PUBLIC_BOX,gift,1)
	return true


# 只有整档写入共用标记，临时交易快照和独立背包沿用原格式。
func dump(shared: bool = false) -> Dictionary:
	error = ""
	var boxes: Array = []
	for box in BOX_COUNT:
		boxes.append(_boxes[box].duplicate(true))
	var data:={
		"version": SHARED_VERSION if shared else SAVE_VERSION,
		"money": money,
		"boxes": boxes,
	}
	if not _harvest.is_empty():data.harvest=_harvest.duplicate(true)
	if not taken.is_empty():data.cooler=taken.duplicate()
	return data


## 整档恢复通过校验后才切换钱包，保留背包实例和购买信号的连接。
func restore(data: Dictionary, wallet: Purse = null) -> bool:
	if not data.has("version") or typeof(data["version"]) != TYPE_INT \
			or (data["version"] != SAVE_VERSION and (wallet == null or data["version"] != SHARED_VERSION)):
		error = "读档失败：存档版本损坏或不受支持"
		return false
	if data.size() != 3+int(data.has("harvest"))+int(data.has("cooler")) or not data.has("money") or not data.has("boxes"):
		error = "读档失败：存档字段缺失或包含多余字段"
		return false
	if typeof(data["money"]) != TYPE_INT:
		error = "读档失败：萝卜币字段损坏"
		return false
	var new_money: int = int(data["money"])
	if new_money < 0:
		error = "读档失败：萝卜币不能为负数"
		return false
	if typeof(data["boxes"]) != TYPE_ARRAY:
		error = "读档失败：容器列表损坏"
		return false
	var raw_list: Array = data["boxes"]
	if raw_list.size() != BOX_COUNT:
		error = "读档失败：容器数量应为 %d" % BOX_COUNT
		return false
	var new_boxes: Array[Dictionary] = []
	for i in BOX_COUNT:
		if typeof(raw_list[i]) != TYPE_DICTIONARY:
			error = "读档失败：第 %d 个容器数据损坏" % i
			return false
		var raw_box: Dictionary = raw_list[i]
		var clean_box: Dictionary = {}
		for key in raw_box:
			if typeof(key) != TYPE_STRING:
				error = "读档失败：容器 %d 含有非法物品名" % i
				return false
			var item: String = String(key)
			if not _is_known_item(item):
				error = "读档失败：容器 %d 含有未知物品「%s」" % [i, item]
				return false
			if typeof(raw_box[key]) != TYPE_INT:
				error = "读档失败：容器 %d 的「%s」数量不是整数" % [i, item]
				return false
			var amount: int = int(raw_box[key])
			if amount <= 0:
				error = "读档失败：容器 %d 的「%s」数量必须为正整数" % [i, item]
				return false
			clean_box[item] = amount
		new_boxes.append(clean_box)
	var marks:Variant=data.get("harvest",{})
	if not marks is Dictionary or marks.size()>BOX_COUNT:
		error="读档失败：收成记录损坏"
		return false
	for box in marks:
		if not box is int or not _valid_box(box) or not valid_harvest(marks[box],new_boxes[box]):
			error="读档失败：收成与容器里的数量不符"
			return false
	var drinks:Variant=data.get("cooler",{})
	if not drinks is Dictionary or drinks.size()>DRINKS.size():
		error="饮料记录损坏"
		return false
	for soda in drinks:
		if not soda is String or soda not in DRINKS or not drinks[soda] is int or drinks[soda]<20260101 or drinks[soda]>99991231:
			error="饮料记录损坏"
			return false
	taken=drinks.duplicate()
	_harvest=marks.duplicate(true)
	if wallet != null:
		_purse = wallet
		_purse.bind_to_bag()
	money = new_money
	_boxes = new_boxes
	error = ""
	return true


func _valid_box(box: int) -> bool:
	return box >= 0 and box < BOX_COUNT


func _valid_person(who: int) -> bool:
	return who >= 0 and who < CHARACTER_COUNT


func _is_known_item(item: String) -> bool:
	return Catalog.knows_item(item) or RECIPES.has(item)


func _count(box: int, item: String) -> int:
	return int(_boxes[box].get(item, 0))


func _add(box: int, item: String, amount: int) -> void:
	_boxes[box][item] = _count(box, item) + amount


func _remove(box: int, item: String, amount: int) -> void:
	var local:=harvested(box,item)
	if local>0:_mark(box,item,local-amount)
	var left: int = _count(box, item) - amount
	if left <= 0:
		_boxes[box].erase(item)
	else:
		_boxes[box][item] = left
