extends RefCounted
## 家常做法的提示只给一种搭配。正式成品由自由下厨的相同判断产生。
## 做过以后，翻到的是玩家自己的那次配比，改名不会让一道菜重复解锁。
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const CLUES:={
	"苹果夹心蛋糕":["烘烤",{"苹果":1},"藏在奶油里","把果园里最脆的那颗切成丁，藏进两片蛋糕中间。"],
	"双层奶油蛋糕":["烘烤",{"奶油":1},"两层白雪","里面和外面一样白，切下去也看不见别的颜色。"],
	"手工小饼干":["压模",{"面粉":1,"黄油":1},"会响的小星星","面粉碰上黄油就能捏成团，挑一个喜欢的模子。"],
	"家常汤面":["煮汤",{"意面":1,"香菇":1},"把汤卷起来","换个锅煮意面，让它吸一吸菌菇的鲜味。"],
	"暖锅杂烩粥":["煮汤",{"米饭":1,"玉米":1},"软软的米粒","拿一碗米饭，加一点金黄的玉米，慢慢熬。"],
	"清炖鱼汤":["煮汤",{"鲜鱼":1},"只留河里的鲜味","这回试试只放鲜鱼，先别倒牛奶。"],
	"水果甜汤":["煮汤",{"蜜橘":1,"苹果":1},"一碗果香","两种水果在汤锅里碰了面，一软一脆。"],
	"田园杂蔬汤":["煮汤",{"白菜":1,"胡萝卜":1},"红白小菜园","把胡萝卜和一片白菜一起炖一炖。"],
	"清蒸时蔬":["蒸煮",{"南瓜":1,"玉米":1},"金黄的一笼","南瓜和玉米一起上笼，让水汽把它们蒸软。"],
	"蛋花汤":["煮汤",{"鸡蛋":1},"勺上的小花","往汤锅里打颗蛋，拌一次就好。"],
	"蒸蛋羹":["蒸煮",{"鸡蛋":1},"颤一颤","同样一颗蛋，放进蒸笼会变成什么？"],
	"燕麦粥":["蒸煮",{"燕麦":1,"石磨豆浆":1},"暖暖的早晨","燕麦和豆浆一块儿煮到绵软。"],
	"香煎鲜鱼":["煎炒",{"鲜鱼":1},"听见滋啦声","先不加黄油，看看鱼皮自己能不能煎脆。"],
	"烤鲜鱼":["烘烤",{"鲜鱼":1,"番茄":1},"烤箱里的河风","在鱼的旁边摆几片番茄，一起送进烤箱。"],
	"家常炒饭":["煎炒",{"米饭":1,"鸡蛋":1},"一粒裹一粒","只要米饭和鸡蛋，翻锅的时候就能闻到香味。"],
	"烤饭团":["烘烤",{"米饭":1,"海苔":1},"脆脆的边","让海苔和米饭在烤箱里多待一会儿。"],
	"家常煎饼":["煎炒",{"面粉":1,"石磨豆浆":1},"早上的薄太阳","豆浆调的面糊，在平底锅上摊成圆。"],
	"烤松糕":["烘烤",{"面粉":1,"鸡蛋":1,"核桃仁":1},"听见核桃碎","用鸡蛋拌面粉，再加几粒核桃仁，烤到金黄。"],
	"家常炒蛋":["煎炒",{"鸡蛋":1,"香菇":1},"香菇躲哪儿了","先放香菇，再和蛋一起嫩煎。"],
	"香烤蛋盅":["烘烤",{"鸡蛋":1,"奶酪":1},"金色的小盅","蛋上撒点奶酪，烤到微微起泡。"],
	"清炒时蔬":["煎炒",{"白菜":1,"蘑菇":1},"最后一声脆","一片白菜和一朵蘑菇，趁着还脆就出锅。"],
	"田园烤盘":["烘烤",{"南瓜":1,"胡萝卜":1},"两种橘色","把南瓜和胡萝卜并排摆进烤盘。"],
	"暖水果拼盘":["烘烤",{"苹果":1,"蜜橘":1},"热乎乎的果子","试试只用果子烤一盘，先别加面粉。"],
	"香脆吐司":["烘烤",{"麦穗吐司":1,"黄油":1},"麦香闹钟","给吐司抹一点黄油，烤出麦香。"],
	"暖果饮":["热饮",{"苹果":1,"肉桂":1},"围巾里的苹果香","热苹果里藏一点肉桂，捧着杯子正暖和。"],
	"热蔬菜汁":["热饮",{"胡萝卜":1,"番茄":1},"杯里的菜园","胡萝卜配一点番茄，喝的时候是暖的。"],
	"鲜果奶昔":["搅打",{"苹果":1,"牛奶":1},"一层细泡","试试把草莓换成别的水果，和牛奶一起打。"],
	"鲜榨果蔬汁":["搅打",{"胡萝卜":1,"苹果":1},"两样一起榨","红的苹果和橙的胡萝卜，谁的颜色更鲜？"],
	"现泡热茶":["热饮",{"茶叶":1},"轻轻舒展开","泡一杯只有茶叶香的热饮。"],
	"热奶饮":["热饮",{"牛奶":1,"肉桂":1},"一撮暖香","牛奶慢慢热，添一小撮肉桂。"],
	"绵密奶泡":["搅打",{"牛奶":1},"杯口的小云朵","试试只打牛奶，看能不能留住一层云。"],
	"一口饭团":["拌装",{"米饭":1,"玉米":1},"掌心的小圆球","把玉米粒捏进米饭里，留一颗在外面。"],
	"口袋三明治":["拌装",{"麦穗吐司":1,"奶酪":1},"吐司里有口袋","把奶酪夹进两片面包之间。"],
	"缤纷沙拉":["拌装",{"苹果":1,"红提":1},"两色小碗","把苹果和红提切成小块，轻轻拌匀。"],
	"豆腐汤":["煮汤",{"嫩豆腐":1},"轻轻搅一搅","汤锅里只放嫩豆腐，小心别把它搅碎。"],
	"清蒸豆腐":["蒸煮",{"嫩豆腐":1},"一朵白云","嫩豆腐单独放进蒸笼，端出来时还很白。"],
	"香煎豆腐":["煎炒",{"嫩豆腐":1},"两面金黄","先把豆腐的一面煎香，再翻过去。"],
	"烤豆腐":["烘烤",{"嫩豆腐":1},"方方的小枕头","给嫩豆腐换个做法，让烤箱烤出一层薄皮。"]
}

