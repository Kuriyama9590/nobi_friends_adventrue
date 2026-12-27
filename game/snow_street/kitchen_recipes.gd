extends RefCounted
## 配方和自由下厨共用同一个判定。手帐只保存原料、手法和装饰，不接受外部指定的菜名。
const GROUPS := ["早餐","汤与炖菜","家常饭菜","面食与聚餐","便当小菜","烘焙","蛋糕与甜点","饮料"]
const METHODS := {
	"煮汤":["慢炖","打细","留块"], "煎炒":["嫩煎","焦边","卷起"],
	"烘烤":["金黄","浅烤","酥脆"], "压模":["星星","小兔","雪花"],
	"搅打":["细滑","半留果粒","多留果粒"], "热饮":["温热","慢煮"],
	"蒸煮":["软糯","弹牙"], "拌装":["切片","切丁","捏圆"]
}
const VEGETABLES := ["胡萝卜","玉米","香菇","蘑菇","白菜","番茄","南瓜","土豆"]
const FRUIT := ["草莓","苹果","蜜橘","红提","柚子"]
const DRY := ["面粉","糯米粉","意面","燕麦","米饭","麦穗吐司","海苔","茶叶"]
const DAIRY := ["牛奶","鸡蛋","黄油","奶油","奶酪","石磨豆浆"]
const EXTRAS := ["鲜鱼","嫩豆腐","浓可可","肉桂","咖喱块","气泡水","松子","核桃仁"]
const MATERIALS := VEGETABLES + FRUIT + DRY + DAIRY + EXTRAS
const FILLINGS := ["草莓","浓可可","胡萝卜","苹果","奶油"]
const TOPPINGS := ["奶油","草莓","苹果","浓可可","核桃仁"]
const MOLDS := ["圆形","方形"]
const Wishes := preload("res://snow_street/snow_wishes.gd")
const SNOW_SIGN := "雪人牌"
const TOOLS := ["奶油花","可可花","草莓","苹果","核桃仁","浓可可","小牌",SNOW_SIGN]
const SIGN_TEXT := ["生日快乐","谢谢你","一起吃","给你","平安夜"]
const MARK_LIMIT := 180
const MIX := ["轻轻翻拌","蛋白打发","快速搅打"]
const HEAT := ["中温烤透","低温慢烤","高温快烤"]
const ROLES := ["打发","看烤箱","挑水果"]
const SUNKEN := "塌陷的蛋糕胚"
const CUP := "蛋糕碎水果杯"
const BASE := {"牛奶":1,"面粉":1,"鸡蛋":1}
const BASE_NAME := "基础蛋糕胚"
const DARK := "黑暗料理"
const HOUSE := ["苹果夹心蛋糕","双层奶油蛋糕","手工小饼干","家常汤面","暖锅杂烩粥","清炖鱼汤","水果甜汤",
	"田园杂蔬汤","清蒸时蔬","蛋花汤","蒸蛋羹","燕麦粥","香煎鲜鱼","烤鲜鱼","家常炒饭","烤饭团",
	"家常煎饼","烤松糕","家常炒蛋","香烤蛋盅","清炒时蔬","田园烤盘","暖水果拼盘","香脆吐司",
	"暖果饮","热蔬菜汁","鲜果奶昔","鲜榨果蔬汁","现泡热茶","热奶饮","绵密奶泡","一口饭团","口袋三明治","缤纷沙拉",
	"豆腐汤","清蒸豆腐","香煎豆腐","烤豆腐"]

static func table_food(item:String) -> bool:
	return MENU.has(item) or item in HOUSE or item==BASE_NAME or item==CUP

