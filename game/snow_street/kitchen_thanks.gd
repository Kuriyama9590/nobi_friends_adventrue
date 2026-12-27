extends RefCounted
## 根据当时那一份饭的制作编号和日期重现纸条。不把整段文字、配方或装饰复制进存档。
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const HEADINGS:=["折起来的手写便条","画给你的菜单","两个人的饭点"]
const SLOTS:=["中间那格","左边那格","右边那格"]
const TASTES:={
	"煎蛋":"蛋黄圆圆的，我把它留到最后，一口吃掉了。",
	"厚松饼":"松饼按下去还会弹起来。我轻轻按了两下。",
	"鸡蛋三明治":"第一口就咬到了夹在面包里的鸡蛋。",
	"法式吐司":"吐司边上有蛋香，中间软得像一小团云。",
	"苹果燕麦粥":"那一小口燕麦里，刚好藏了一块苹果。",
	"蔬菜烘蛋":"我把番茄和香菇拨到一起，连着蛋吃了一大口。",
	"南瓜汤":"勺子划过南瓜汤，金黄色的缝慢慢合上了。",
	"蘑菇浓汤":"刚把汤端起来，就闻到了蘑菇和黄油的香味。",
	"玉米羹":"我一边喝一边数玉米粒。数到一半就忘记数了。",
	"番茄炖菜":"土豆吸饱了番茄汁，用勺子一压就散开了。",
	"番茄炒蛋":"裹了番茄汁的那小块蛋，我夹了两次才夹起来。",
	"蛋包饭":"我从蛋皮上开了一扇小窗，里面全是饭。",
	"蔬菜炒饭":"一勺里有黄的玉米、橙的胡萝卜，还有白米饭。",
	"咖喱饭":"米饭拌上咖喱，连最后一粒我也找到了。",
	"土豆饼":"掰开的时候，才发现里面还那么软。",
	"番茄意面":"我把面卷起来，酸酸甜甜的番茄汁也卷进去了。",
	"蘑菇奶油面":"奶油挂在面上，绕一圈就能带起一片蘑菇。",
	"手工饺子":"我咬开一个小口，先闻到了香菇味。",
	"小披萨":"奶酪拉出好长一根丝。我差点把手举过头顶。",
	"蔬菜火锅":"我把豆腐捞起来，吹了好几口才舍得吃。",
	"烤蔬菜串":"我从玉米吃到番茄，最后还舔了舔指尖。",
	"三角饭团":"三个角，我挑了半天才决定先咬哪一个。",
	"厚蛋烧":"我数了数蛋卷的层数。数到最里面那层就馋了。",
	"土豆沙拉":"软软的土豆里，偶尔能咬到脆脆的胡萝卜丁。",
	"胡萝卜花":"我一片一片地吃，最后才轮到花心。",
	"海苔卷":"咬了一半，剩下的切面还像个小花园。",
	"苹果兔子":"跟它对望了好一会，我才咬下第一只耳朵。",
	"牛奶面包":"掰开面包的时候，奶香一下就跑出来了。",
	"苹果派":"苹果汁沾在派皮边上，那一角特别甜。",
	"肉桂卷":"我沿着卷慢慢吃，一直绕到最甜的中心。",
	"奶油泡芙":"咬这一边，奶油就从另一边冒出来了。",
	"奶香布丁":"勺子碰了一下，整块布丁都跟着晃了晃。",
	"草莓大福":"糯米皮软软的，里面那口草莓却很脆。",
	"水果杯":"我试过了，苹果、草莓和蜜橘可以挤在一勺里。",
	"草莓牛奶":"我把杯底最后一点粉红色也喝掉了。",
	"苹果汁":"喝完以后，杯子里还能闻到苹果的甜香。",
	"奶茶":"先喝到的是奶香，咽下去才尝到茶味。",
	"热柚子茶":"捧着杯子时，连手上也沾了柚子的香气。",
	"莓果气泡饮":"小泡泡在鼻尖上噼噼啪啪地响，喝着喝着就笑了。"
}

static func found(sim,entry:Dictionary,row:Dictionary)->String:
	var food:String=Recipes.resolve(entry.plan).dish
	var name:String=sim.HEROES[row.sender]
	var line:String
	match row.who:
		0:line="还有我的%s！%s，谢谢你。我刚才还在想这一口呢。"%[food,name]
		1:line="%s，看到你留的%s了。谢谢。你也要记得好好吃饭。"%[name,food]
		2:line="原来%s是给我的。谢谢你，%s。我想坐下来慢慢吃。"%[food,name]
		3:line="找到啦！%s藏在%s。谢谢你，%s！"%[food,SLOTS[row.slot],name]
		_:line="我来报个到！%s收到了。谢谢%s给我留了一份！"%[food,name]
	return sim.HEROES[row.who]+" 回到家，打开饭盒。\n“"+line+"”"

