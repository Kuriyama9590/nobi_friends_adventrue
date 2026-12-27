extends RefCounted
## 绘本里的事只在纸上发生。只读玩偶、留影题签与已确认的雪人。
const Plush = preload("res://snow_street/plush_home.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const Snow = preload("res://snow_street/family_snow_book.gd")
const TRAIN := 0
const WINDOW := 1
const SNOW := 2
const TITLES := ["雪夜的末班车", "窗框里的相馆", "第六个听众"]
const ICONS := ["列车", "照片", "雪人"]
const ASK := [
	"我想知道结尾，又舍不得一下翻完。你来挑一本嘛。",
	"往我这边坐一点。你挑书，我来念，好吗？",
	"有几本我都想读。你帮我挑一本吧，等下有个地方想给你看。",
	"你挑一本。我保证，这次不偷看最后一页！",
	"我来翻！要读哪一本？我一页都不会多翻的。",
]
const FOUND := [
	["呀，%s！给它留个靠窗的位置嘛。", "「%s」……好想再回到那一会啊。"],
	["%s也来听吧，我往旁边挪一点。", "这张写着「%s」。你想从那一刻开始讲吗？"],
	["你看，%s正好能坐进这节小车厢。", "我念题签，你闭上眼睛想想那时候。准备好了吗？「%s」。"],
	["%s，车票呢？哈，就知道你想藏在书里跟着去！", "「%s」。要给这张留影补一句话，你会写什么？"],
	["%s是头一位乘客！我来给它报站。", "「%s」。等一下，题签也要念，我想从头听。"],
]
const PICK := [
	"先说好，念到好吃的地方要慢一点。",
	"书放在中间吧。这样我们俩都看得见。",
	"我把绘本都带来啦。哪一页想多看一会，告诉我就好。",
	"这里的故事我都喜欢。你翻到哪，我就给哪一页配声音。",
	"选好了叫我，我在这边帮你压住书角。",
]
const REPLY := [
	["再翻一页嘛，就一页！", "哎呀，害我笑得连下一行都看不清啦。"],
	["我把这一页扶好，你慢慢看。", "我也喜欢这里。要我再念一遍吗？"],
	["你也看见啦？我刚才就想指给你看。", "我就知道你会往那边看。嗯，我刚才也看了好久。"],
	["别翻，等我把刚才那个表情学给你看！", "要是刚才能拍下来就好啦，你笑得比我还早！"],
	["下次换我读给大家听，这句我记住啦！", "等一下，最底下那一行让我来念！"],
]

# 每页依次是页名、正文、两种读法。@ 是这一趟故事里的乘客。
const PAGES := [
	[
		["一张小车票", "小火车就要开了。@举起一张没有座位号的票，背面画着一轮月亮。坐在哪里好呢？",
			["挤到窗边", "窗上的月亮跟着车跑。@把车票一举，纸上的月亮和窗外的正好拼成了一个圆。"],
			["坐在车尾", "@回头看，铁轨上亮起了一串小月亮。原来每个水洼都留了一轮。"]],
		["隧道里的声音", "车厢忽然黑了。咔嗒、咔嗒，@听见座位底下也有谁在跟着打拍子。",
			["轻轻敲两下", "笃笃。座位底下也笃笃。@弯腰一看，两颗榛子正在空饭盒里跳舞。"],
			["屏住呼吸听", "咔嗒声里藏着一声小小的哈欠。@低头一看，靠着行李箱睡着的是一只纸做的小猫。"]],
		["没写名字的车站", "雪把站牌上的字盖住了。@下了车，站台上只有一盏灯和一行脚印。怎么找回家的路呢？",
			["擦一擦站牌", "@踮脚抹掉一小块雪，底下露出一笔歪歪的字。那是出门前自己写的「家」。"],
			["踩着脚印走", "@的脚刚好放进每一个脚印里。走到最后一双，门从里面打开了。"]],
	],
	[
		["没有玻璃的窗", "相馆里挂着一扇没有玻璃的窗。客人只要说出一个想念的地方，窗里就会飘起那里的雪。先往哪边看？",
			["往窗角看", "窗角有一只戴手套的手，正把窗上的雾擦成一颗心。另一边也有人在擦。"],
			["往远处看", "远处像是有人在挥手。等雪停了一小会，才看清是一排晾着的围巾。"]],
		["快门响之前", "拍照的那位往后退了一步，又退了一步。窗框里终于装下了大家，却把自己留在了外面。",
			["把窗框抬起来", "大家举着窗框跑过去，把拍照的那位也框了进来。照片歪了一点，笑脸一张都没少。"],
			["一起往前挪", "大家一起往前挪，鼻尖都挤到了镜头上。洗出来的照片里还有一小截忍不住笑的嘴角。"]],
		["寄给谁呢", "相馆打烊了。窗台上还摊着一张空白明信片，等人写下最后一句话。",
			["写给拍照的人", "「下次我来按快门。」第二天，窗台上多了一张画着两个人轮流拍照的回信。"],
			["写给明天的自己", "「记得把窗打开。」早上推开窗，刚好听见朋友在楼下喊自己的名字。"]],
	],
	Snow.PAGES,
]


static func cabinet_book(sim) -> bool:
	for slot: int in range(Plush.FIRST[5], Plush.FIRST[6]):
		if Plush.item(sim.arcade, slot) == 1:
			return true
	return false


static func toys(sim, names: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var spots := Plush.layout(sim.arcade)
	var seen := {}
	# 先从沙发旁的矮柜找，再看家里收好的其余玩偶。同款只来一位乘客。
	for slot: int in range(Plush.FIRST[5], Plush.FIRST[6]):
		var id: int = spots[slot]
		if id >= 0 and id < names.size() and not seen.has(id):
			seen[id] = true
			result.append({"id": id, "name": names[id], "place": "客厅矮柜"})
	for id: int in names.size():
		if not seen.has(id) and Plush.owned(sim.arcade, id) > 0:
			result.append({"id": id, "name": names[id], "place": "玩偶收藏"})
	return result


static func photos(sim) -> Array[Dictionary]:
	var featured := {}
	var craft = sim.days.craft
	for slot: int in craft.SLOTS:
		var id: int = craft.displayed(slot)
		if id >= 0:
			var key: String = craft.entry(id).design.photo
			if not key.is_empty():
				featured[key] = true
	var result: Array[Dictionary] = []
	var album: Array[Dictionary] = []
	for print_data: Dictionary in sim.days.photos:
		if not Diary._photo_id(print_data.id):
			continue
		var caption: String = print_data.label.strip_edges().replace("\n", " ").replace("\r", " ")
		if caption.is_empty():
			continue
		if featured.has(print_data.id):
			result.append({"id": print_data.id, "name": caption.left(48), "place": "手工展架"})
		else:
			album.append({"id": print_data.id, "name": caption.left(48), "place": "相册"})
	result.append_array(album)
	return result


static func subject(book: int, keepsake: Dictionary, mate: int, hero: String) -> String:
	if book == SNOW:
		return Snow.subject(keepsake, mate, hero)
	if keepsake.is_empty():
		if book == TRAIN:
			return "今天是书里的小熊来坐车。以后也可以请家里收藏的玩偶来。"
		return "想一个地方，悄悄说给窗户听。有了留影，也能借它的题签来讲故事。"
	if mate >= 0:
		var words: String = FOUND[mate][book] % keepsake.name
		return "%s　·　%s\n%s" % [hero, keepsake.place, words]
	if book == TRAIN:
		return "在%s找到了%s。让它当这一页的乘客吧。" % [keepsake.place, keepsake.name]
	return "留影题签　·　%s\n「%s」。把这段回忆借给书里的窗吧。" % [keepsake.place, keepsake.name]


static func story(line: String, keepsake: Dictionary) -> String:
	return line.replace("@", keepsake.get("name", "小熊"))


static func discovery(book: int, leaf: int, choice: int, keepsake: Dictionary) -> String:
	var page: Array = PAGES[book][leaf]
	var note := "读《%s》，" % TITLES[book]
	if book == SNOW and not keepsake.is_empty():
		note += "听众是%s。"%keepsake.name
	elif book == WINDOW and not keepsake.is_empty():
		note += "从「%s」想到了这一页。" % keepsake.name
	elif book == TRAIN and not keepsake.is_empty():
		note += "请%s当乘客。" % keepsake.name
	return note + story(page[2 + choice][1], keepsake)