const SOUP := {"胡萝卜":2,"牛奶":1}
const GINGER := {"面粉":2,"鸡蛋":1,"牛奶":1}
const BERRY := {"草莓":1,"牛奶":1}
# 每组六道。蛋糕第三列是另行备料的夹心，奶油抹面和各味装饰按实际用量合并计费。
const MENU := {
	"煎蛋":["煎炒",{"鸡蛋":1}],
	"厚松饼":["煎炒",BASE],
	"鸡蛋三明治":["拌装",{"麦穗吐司":1,"鸡蛋":1}],
	"法式吐司":["煎炒",{"麦穗吐司":1,"鸡蛋":1,"牛奶":1}],
	"苹果燕麦粥":["蒸煮",{"苹果":1,"燕麦":1,"牛奶":1}],
	"蔬菜烘蛋":["烘烤",{"鸡蛋":2,"番茄":1,"香菇":1}],
	"胡萝卜浓汤":["煮汤",SOUP],
	"奶香鱼汤":["煮汤",{"鲜鱼":1,"牛奶":1,"白菜":1}],
	"南瓜汤":["煮汤",{"南瓜":1,"牛奶":1}],
	"蘑菇浓汤":["煮汤",{"蘑菇":1,"牛奶":1,"黄油":1}],
	"玉米羹":["煮汤",{"玉米":1,"鸡蛋":1}],
	"番茄炖菜":["煮汤",{"番茄":1,"土豆":1,"白菜":1}],
	"番茄炒蛋":["煎炒",{"番茄":1,"鸡蛋":1}],
	"蛋包饭":["煎炒",{"米饭":1,"鸡蛋":1,"番茄":1}],
	"蔬菜炒饭":["煎炒",{"米饭":1,"胡萝卜":1,"玉米":1}],
	"咖喱饭":["蒸煮",{"米饭":1,"咖喱块":1,"土豆":1}],
	"黄油煎鱼":["煎炒",{"鲜鱼":1,"黄油":1}],
	"土豆饼":["煎炒",{"土豆":1,"面粉":1}],
	"番茄意面":["蒸煮",{"意面":1,"番茄":1}],
	"蘑菇奶油面":["蒸煮",{"意面":1,"蘑菇":1,"奶油":1}],
	"手工饺子":["蒸煮",{"面粉":1,"白菜":1,"香菇":1}],
	"小披萨":["烘烤",{"面粉":1,"番茄":1,"奶酪":1}],
	"蔬菜火锅":["煮汤",{"白菜":1,"香菇":1,"嫩豆腐":1}],
	"烤蔬菜串":["烘烤",{"玉米":1,"香菇":1,"番茄":1}],
	"三角饭团":["拌装",{"米饭":1,"海苔":1}],
	"厚蛋烧":["煎炒",{"鸡蛋":2,"牛奶":1}],
	"土豆沙拉":["拌装",{"土豆":1,"胡萝卜":1,"鸡蛋":1}],
	"胡萝卜花":["拌装",{"胡萝卜":1}],
	"海苔卷":["拌装",{"米饭":1,"海苔":1,"鸡蛋":1,"胡萝卜":1}],
	"苹果兔子":["拌装",{"苹果":1}],
	"姜饼":["压模",GINGER],
	"牛奶面包":["烘烤",{"面粉":2,"牛奶":1,"黄油":1}],
	"苹果派":["烘烤",{"苹果":1,"面粉":1,"黄油":1}],
	"巧克力曲奇":["烘烤",{"浓可可":1,"面粉":1,"黄油":1}],
	"肉桂卷":["烘烤",{"面粉":1,"肉桂":1,"黄油":1,"牛奶":1}],
	"奶油泡芙":["烘烤",{"奶油":1,"面粉":1,"鸡蛋":1,"黄油":1}],
	"草莓奶油蛋糕":["烘烤",BASE,"草莓"],
	"可可夹心蛋糕":["烘烤",BASE,"浓可可"],
	"胡萝卜蛋糕":["烘烤",BASE,"胡萝卜"],
	"奶香布丁":["蒸煮",{"鸡蛋":1,"牛奶":1}],
	"草莓大福":["蒸煮",{"草莓":1,"糯米粉":1}],
	"水果杯":["拌装",{"苹果":1,"草莓":1,"蜜橘":1}],
	"草莓牛奶":["搅打",BERRY],
	"热可可":["热饮",{"浓可可":1,"牛奶":1}],
	"苹果汁":["搅打",{"苹果":1}],
	"奶茶":["热饮",{"茶叶":1,"牛奶":1}],
	"热柚子茶":["热饮",{"柚子":1,"茶叶":1}],
	"莓果气泡饮":["搅打",{"草莓":1,"气泡水":1}]
}

static func plan(method:String, items:Dictionary) -> Dictionary:
	if not METHODS.has(method):
		return {}
	return {"method":method,"items":items.duplicate(),"finish":METHODS[method][0],
		"mold":"圆形","filling":"","decor":[]}

