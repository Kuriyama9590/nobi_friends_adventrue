extends RefCounted

## 雪灯街坊轮换委托、奖励、收藏与读档账本：纯内存，不读写文件。
## 三槽各自独立轮换；奖励和收藏花费直接记入传入的 pantry 账本。
## 所有失败操作保持委托账本和 bag 状态不变，并在 error 写入中文提示；成功清空 error。

const SAVE_VERSION := 1
const Purse = preload("res://snow_street/carrot_purse.gd")
const CHARACTER_COUNT := 5
const PUBLIC_BOX := 5
const SLOT_COUNT := 3
const PRICES := {
	"globe": 32,
	"lamps": 40,
	"tea": 48,
	"rose": 28,
	"mint": 36,
	"ginger": 40,
}

## 第 0、2 槽永远是无需商品的免费帮忙；第 1 槽永远是送货，首轮为热可可。
const TASKS := [
	[
		{"who": "栗色小熊", "label": "帮栗色小熊扫净亭前积雪", "place": "听雪亭", "item": "", "pay": 8},
		{"who": "三花猫", "label": "帮三花猫摆好静雪花园的陈列品", "place": "静雪花园", "item": "", "pay": 8},
		{"who": "垂耳犬", "label": "帮垂耳犬照看雪场入口", "place": "雪场", "item": "", "pay": 10},
	],
	[
		{"who": "赤狐", "label": "给赤狐送热可可", "place": "灯笼广场", "item": "热可可", "pay": 14},
		{"who": "花栗鼠", "label": "给花栗鼠送苹果", "place": "雪灯桥", "item": "苹果", "pay": 12},
		{"who": "大熊猫", "label": "给大熊猫送茶叶到街角歇脚处", "place": "街角歇脚处", "item": "茶叶", "pay": 13},
	],
	[
		{"who": "大熊猫", "label": "帮大熊猫整理兑换台的奖券", "place": "兑换台", "item": "", "pay": 9},
		{"who": "花栗鼠", "label": "帮花栗鼠在桥头挂雪灯", "place": "雪灯桥", "item": "", "pay": 9},
		{"who": "三花猫", "label": "帮三花猫布置灯笼广场", "place": "灯笼广场", "item": "", "pay": 10},
	],
]
# 旧存档用物种作索引。委托、回礼、邀请继续用原键，只在面向玩家的地方显示名字。
const NEIGHBORS := ["栗色小熊", "赤狐", "三花猫", "大熊猫", "垂耳犬", "花栗鼠"]
const NAMES := {
	"栗色小熊": "阿栗", "赤狐": "小枫", "三花猫": "花卷",
	"大熊猫": "阿竹", "垂耳犬": "布丁", "花栗鼠": "松果",
}

var error: String = ""
var owned: Array = []
var total: int = 0
var history: Dictionary = {}
var _progress: Array[int] = [0, 0, 0]
var _purse: Purse


static func name_of(who: String) -> String:
	return NAMES.get(who, who)


# 仅用于游戏生成的任务、旧日记与旧聚餐记录。不要改写玩家 ID 或图片标签。
static func caption(line: String) -> String:
	for who in NEIGHBORS:
		if who in line:
			return line.replace(who, NAMES[who])
	return line


func _init(wallet: Purse = null) -> void:
	_purse = wallet
	error = ""
	owned = []
	total = 0
	history = {}
	_progress = [0, 0, 0]


# 信件上的报酬、净收入与实际入账都含解锁后的额外奖励。
func _pay(task: Dictionary) -> int:
	return int(task["pay"]) + (Purse.ERRAND_REWARD if _purse != null and _purse.unlocked else 0)


func offers() -> Array:
	error = ""
	var list: Array = []
	for row in SLOT_COUNT:
		var step: int = _progress[row]
		var task: Dictionary = TASKS[row][step % TASKS[row].size()]
		list.append({
			"token": _token(row, step),
			"who": String(task["who"]),
			"label": String(task["label"]),
			"place": String(task["place"]),
			"item": String(task["item"]),
			"pay": _pay(task),
		})
	return list


func finish(token: String, who: int, bag) -> bool:
	if who < 0 or who >= CHARACTER_COUNT:
		error = "人物编号无效：%d（应为 0～4）" % who
		return false
	var row: int = -1
	for i in SLOT_COUNT:
		if _token(i, _progress[i]) == token:
			row = i
			break
	if row < 0:
		error = "委托已失效或轮次不匹配：%s" % token
		return false
	if not _valid_bag(bag):
		error = "账本对象无效，无法结算委托"
		return false
	var task: Dictionary = TASKS[row][_progress[row] % TASKS[row].size()]
	var reward := _pay(task)
	var balance: int = bag.get("money")
	if not Purse.can_credit(balance, reward) or total == 9223372036854775807:
		error = "暂时无法结算委托，物品和萝卜币都没动。"
		return false
	var item: String = String(task["item"])
	if item != "" and not _deliver(bag, who, item):
		# 到站时这项待办已出队，原信仍在。只走回原地不会重新交货。
		error = "%s没收到%s。放进随身包或公共包，再到「街坊来信」接单吧。" % [name_of(task["who"]), item]
		return false
	bag.set("money", balance + reward)
	var client: String = String(task["who"])
	history[client] = int(history.get(client, 0)) + 1
	_progress[row] += 1
	total += 1
	error = ""
	return true