static func _detail(plan:Dictionary,dish:String,writer:int)->String:
	if Recipes.cake_body(plan):
		if plan.filling!="":return "我把有%s夹心的那一角留到最后才吃。"%plan.filling
		return "蛋糕边上那一圈烤得好香。"
	if dish==Recipes.CUP:return "苹果丁躲在蛋糕碎里，咬到的时候脆脆的。"
	if dish=="胡萝卜浓汤":
		if writer==4:return "我给这碗汤画了两片萝卜叶。说好了，碗里那个可不是我！"
		return "最后一点橙色挂在碗边，我拿勺子刮了两遍。"
	if TASTES.has(dish):return TASTES[dish]
	if "鲜鱼" in plan.items:return "我慢慢挑了一小块鱼，光是那一口就很鲜。"
	if "浓可可" in plan.items:return "吃完嘴边还有一点可可，我差点带着它去见你。"
	match plan.method:
		"压模":return "我先沿着%s的边咬了一小圈。"%plan.finish
		"煮汤":return "捧着碗喝第一口的时候，肩膀就松下来了。"
		"热饮","搅打":return "我喝得很慢，杯子见底了还想再捧一会。"
		"煎炒":return "一开盖就闻到煎锅里的香味了。"
		"烘烤":return "烤得最香的那一小块，我舍不得一口吃完。"
		"蒸煮":return "最后一口我嚼了好久，想记住这个味道。"
	return "我把盒子转了一圈，挑来挑去，还是从靠近我的这边吃起。"

static func _letter(who:int,sender:int)->String:
	match who:
		0:
			if sender==1:return "本来想跟你说我一点也不饿。好吧，我吃得可干净了。谢谢你，明天一起吃好不好？"
			return "回来的路上还在委屈，怎么大家都吃过了。看见那一格，我又想笑了。谢谢你想着我！"
		1:
			if sender==0:return "你留给我的那份，我吃完了。下次坐我旁边吧，最喜欢的那口给你。"
			return "我平常总要数一数还有谁没回来。今天你替我数到了我。谢谢。"
		2:return "我想了好多句，写在纸上又划掉了。最后还是想说，谢谢你。我回来得晚，也有自己的位置。"
		3:return "本来想拍一张给你看。等我想起要拍，盒子已经空了。空盒也能证明很好吃吧？谢谢啦！"
		_:return "这张纸我折了两遍，刚好能放进饭盒。谢谢你给我留饭！下次也让我来安排一顿。"

static func _menu(who:int,sender:String)->String:
	match who:
		0:return "画给%s看的。画到一半，我又想再来一份了！"%sender
		1:return "这一道，我想点两份。%s，下一顿，我们一起坐。"%sender
		2:return "我只画了这一道。那天%s留给我的心意，一页就够了。"%sender
		3:return "没赶上给它拍照，就凭记忆画了一张。%s，画得像吗？"%sender
		_:return "我来保管这页菜单。下次%s晚回来，记得把这页翻给我看。"%sender

static func _story(who:int,sender:String,author:String,dish:String,slot:int)->String:
	var start:="%s留饭时，把%s放进了%s。"%[sender,dish,SLOTS[slot]]
	match who:
		0:return start+"%s一进门就认出来了。后来盒子洗了两回，第一回是洗干净，第二回是因为想起%s，站在水池边又笑了一会。"%[author,sender]
		1:return start+"%s平常总会在心里数一遍，还有谁没回来。这一次，%s也把它数了进去。"%[author,sender]
		2:return start+"%s回来时，屋里很安静。它想了一会，把这件事写成两行。第一行写「%s给我留了饭」，第二行写「我回家了」。"%[author,sender]
		3:return start+"%s想好了两张照片。第一张拍%s留下的那一份，第二张拍空盒子。可惜拿起相机时，只剩第二张能拍了。"%[author,sender]
		_:return start+"%s收好盒子，又把它拿了出来。还差一张纸条呀。于是%s也有了自己那一格。"%[author,sender]

static func page_text(sim,entry:Dictionary,card:Dictionary)->Dictionary:
	var author:String=sim.HEROES[card.who]
	var sender:String=sim.HEROES[card.sender]
	var dish:String=Recipes.resolve(entry.plan).dish
	var stamp:=Time.get_unix_time_from_datetime_dict({"year":floori(card.day/10000.),"month":floori(card.day/100.)%100,"day":card.day%100})
	var kind:=posmod(floori(stamp/86400.)+card.who*2+card.sender+Recipes.METHODS.keys().find(entry.plan.method),3)
	var body:String
	match kind:
		0:body=sender+"，\n"+_detail(entry.plan,dish,card.who)+_letter(card.who,card.sender)
		1:body=_menu(card.who,sender)+"\n"+_detail(entry.plan,dish,card.who)
		_:body=_story(card.who,sender,author,dish,card.slot)
	return {"heading":HEADINGS[kind],"food":dish if card.title=="" else card.title+" · "+dish,
		"body":body,"drawn":kind==1,"author":author,"sender":sender}
