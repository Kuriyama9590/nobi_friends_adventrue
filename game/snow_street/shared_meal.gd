extends RefCounted

## 雪灯街坊团聚分食：只读/扣在座者随身包（0～4）与公共包（5），不碰冰箱（6）、餐桌（7）和金钱。
## 失败时保持原库存与金钱不变。

const Catalog = preload("res://snow_street/shop_catalog.gd")

const MEMBER_COUNT := 5
const PUBLIC_BOX := 5


## 汇总在座队员随身包与公共包中的可食物品及份数；非法或空组返回空字典。
static func available(bag, ids: Array, shop: String = "") -> Dictionary:
	var seats := _valid_seats(ids)
	if seats.is_empty() or not _valid_bag(bag):
		return {}
	var result: Dictionary = {}
	for box in _source_boxes(seats):
		var stock = bag.items(box)
		if typeof(stock) != TYPE_DICTIONARY:
			continue
		for key in stock:
			if typeof(key) != TYPE_STRING:
				continue
			var item: String = String(key)
			if not Catalog.is_food(item) or (shop!="" and not Catalog.can_serve(shop,item)):
				continue
			var raw_amount = stock[key]
			if typeof(raw_amount) != TYPE_INT:
				continue
			var amount: int = int(raw_amount)
			if amount <= 0:
				continue
			result[item] = int(result.get(item, 0)) + amount
	return result


## 从在座者随身包或公共包扣除 1 份已拥有的可食物品，顺序为在座者顺序 → 公共包。
## 不消耗未在座者、冰箱或餐桌里的物品，也不改动金钱。
static func share(bag, ids: Array, item: String, shop: String = "") -> bool:
	if item.is_empty() or not Catalog.is_food(item) or (shop!="" and not Catalog.can_serve(shop,item)):
		return false
	var seats := _valid_seats(ids)
	if seats.is_empty() or not _valid_bag(bag):
		return false
	for box in _source_boxes(seats):
		var stock = bag.items(box)
		if typeof(stock) != TYPE_DICTIONARY:
			continue
		if not stock.has(item) or typeof(stock[item]) != TYPE_INT:
			continue
		if int(stock[item]) <= 0:
			continue
		return bool(bag.eat(box, item))
	return false


static func _valid_seats(ids: Array) -> Array[int]:
	var seats: Array[int] = []
	var seen: Dictionary = {}
	for raw in ids:
		if typeof(raw) != TYPE_INT:
			return []
		var who: int = int(raw)
		if who < 0 or who >= MEMBER_COUNT:
			return []
		if not seen.has(who):
			seen[who] = true
			seats.append(who)
	return seats


static func _valid_bag(bag) -> bool:
	if bag == null or not is_instance_valid(bag):
		return false
	return bag.has_method("items") and bag.has_method("eat")


static func _source_boxes(seats: Array[int]) -> Array[int]:
	var boxes: Array[int] = []
	for who in seats:
		boxes.append(who)
	boxes.append(PUBLIC_BOX)
	return boxes