static func example(name:String)->Dictionary:
	if Recipes.MENU.has(name):return Recipes.recipe(name)
	if not CLUES.has(name):return {}
	var row:Array=CLUES[name]
	if name in ["苹果夹心蛋糕","双层奶油蛋糕"]:
		var cake:=Recipes.recipe(Recipes.BASE_NAME)
		cake.filling=row[1].keys()[0]
		return cake
	return Recipes.plan(row[0],row[1])

static func discoveries(book)->Dictionary:
	var seen:={}
	for id in range(book.entries.size()-1,-1,-1):
		var name:String=Recipes.resolve(book.entries[id].plan).get("dish","")
		if CLUES.has(name) and not seen.has(name):seen[name]=id
		if seen.size()==CLUES.size():break
	return seen

static func suggest(sim,source:Dictionary)->Array:
	# 从这锅已经选过的食材里找两条不同的思路。只交给玩家下一锅的配方。
	var ideas:=[]
	if not Recipes.valid(source) or Recipes.resolve(source).dish!=Recipes.DARK:return ideas
	var need:Dictionary=source.items
	var candidates:=[]
	for dish in Recipes.MENU.keys()+CLUES.keys():
		var plan:=example(dish)
		var costs:=Recipes.needs(plan)
		var common:=[]
		var missing:=0
		for item in costs:
			if need.has(item):common.append(item)
			missing+=maxi(0,costs[item]-sim.bag.kitchen_stock(sim.selected,item))
		if common.is_empty():continue
		var rank:=common.size()*9-costs.size()*2-missing
		if need.has("鲜鱼") and common.has("鲜鱼"):rank+=20
		candidates.append({"name":dish,"plan":plan,"rank":rank,"common":common})
	candidates.sort_custom(func(a,b):return a.rank>b.rank)
	if candidates.is_empty():return ideas
	ideas.append(candidates.front())
	for row in candidates:
		if row.name==ideas[0].name:continue
		if not row.common.any(func(item):return item not in ideas[0].common):continue
		ideas.append(row)
		break
	return ideas