static func recipe(dish:String) -> Dictionary:
	if dish == BASE_NAME:
		return plan("烘烤",BASE)
	if not MENU.has(dish):
		return {}
	var row:Array = MENU[dish]
	var result := plan(row[0],row[1])
	if row.size() > 2:
		result.filling = row[2]
		result.decor = ["奶油","奶油","奶油","奶油","奶油","奶油"]
	if dish == "厚蛋烧":
		result.finish = "卷起"
	return result

static func is_base(p:Dictionary) -> bool:
	return p.method == "烘烤" and p.items == BASE

static func failed_bake(p:Dictionary) -> bool:
	return p.has("bake") and p.bake.mix=="快速搅打" and p.bake.heat=="高温快烤"

static func cake_body(p:Dictionary) -> bool:
	return is_base(p) and not failed_bake(p)

static func inside(mold:String,x:int,y:int) -> bool:
	if x< -930 or x>930 or y< -930 or y>930:return false
	if mold=="方形":return absi(x)<=775 and absi(y)<=775
	return x*x+y*y<=930*930

static func _valid_art(art:Dictionary,mold:String) -> bool:
	if art.size()!=2 or not art.get("turn") is int or art.turn not in range(24):return false
	if not art.get("marks") is Array or art.marks.size()>MARK_LIMIT:return false
	var has_snow:=false
	for m in art.marks:
		if not m is Dictionary or not m.has_all(["kind","x","y","text"]):return false
		if is_same(m.kind,SNOW_SIGN):
			if has_snow or m.size()!=5 or not Wishes.valid_look(m.get("snow")):return false
			has_snow=true
		elif m.size()!=4:return false
		if not m.kind is String or m.kind not in TOOLS or not m.x is int or not m.y is int:return false
		if not inside(mold,m.x,m.y) or not m.text is String:return false
		if m.kind=="小牌":
			if m.text.is_empty() or m.text.length()>6 or "\n" in m.text or "\r" in m.text or "\t" in m.text:return false
		elif m.text!="":return false
	return true

static func _valid_bake(b:Dictionary) -> bool:
	if b.size()!=4 or not b.has_all(["mix","heat","job","rescued"]):return false
	return b.mix is String and b.mix in MIX and b.heat is String and b.heat in HEAT and b.job is String and b.job in ROLES and b.rescued is bool

static func valid(p:Dictionary) -> bool:
	if p.size()!=6+int(p.has("art"))+int(p.has("bake")) or not p.has_all(["method","items","finish","mold","filling","decor"]):
		return false
	if not p.method is String or not METHODS.has(p.method) or not p.finish is String or p.finish not in METHODS[p.method]:
		return false
	if not p.items is Dictionary or p.items.is_empty() or p.items.size()>8:
		return false
	for key in p.items:
		if not key is String or key not in MATERIALS or not p.items[key] is int or p.items[key]<1 or p.items[key]>6:
			return false
	if not p.decor is Array or p.decor.size()>6 or not p.mold is String or not p.filling is String:
		return false
	if not is_base(p):
		return p.size()==6 and p.mold=="圆形" and p.filling=="" and p.decor.is_empty()
	if p.mold not in MOLDS or (p.filling!="" and p.filling not in FILLINGS):
		return false
	if p.has("art") and (p.filling=="" or not p.art is Dictionary or not _valid_art(p.art,p.mold)):return false
	if p.has("bake"):
		if not p.bake is Dictionary or not _valid_bake(p.bake):return false
		if p.bake.rescued and (not failed_bake(p) or p.filling!=""):return false
	for top in p.decor:
		if not top is String or top not in TOPPINGS or p.filling=="":
			return false
	return true

static func needs(p:Dictionary, baked:=false) -> Dictionary:
	var out:Dictionary = {} if baked else p.items.duplicate()
	if failed_bake(p):
		if p.bake.rescued:out["苹果"]=1
		return out
	if p.filling!="":
		# 每份配料可切成六小块装饰。夹心与抹面另计，奶油花取自抹面余量。
		out["奶油"] = 1
		out[p.filling] = int(out.get(p.filling,0))+1
		var toppings:Array=p.decor.duplicate()
		for m in p.get("art",{}).get("marks",[]):
			if m.kind=="可可花":toppings.append("浓可可")
			elif m.kind in TOPPINGS:toppings.append(m.kind)
		for top in TOPPINGS:
			if top!="奶油" and top in toppings:
				out[top]=int(out.get(top,0))+ceili(toppings.count(top)/6.)
	return out

