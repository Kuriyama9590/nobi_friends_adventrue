extends RefCounted
const Kitchen = preload("res://snow_street/kitchen_recipes.gd")
## 家里单独订购的散装原料，不占街坊店面和货架插画的货号。
const KITCHEN_ORDER := {
	"玉米":3,"蘑菇":5,"番茄":3,"南瓜":5,"柚子":4,"糯米粉":4,"意面":5,
	"燕麦":4,"米饭":3,"海苔":2,"黄油":4,"奶油":5,"奶酪":5,"浓可可":5,
	"肉桂":3,"咖喱块":4,"气泡水":3
}
## 雪灯街坊各店独立货架、价格、介绍与营业时间。
## 三间旧采买点保留原商品与原价；每间实体店另有自己的专属商品，互不串货。
## 自动贩卖机沿用售货机独立货道，只能走到机台前当场购买。

const CART_NAMES:=["阿炭串烧","丸吉烧","栗栗薯","金鲷屋","暖冬煮","千里拉面","福记锅贴","小春团子","莓好大福","林檎糖","柚子婆婆"]
const CART_ITEMS:=["炭火串烧","章鱼烧","烤红薯","鲷鱼烧","关东煮","酱油拉面","锅贴","三色团子","草莓大福","苹果糖","热柚子茶"]
const CART_PRICES:=[8,9,5,7,8,12,8,6,10,6,5]
const VENDING_NAME := "自动贩卖机"
const LEGACY_HOURS := {
	"商店街": [8, 21],
	"奶茶店": [9, 22],
	"便利店": [0, 24],
}
const BASICS := {"胡萝卜": 3, "牛奶": 4, "面粉": 4, "草莓": 5, "热可可": 5, "茶叶": 4, "鸡蛋": 3, "苹果": 3, "鲜鱼": 8, "花束": 10}
const LEGACY_ITEMS := {
	"商店街": BASICS,
	"奶茶店": {"牛奶": 4, "热可可": 5, "茶叶": 4, "草莓": 5},
	"便利店": BASICS,
}
const VENDING := {
	"title": "自动贩卖机",
	"intro": "玻璃柜里亮着一排罐装饮料，按一下按钮就当场送出。",
	"hours": [0, 24],
	"items": {"橘子汽水": 5, "牛奶": 4, "热可可": 5},
}
const LEGACY_INTRO := {
	"商店街": "请街坊帮忙带些食材回来。",
	"奶茶店": "街口取货，进店还能点现做奶茶。",
	"便利店": "全天都能来取日常食材。",
}
const SHOPS := {
	"小椿花舍": {
		"title": "小椿花舍",
		"intro": "木桶里插着今早剪下的椿花，纸绳一系就能带走。",
		"hours": [9, 20],
		"items": {"花束": 10, "椿花束": 18, "案头花环": 14, "干花书签": 6},
	},
	"青岚茶行": {
		"title": "青岚茶行",
		"intro": "焙火香混着山雾，掌柜会替你分装小罐。",
		"hours": [9, 21],
		"items": {"茶叶": 4, "青岚龙井": 12, "桂花乌龙": 10, "陈皮白茶": 11, "竹制茶则": 8},
	},
	"月兔堂": {
		"title": "月兔堂",
		"intro": "现蒸和菓子摆在竹篓里，软糯的年糕还透着热气。",
		"hours": [10, 20],
		"items": {"鸡蛋": 3, "月兔团子": 8, "草莓大福": 10, "抹茶羊羹": 9},
	},
	"七宝杂货": {
		"title": "七宝杂货",
		"intro": "针线、纸伞和手写卡片，过日子的小东西都在这里。",
		"hours": [9, 21],
		"items": {"七宝风铃": 12, "棉布手帕": 6, "雪灯明信片": 4, "木柄雨伞": 16},
	},
	"麦穗巷": {
		"title": "麦穗巷",
		"intro": "刚出炉的面包把整条巷子烘得暖烘烘。",
		"hours": [7, 20],
		"items": {"面粉": 4, "牛奶": 4, "麦穗吐司": 9, "肉桂卷": 8, "牛角包": 7, "草莓夹心蛋糕": 16},
	},
	"半刻咖啡": {
		"title": "半刻咖啡",
		"intro": "磨豆机低声转着，靠窗的位置留一杯热的。",
		"hours": [8, 22],
		"items": {"牛奶": 4, "热可可": 5, "半刻美式": 9, "焦糖拿铁": 12, "手冲雪顶": 14},
	},
	"海鸥鲜铺": {
		"title": "海鸥鲜铺",
		"intro": "清晨回港的鲜鱼铺在碎冰上，鱼丸也是现打。",
		"hours": [7, 19],
		"items": {"鲜鱼": 8, "海鸥鱼丸": 10, "烟熏鱼干": 14},
	},
	"福满家": {
		"title": "福满家",
		"intro": "卤味和香肠挂满灶台，切一片就能添一碗饭。",
		"hours": [8, 20],
		"items": {"鸡蛋": 3, "福满家香肠": 12, "蜜汁叉烧": 18, "手打肉丸": 14},
	},
	"石磨小院": {
		"title": "石磨小院",
		"intro": "石磨慢慢转，豆浆和豆腐都带着豆香。",
		"hours": [7, 19],
		"items": {"石磨豆浆": 5, "嫩豆腐": 6, "油豆腐": 7, "豆腐丸子": 9},
	},
	"松子仓": {
		"title": "松子仓",
		"intro": "干货一格格码好，炒货的香气从麻袋里透出来。",
		"hours": [9, 20],
		"items": {"松子": 12, "核桃仁": 11, "红枣干": 8, "桂圆干": 10},
	},
	"田野集": {
		"title": "田野集",
		"intro": "带泥的时蔬刚从地里收来，按把扎好。",
		"hours": [7, 19],
		"items": {"胡萝卜": 3, "白菜": 4, "香菇": 6, "土豆": 3},
	},
	"红果篮": {
		"title": "红果篮",
		"intro": "冬天的果子堆成小山，草莓红得发亮。",
		"hours": [8, 20],
		"items": {"草莓": 5, "苹果": 3, "蜜橘": 5, "红提": 8},
	},
	"栗香记": {
		"title": "栗香记",
		"intro": "炉火噼啪响，糖炒栗子的甜香顺着横街飘很远。",
		"hours": [10, 22],
		"items": {"糖炒栗子": 8, "栗子糕": 9, "栗子酱": 10},
	},
	"灯下大排档": {
		"title": "灯下大排档",
		"intro": "灶台上正咕嘟着砂锅，灯笼下有一桌给你们留的露天座。",
		"hours": [10, 23],
		"items": {"热可可": 5, "大排档炒饭": 12, "热汤面": 10, "灯下砂锅": 18, "烤年糕": 8},
	},
	"糖燕子": {
		"title": "糖燕子",
		"intro": "铜勺一舀一画，糖丝在石板上凝成小花和小动物。",
		"hours": [10, 20],
		"items": {"糖画": 8, "糖葫芦": 7, "龙须糖": 9, "糖花": 10},
	},
	"松风茶屋": {
		"title": "松风茶屋",
		"intro": "竹帘半卷，茶炉咕嘟轻响，配一碟松风茶点正好。",
		"hours": [9, 21],
		"items": {"茶叶": 4, "松风煎茶": 10, "松风热茶": 6, "松风茶点": 9},
	},
	"千羽纸铺": {
		"title": "千羽纸铺",
		"intro": "宣纸与彩纸叠得齐齐整整，灯笼骨架挂在梁下。",
		"hours": [9, 20],
		"items": {"手作信纸": 6, "千羽折纸": 10, "花纸灯笼": 15, "毛笔": 12},
	},
	"琉璃花房": {
		"title": "琉璃花房",
		"intro": "玻璃顶下摆满香草和盆栽，阳光穿过叶子落在陶盆上。",
		"hours": [10, 20],
		"items": {"小盆栽": 12, "琉璃花插": 16, "香草盆栽": 14},
	},
	"雪灯便利店": {
		"title": "雪灯便利店",
		"intro": "街角长明的小店，热饮、饭团和关东煮全天供应。",
		"hours": [0, 24],
		"items": {"牛奶": 4, "热可可": 5, "草莓": 5, "饭团": 6, "雪灯关东煮": 8, "橘子汽水": 5, "三明治": 7},
	},
	"咔嗒玩具屋": {
		"title": "咔嗒玩具屋",
		"intro": "木头小火车和拼装轨道堆满柜台，适合挑一件带回家。",
		"hours": [9, 20],
		"items": {"木质小火车": 22, "拼装轨道": 18, "积木套装": 20},
	},
	"拾光写真": {
		"title": "拾光写真",
		"intro": "相框、明信片和胶卷都能在这里找到，留住一场雪。",
		"hours": [9, 21],
		"items": {"雪灯相框": 16, "明信片套装": 10, "胶卷": 12},
	},
	"白鲸洗衣": {
		"title": "白鲸洗衣",
		"intro": "洗衣机在右边，围巾洗好就能烘。缺什么就来这里拿吧。",
		"hours": [8, 21],
		"items": {"洗衣液": 12, "香氛皂": 8, "衣物柔顺剂": 10, "洗衣篮": 18},
	},
	"鹿角奶茶": {
		"title": "鹿角奶茶",
		"intro": "现煮茶底撞上鲜奶，冬天捧一杯热的最暖手。",
		"hours": [9, 22],
		"items": {"牛奶": 4, "热可可": 5, "茶叶": 4, "草莓": 5, "鹿角奶茶": 9, "珍珠奶茶": 10, "草莓奶昔": 12},
	},
}
## 只有列在这里的物品可以直接吃；花束、纸品、盆栽、玩具等非食品默认不可吃。
const FOOD := [
	"胡萝卜", "牛奶", "面粉", "草莓", "热可可", "茶叶", "鸡蛋", "苹果", "鲜鱼",
	"胡萝卜浓汤", "姜饼", "草莓牛奶",
	"青岚龙井", "桂花乌龙", "陈皮白茶", "月兔团子", "草莓大福", "抹茶羊羹",
	"麦穗吐司", "肉桂卷", "牛角包", "草莓夹心蛋糕", "半刻美式", "焦糖拿铁", "手冲雪顶",
	"海鸥鱼丸", "烟熏鱼干", "福满家香肠", "蜜汁叉烧", "手打肉丸",
	"石磨豆浆", "嫩豆腐", "油豆腐", "豆腐丸子",
	"松子", "核桃仁", "红枣干", "桂圆干", "白菜", "香菇", "土豆", "蜜橘", "红提",
	"糖炒栗子", "栗子糕", "栗子酱", "大排档炒饭", "热汤面", "灯下砂锅", "烤年糕",
	"糖画", "糖葫芦", "龙须糖", "糖花", "松风煎茶", "松风热茶", "松风茶点",
	"饭团", "雪灯关东煮", "橘子汽水", "三明治", "鹿角奶茶", "珍珠奶茶", "草莓奶昔",
]


