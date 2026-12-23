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
const INITIAL_MONEY := 150

const Catalog=preload("res://snow_street/shop_catalog.gd")
const PRICES=Catalog.BASICS

const RECIPES := {
	"胡萝卜浓汤": {"胡萝卜": 2, "牛奶": 1},
	"姜饼": {"面粉": 2, "鸡蛋": 1, "牛奶": 1},
	"草莓牛奶": {"草莓": 1, "牛奶": 1},
}


var money: int = INITIAL_MONEY
var error: String = ""
var _boxes: Array[Dictionary] = []


func _init() -> void:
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


func buy(who: int, item: String, shop: String = "") -> bool:
	if not _valid_person(who):
		error = "人物编号无效：%d（应为 0～4）" % who
		return false
	var price:=Catalog.price(shop,item) if shop!="" else int(PRICES.get(item,-1))
	if price<0:
		error = "商店不出售「%s」" % item
		return false
	if money < price:
		error = "钱不够：购买「%s」需要 %d 元，现有 %d 元" % [item, price, money]
		return false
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
	error = ""
	_remove(src, item, 1)
	_add(dst, item, 1)
	return true


## 只从厨师本人、公共包和冰箱取材料，按「本人 → 公共包 → 冰箱」顺序消耗。
## 材料不足时不扣任何材料，也不往餐桌放成品。
func cook(who: int, recipe: String) -> bool:
	if not _valid_person(who):
		error = "人物编号无效：%d（应为 0～4）" % who
		return false
	if not RECIPES.has(recipe):
		error = "没有「%s」这道菜谱" % recipe
		return false
	var needs: Dictionary = RECIPES[recipe]
	var sources: Array[int] = [who, PUBLIC_BOX, FRIDGE_BOX]
	for key in needs:
		var ingredient: String = String(key)
		var need: int = int(needs[key])
		var have: int = 0
		for box in sources:
			have += _count(box, ingredient)
		if have < need:
			error = "材料不足：%s 需要 %d 份，现有 %d 份" % [ingredient, need, have]
			return false
	for key in needs:
		var ingredient: String = String(key)
		var left: int = int(needs[key])
		for box in sources:
			if left <= 0:
				break
			var take: int = mini(left, _count(box, ingredient))
			if take > 0:
				_remove(box, ingredient, take)
				left -= take
	error = ""
	_add(TABLE_BOX, recipe, 1)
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
	if not eat(TABLE_BOX,dish):return false
	if gift!="":_add(PUBLIC_BOX,gift,1)
	return true


func dump() -> Dictionary:
	error = ""
	var boxes: Array = []
	for box in BOX_COUNT:
		boxes.append(_boxes[box].duplicate(true))
	return {
		"version": SAVE_VERSION,
		"money": money,
		"boxes": boxes,
	}


## 严格校验后才整体替换当前状态；损坏的存档不会改动已有金钱和物品。
func restore(data: Dictionary) -> bool:
	if not data.has("version") or typeof(data["version"]) != TYPE_INT \
			or int(data["version"]) != SAVE_VERSION:
		error = "读档失败：存档版本损坏或不受支持"
		return false
	if data.size() != 3 or not data.has("money") or not data.has("boxes"):
		error = "读档失败：存档字段缺失或包含多余字段"
		return false
	if typeof(data["money"]) != TYPE_INT:
		error = "读档失败：金钱字段损坏"
		return false
	var new_money: int = int(data["money"])
	if new_money < 0:
		error = "读档失败：金钱不能为负数"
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
	var left: int = _count(box, item) - amount
	if left <= 0:
		_boxes[box].erase(item)
	else:
		_boxes[box][item] = left