static func any_of(items:Dictionary, group:Array) -> bool:
	for key in group:
		if items.has(key):
			return true
	return false

static func _result(dish:String, flavor:String, portions:=1) -> Dictionary:
	return {"dish":dish,"flavor":flavor,"portions":portions}

# 按这一锅真正走到的判定取图案，照片与翻页都从原配方重建。
static func _mystery(kind:String,why:String) -> Dictionary:
	var result:=_result(DARK,why)
	result.mishap=kind
	return result

static func resolve(p:Dictionary) -> Dictionary:
	if not valid(p):
		return {}
	var items:Dictionary = p.items
	var method:String = p.method
	if is_base(p):
		if failed_bake(p):
			if p.bake.rescued:return _result(CUP,"蛋糕碎和苹果丁叠在杯里，松软又清甜。")
			return _result(SUNKEN,"面糊消泡，外层又定型太快。下次轻轻翻拌或调低炉温。")
		if p.filling=="":
			var crumb:String="蛋白打发，绵软轻盈。" if p.get("bake",{}).get("mix","")=="蛋白打发" else "细密扎实。"
			return _result(BASE_NAME,crumb+"晾凉后再抹奶油，也可以直接切。",5)
		var cake:String = {"草莓":"草莓奶油蛋糕","浓可可":"可可夹心蛋糕","胡萝卜":"胡萝卜蛋糕",
			"苹果":"苹果夹心蛋糕","奶油":"双层奶油蛋糕"}[p.filling]
		return _result(cake,"夹心藏在第二层，第一块给谁呢？",5)
	for dish in MENU:
		var row:Array = MENU[dish]
		if row.size()==2 and row[0]==method and row[1]==items:
			return _result(dish,p.finish+" · " + ("一锅可以一起分。" if method=="煮汤" else "家里的味道。"))
	var fruit := any_of(items,FRUIT)
	var veg := any_of(items,VEGETABLES)
	var fish := items.has("鲜鱼")
	var sweet := fruit or items.has("浓可可")
	if fish and sweet:
		return _mystery("鱼尾泡泡","鱼腥味抢走了甜香，冒起怪泡。鱼另煮汤，甜料打成饮料吧。")
	if (sweet and any_of(items,["咖喱块","海苔"])) or (fish and any_of(items,["肉桂","气泡水"])):
		return _mystery("味道拔河","香气都在抢着往外跑。甜的、咸的分开试试。")
	if method in ["搅打","热饮"] and (fish or any_of(items,["鸡蛋","面粉","糯米粉","意面","咖喱块","海苔","蘑菇","香菇","土豆","白菜","米饭"])):
		return _mystery("粘勺子","杯底黏成了一团。把需要煮熟的料留给汤锅吧。")
	if items.has("浓可可") and (veg or any_of(items,["咖喱块","海苔","嫩豆腐"])):
		return _mystery("可可火山","可可的苦味盖住了菜香，换牛奶试试。")
	if method=="煮汤" and fish and veg and items.has("牛奶"):
		return _result("奶香鱼汤","蔬菜的清甜衬得鱼肉更鲜。")
	if method=="煮汤" and int(items.get("胡萝卜",0))>=2 and items.has("牛奶") and not fish:
		var extras:Dictionary = items.duplicate()
		extras.erase("牛奶")
		extras.erase("胡萝卜")
		if extras.size()<=2 and (extras.is_empty() or extras.keys().all(func(k):return k in VEGETABLES)):
			var taste := "萝卜甜，奶香浓。"
			if extras.has("玉米"):taste += " 玉米粒咬开更甜。"
			if any_of(extras,["蘑菇","香菇"]):taste += " 菌菇片很香。"
			return _result("胡萝卜浓汤",taste)
	if method=="搅打" and items.has_all(["草莓","牛奶"]) and items.size()==2:
		return _result("草莓牛奶",p.finish+" · "+("莓味更浓。" if items["草莓"]>items["牛奶"] else "奶味更浓。"))
	if method=="压模":
		if not items.has("面粉") or not any_of(items,["鸡蛋","牛奶","黄油"]) or fish:
			return _mystery("碎碎饼","模子一提就散了。面粉里加点蛋奶再压。")
		return _result("手工小饼干",p.finish+"形状，边缘烤得酥酥的。")
	return _home_style(method,items,fruit,veg,fish)