## 随身包里的食材仍可用于备餐。只有本店现成的一份餐饮能在这里分食。
const SERVED := {
	"月兔堂": ["月兔团子","草莓大福","抹茶羊羹"],
	"麦穗巷": ["麦穗吐司","肉桂卷","牛角包","草莓夹心蛋糕"],
	"半刻咖啡": ["热可可","半刻美式","焦糖拿铁","手冲雪顶"],
	"石磨小院": ["石磨豆浆","豆腐丸子"],
	"栗香记": ["糖炒栗子","栗子糕"],
	"灯下大排档": ["热可可","大排档炒饭","热汤面","灯下砂锅","烤年糕"],
	"松风茶屋": ["松风煎茶","松风热茶","松风茶点"],
	"雪灯便利店": ["热可可","饭团","雪灯关东煮","橘子汽水","三明治"],
	"鹿角奶茶": ["热可可","鹿角奶茶","珍珠奶茶","草莓奶昔"],
}

static func can_serve(shop:String,item:String)->bool:
	return SERVED.has(shop) and item in SERVED[shop] and sells(shop,item)

static func has_shop(shop: String) -> bool:
	return SHOPS.has(shop)


static func hours(shop: String) -> Array:
	if shop in CART_NAMES:return [0,24]
	if shop == VENDING_NAME:
		return VENDING["hours"]
	if SHOPS.has(shop):
		return SHOPS[shop]["hours"]
	if LEGACY_HOURS.has(shop):
		return LEGACY_HOURS[shop]
	return []