# 顺序同 HEROES。Bobo 和 Banban 会婉拒，其他三只只说这次实际遇到的怪味。
const RESPONSES:={
	"鱼尾泡泡":[
		"刚才明明还是甜的！谁把鱼放进来的？",
		"我给你倒杯水。下次鱼归我煮，好吗？",
		"先是甜的。过一会儿，鱼就游回来了。",
		"等等，这个泡泡好像长了尾巴！让我拍一张。",
		"我尝出来了！先分两只锅，鱼放左边。"],
	"味道拔河":[
		"等一下！我还没尝完第一种味道呢！",
		"两个味道都很用力。来，喝一口水。",
		"它们都想当主角。分两页写，也许正好。",
		"我来当裁判。三、二、一，谁也没赢！",
		"我来分。两只小碗，一边站一队！"],
	"粘勺子":[
		"尝一小口！哎，怎么全跟过来了！",
		"我扶着杯子，你慢慢把勺子抽出来。",
		"我本来只想尝一小口。它好像没听懂。",
		"别动！这勺子能把杯子一起提起来吗？",
		"我有办法！下次把杯底那几样先煮开。"],
	"可可火山":[
		"我的巧克力怎么有这个味道！",
		"可可我还留了一点。一起热杯牛奶吧。",
		"刚才闻到的那股香味，被可可埋起来了。",
		"又要喷了！给杯子拍张侧脸。",
		"我知道了。可可留给牛奶，剩下的另起一锅！"],
	"碎碎饼":[
		"我挑最大的那块！咦？刚才还挺大的呀。",
		"盘子靠过来一点，我帮你接着。",
		"我尝的是左上角。它刚才还是一整块呢。",
		"别扫！把这几块拼起来，说不定还能拍一张。",
		"我捡到一小块！下次揉面团的时候叫我。"],
	"冷锅问号":[
		"怎么脆成这样！刚刚谁负责开火呀？",
		"先不尝，我去把锅拿过来。",
		"我想，我们可能翻过了开火的那一页。",
		"我拍下来了。锅盖从头到尾都没动过！",
		"等我搬好小凳子。下一锅我来看火！"],
	"迷路漩涡":[
		"我都尝完了。咱们本来想做什么来着？",
		"先喝点水。下一锅，你最想吃哪一样？",
		"每样我都认得。放在一起，我就认不出了。",
		"转一转盘子！从这儿看像个小龙卷风。",
		"我的叶子都打卷了！下次先选一味当主角。"]
}

static func reaction(name:String,who:int,kind:String)->String:
	var prefix:=" 摇摇头。" if who in [1,3] else " 尝了一小口。"
	return name+prefix+"「"+RESPONSES[kind][who]+"」"

# 每种留最近的一锅。手动收藏过的画片优先，收起成品也不会丢画。
static func curios(book)->Dictionary:
	var choices:={}
	var collected:=0
	for id in range(book.entries.size()-1,-1,-1):
		var entry:Dictionary=book.entries[id]
		var result:=Recipes.resolve(entry.plan)
		if result.get("dish","")!=Recipes.DARK:continue
		var kind:String=result.mishap
		if choices.has(kind) and (entry.prints.is_empty() or not book.entries[choices[kind]].prints.is_empty()):
			continue
		choices[kind]=id
		if not entry.prints.is_empty():collected+=1
		if collected==RESPONSES.size():break
	return choices