# 按实际主料命名。不是所有下锅的食材都能变成有名字的主菜。
static func _home_style(method:String,items:Dictionary,fruit:bool,veg:bool,fish:bool) -> Dictionary:
	var main := ""
	for key in ["鲜鱼","意面","米饭","燕麦","土豆","南瓜","番茄","玉米","蘑菇","香菇","胡萝卜","白菜","嫩豆腐"]+FRUIT+["麦穗吐司","鸡蛋","松子","核桃仁","浓可可","奶酪","牛奶","石磨豆浆","茶叶"]:
		if items.has(key) and (main=="" or items[key]>items[main]):
			main=key
	match method:
		"煮汤","蒸煮":
			if items.has("意面"):return _result("家常汤面","面条吸足了汤汁。")
			if items.has("米饭"):return _result("暖锅杂烩粥","慢慢焖出米香。")
			if fish:return _result("清炖鱼汤","一勺鲜汤，暖到耳朵尖。")
			if fruit and not veg:return _result("水果甜汤","果子煮得软软的。")
			if veg:return _result("田园杂蔬汤" if method=="煮汤" else "清蒸时蔬",main+"的清香。")
			if items.has("嫩豆腐"):return _result("豆腐汤" if method=="煮汤" else "清蒸豆腐","勺子一碰就晃。")
			if items.has("鸡蛋"):return _result("蛋花汤" if method=="煮汤" else "蒸蛋羹","软嫩的蛋香。")
			if items.has("燕麦"):return _result("燕麦粥","暖暖的谷物香。")
		"煎炒","烘烤":
			if fish:return _result("香煎鲜鱼" if method=="煎炒" else "烤鲜鱼","鱼皮微微发脆。")
			if items.has("米饭"):return _result("家常炒饭" if method=="煎炒" else "烤饭团","锅边有一层薄脆。")
			if items.has("面粉") and any_of(items,["鸡蛋","牛奶","黄油","石磨豆浆"]):
				return _result("家常煎饼" if method=="煎炒" else "烤松糕",main+"味，松松软软。")
			if items.has("鸡蛋"):return _result("家常炒蛋" if method=="煎炒" else "香烤蛋盅","蛋香裹住了配料。")
			if veg:return _result("清炒时蔬" if method=="煎炒" else "田园烤盘",main+"烤出了甜味。" if method=="烘烤" else main+"还脆脆的。")
			if items.has("嫩豆腐"):return _result("香煎豆腐" if method=="煎炒" else "烤豆腐","表面金黄，里面还嫩着。")
			if fruit:return _result("暖水果拼盘","加热后果香更浓。")
			if items.has("麦穗吐司"):return _result("香脆吐司","面包边咔嚓响。")
		"搅打","热饮":
			if fruit or veg:
				if method=="热饮":return _result("暖果饮" if fruit else "热蔬菜汁",main+"的清甜。")
				return _result("鲜果奶昔" if fruit and items.has("牛奶") else "鲜榨果蔬汁",main+"的清甜。")
			if items.has("茶叶") and method=="热饮":return _result("现泡热茶","淡淡的茶香。")
			if any_of(items,["牛奶","石磨豆浆"]):return _result("热奶饮" if method=="热饮" else "绵密奶泡","入口软绵绵。")
		"拌装":
			if fish or any_of(items,["面粉","糯米粉","咖喱块","意面"]):return _mystery("冷锅问号","生料要先煮熟，换个锅吧。")
			if items.has("米饭"):return _result("一口饭团","一手就能拿住。")
			if items.has("麦穗吐司") and items.size()>1:return _result("口袋三明治","把配料塞进吐司。")
			if fruit or veg:return _result("缤纷沙拉",main+"切成了小块。")
	return _mystery("迷路漩涡","味道没能凑到一起。试试加一份主料，或换个做法。")