func purchase(key: String, bag) -> bool:
	if not PRICES.has(key):
		error = "没有这件收藏品：%s" % key
		return false
	if key in owned:
		error = "已拥有收藏品「%s」，不能重复购买" % key
		return false
	if not _valid_bag(bag):
		error = "账本对象无效，无法购买收藏品"
		return false
	var price: int = int(PRICES[key])
	var money: int = int(bag.get("money"))
	if money < price:
		error = "萝卜币不够，购买「%s」需要 %d 枚，现有 %d 枚" % [key, price, money]
		return false
	bag.set("money", money - price)
	owned.append(key)
	error = ""
	return true


func dump() -> Dictionary:
	error = ""
	var progress: Array = []
	for step in _progress:
		progress.append(step)
	return {
		"version": SAVE_VERSION,
		"owned": owned.duplicate(),
		"total": total,
		"history": history.duplicate(true),
		"progress": progress,
	}


## 严格校验后才整体替换当前状态；损坏的存档不会改动已有收藏、记录和轮次。
func restore(data: Dictionary) -> bool:
	if data.size() != 5 or not data.has("version") or not data.has("owned") \
			or not data.has("total") or not data.has("history") or not data.has("progress"):
		return _bad("读档失败：存档字段缺失或包含多余字段")
	if typeof(data["version"]) != TYPE_INT or int(data["version"]) != SAVE_VERSION:
		return _bad("读档失败：存档版本损坏或不受支持")
	if typeof(data["owned"]) != TYPE_ARRAY:
		return _bad("读档失败：收藏列表损坏")
	var new_owned: Array = []
	var seen: Dictionary = {}
	for entry in data["owned"]:
		if typeof(entry) != TYPE_STRING or not PRICES.has(String(entry)):
			return _bad("读档失败：收藏列表含有无效条目")
		if seen.has(entry):
			return _bad("读档失败：收藏列表含有重复条目「%s」" % String(entry))
		seen[entry] = true
		new_owned.append(String(entry))
	if typeof(data["total"]) != TYPE_INT:
		return _bad("读档失败：委托总数不是整数")
	var new_total: int = int(data["total"])
	if new_total < 0:
		return _bad("读档失败：委托总数不能为负数")
	if typeof(data["history"]) != TYPE_DICTIONARY:
		return _bad("读档失败：街坊记录损坏")
	var new_history: Dictionary = {}
	var counted: int = 0
	var raw_history: Dictionary = data["history"]
	for key in raw_history:
		if typeof(key) != TYPE_STRING or not (String(key) in NEIGHBORS):
			return _bad("读档失败：街坊记录含有未知委托人")
		if typeof(raw_history[key]) != TYPE_INT:
			return _bad("读档失败：街坊「%s」的次数不是整数" % String(key))
		var amount: int = int(raw_history[key])
		if amount <= 0:
			return _bad("读档失败：街坊「%s」的次数必须为正整数" % String(key))
		if amount > new_total - counted:
			return _bad("读档失败：街坊记录合计与委托总数不一致")
		counted += amount
		new_history[String(key)] = amount
	if counted != new_total:
		return _bad("读档失败：街坊记录合计与委托总数不一致")
	if typeof(data["progress"]) != TYPE_ARRAY:
		return _bad("读档失败：轮换进度损坏")
	var raw_progress: Array = data["progress"]
	if raw_progress.size() != SLOT_COUNT:
		return _bad("读档失败：轮换进度应有 %d 槽" % SLOT_COUNT)
	var new_progress: Array[int] = []
	var done_progress: int = 0
	for i in SLOT_COUNT:
		if typeof(raw_progress[i]) != TYPE_INT:
			return _bad("读档失败：第 %d 槽轮换进度不是整数" % i)
		var step: int = int(raw_progress[i])
		if step < 0 or step > new_total - done_progress:
			return _bad("读档失败：第 %d 槽轮换进度无效或合计与委托总数不一致" % i)
		done_progress += step
		new_progress.append(step)
	if done_progress != new_total:
		return _bad("读档失败：轮换进度合计与委托总数不一致")
	owned = new_owned
	total = new_total
	history = new_history
	_progress = new_progress
	error = ""
	return true


func _token(row: int, step: int) -> String:
	return "slot%d:%d" % [row, step]


func _bad(message: String) -> bool:
	error = message
	return false


func _valid_bag(bag) -> bool:
	return bag != null and bag is Object and typeof(bag.get("money")) == TYPE_INT


func _deliver(bag, who: int, item: String) -> bool:
	if not bag.has_method("items") or not bag.has_method("eat"):
		return false
	for box in [who, PUBLIC_BOX]:
		var content: Variant = bag.call("items", box)
		if content is Dictionary and int((content as Dictionary).get(item, 0)) > 0 \
				and bool(bag.call("eat", box, item)):
			return true
	return false