static func items(shop: String) -> Dictionary:
	var cart:=CART_NAMES.find(shop)
	if cart>=0:return {CART_ITEMS[cart]:CART_PRICES[cart]}
	if shop == VENDING_NAME:
		return VENDING["items"]
	if SHOPS.has(shop):
		return SHOPS[shop]["items"]
	if LEGACY_ITEMS.has(shop):
		return LEGACY_ITEMS[shop]
	return {}


static func sells(shop: String, item: String) -> bool:
	return items(shop).has(item)


static func price(shop: String, item: String) -> int:
	var stock: Dictionary = items(shop)
	if not stock.has(item):
		return -1
	return int(stock[item])


static func title(shop: String) -> String:
	if SHOPS.has(shop):
		return str(SHOPS[shop].get("title", shop))
	return shop


static func intro(shop: String) -> String:
	if SHOPS.has(shop):
		return str(SHOPS[shop].get("intro", ""))
	if shop == VENDING_NAME:
		return str(VENDING.get("intro", ""))
	return str(LEGACY_INTRO.get(shop, ""))


static func is_food(item: String) -> bool:
	return item in FOOD or item in CART_ITEMS or Kitchen.table_food(item)


static func knows_item(item: String) -> bool:
	if KITCHEN_ORDER.has(item) or Kitchen.table_food(item):
		return true
	if item in CART_ITEMS or VENDING["items"].has(item):
		return true
	for legacy in LEGACY_ITEMS:
		if LEGACY_ITEMS[legacy].has(item):
			return true
	for shop in SHOPS:
		if SHOPS[shop]["items"].has(item):
			return true
	return false
