extends RefCounted
## 家庭购物共用萝卜币，电玩城兑奖另看奖券。目标可以随时换，不冻结余额。
const Recipes = preload("res://snow_street/kitchen_recipes.gd")
const GOALS := ["trim", "rug", "frame", "coat0", "coat1", "coat2", "coat3", "coat4", "globe", "lamps", "tea", "nightlight"]
const FURNITURE := {"trim": 2, "rug": 1, "frame": 3}
const CARROTS := 1
const TICKETS := 2
const TRACKS := {CARROTS: "萝卜币", TICKETS: "奖券"}
const UNITS := {CARROTS: "枚", TICKETS: "张"}
var goal := ""
var plates: Array[String] = []


func save() -> Dictionary:
	if goal == "" and plates.is_empty():
		return {}
	return {"version": 1, "goal": goal, "plates": plates.duplicate()}


static func _menu(dish: String) -> bool:
	# 连没抹奶油、直接切开的原味蛋糕也能上桌。共用厨房的成品清单。
	return Recipes.table_food(dish)


func restore(data: Dictionary) -> bool:
	if data.is_empty():
		goal = ""
		plates.clear()
		return true
	if data.size() != 3 or not data.get("version") is int or data.version != 1 \
			or not data.get("goal") is String or (data.goal != "" and data.goal not in GOALS) \
			or not data.get("plates") is Array:
		return false
	var loaded: Array[String] = []
	if data.plates.size() > Recipes.MENU.size() + Recipes.HOUSE.size() + 2:
		return false
	for dish in data.plates:
		if not dish is String or not _menu(dish) or dish in loaded:
			return false
		loaded.append(dish)
	goal = data.goal
	plates = loaded
	return true


# 只从厨房确认分餐成功后调用。按原配方名收藏，改名、改摆盘和多切一块不会重复结算。
func shared(sim, dish: String) -> int:
	if not sim.days.purse.unlocked or sim.days.tale.active() or not _menu(dish) or dish in plates:
		return 0
	var earned: int = sim.days.purse.first_course()
	if earned == 0:
		return 0
	plates.append(dish)
	sim.days.wave += 1
	return earned


static func balance(sim, currency: int) -> int:
	match currency:
		CARROTS: return sim.bag.money
		TICKETS: return sim.arcade.get("tickets", 0)
	return 0


func item(sim, key: String) -> Dictionary:
	if key not in GOALS:
		return {}
	var days = sim.days
	var title := ""
	var cost := 0
	var owned := false
	var icon := "礼物"
	var category := CARROTS
	var where := ""
	if key in FURNITURE:
		var id: int = FURNITURE[key]
		title = days.Furniture.ITEMS[id][0]
		cost = days.Furniture.ITEMS[id][1]
		owned = (days.furniture.owned & (1 << id)) != 0
		icon = "照片" if key == "frame" else "木屋"
		where = "回客厅，在「家居布置」选购。"
	elif key.begins_with("coat"):
		var who := int(key.right(1))
		title = sim.HEROES[who] + " 的冬装"
		cost = days.Purse.PRICE
		owned = (days.purse.owned & (1 << who)) != 0
		icon = "衣橱"
		where = "到服装店或卧室的试衣间挑冬装。"
	elif key == "nightlight":
		title = "雪花小夜灯"
		cost = 6
		category = TICKETS
		owned = sim.arcade.get("lamp", false) == true
		icon = "树灯"
		where = "到电玩城的兑换台领小夜灯。"
	else:
		title = days.LABELS[key]
		cost = days.Ledger.PRICES[key]
		owned = key in days.ledger.owned
		icon = {"globe": "雪人", "tea": "喝茶", "lamps": "树灯"}[key]
		where = "到冬日手帐里选购，再带回家布置。"
	var left := maxi(0, cost - balance(sim, category))
	return {"key": key, "title": title, "cost": cost, "currency": category, "icon": icon,
			"owned": owned, "where": where, "left": left, "unit": UNITS[category]}


func choose(sim, key: String) -> bool:
	if not sim.days.purse.unlocked or (key != "" and (key not in GOALS or item(sim, key).owned)):
		return false
	goal = key
	sim.days.wave += 1
	return true
