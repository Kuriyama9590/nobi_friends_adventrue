extends RefCounted
## 商品图按图集行序登记。价格、库存和操作由购买页实时填写。
# 商品只在摊位、手帐和手工台出现。交给在用的卡片持有图集，同一页共用引擎资源缓存。
const SHEETS=["res://snow_street/menu0.res","res://snow_street/menu1.res",
	"res://snow_street/menu2.res","res://snow_street/menu3.res"]
const ITEMS=[
	"花束","椿花束","案头花环","干花书签","茶叶","青岚龙井","桂花乌龙","陈皮白茶","竹制茶则","鸡蛋","月兔团子","草莓大福","抹茶羊羹","七宝风铃","棉布手帕","雪灯明信片","木柄雨伞","面粉","牛奶","麦穗吐司","肉桂卷","牛角包","热可可","半刻美式","焦糖拿铁",
	"手冲雪顶","鲜鱼","海鸥鱼丸","烟熏鱼干","福满家香肠","蜜汁叉烧","手打肉丸","石磨豆浆","嫩豆腐","油豆腐","豆腐丸子","松子","核桃仁","红枣干","桂圆干","胡萝卜","白菜","香菇","土豆","草莓","苹果","蜜橘","红提","糖炒栗子","栗子糕",
	"栗子酱","大排档炒饭","热汤面","灯下砂锅","烤年糕","糖画","糖葫芦","龙须糖","糖花","松风煎茶","松风热茶","松风茶点","手作信纸","千羽折纸","花纸灯笼","毛笔","小盆栽","琉璃花插","香草盆栽","饭团","雪灯关东煮","橘子汽水","三明治","木质小火车","拼装轨道",
	"积木套装","雪灯相框","明信片套装","胶卷","洗衣液","香氛皂","衣物柔顺剂","洗衣篮","鹿角奶茶","珍珠奶茶","草莓奶昔","炭火串烧","章鱼烧","烤红薯","鲷鱼烧","酱油拉面","锅贴","热柚子茶","星星挂饰","胡萝卜浓汤","礼物","木屋","手套","手帐","圣诞树"]
const EXTRA={"关东煮":70,"三色团子":10,"苹果糖":56,"姜饼":20,"草莓牛奶":85}
const TINTS=["993453","326451","8a436c","495378","915027","603425","155779","99372a","85632c","75502a","476726","b73b43","9c5922","a22f1d","a72749","1f624f","51426f","30676c","007262","254778","564365","236389","9d4837"]
const Plan=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")

static func accent(shop:String)->String:
	var id:=Plan.NAMES.find(shop)
	if id>=0 and id<TINTS.size():return TINTS[id]
	if shop in Catalog.CART_NAMES:return TINTS[Catalog.CART_NAMES.find(shop)]
	return "185b59"

static func image(item:String)->AtlasTexture:
	var art:=AtlasTexture.new()
	if item=="草莓夹心蛋糕":
		art.atlas=preload("res://snow_street/menu_cake.res")
		art.region=Rect2(Vector2.ZERO,art.atlas.get_size())
		art.filter_clip=true
		return art
	var i:int=EXTRA.get(item,ITEMS.find(item))
	if i<0:i=95
	art.atlas=load(SHEETS[floori(i/25.)])
	var cell:=art.atlas.get_size()/5.
	art.region=Rect2(Vector2(i%5,floori((i%25)/5.))*cell,cell)
	art.region=art.region.grow(-6.)
	if i==18:art.region.position.x-=15.
	art.filter_clip=true
	return art

const SCENES="res://snow_street/menu4.res"
const VIEWS=[1,2,3,12,4,5,6,7,2,7,8,8,4,9,10,2,12,1,11,13,15,15,14]
static func scene(shop:String)->AtlasTexture:
	var id:=Plan.NAMES.find(shop)
	var k:int=VIEWS[id] if id>=0 and id<VIEWS.size() else (9 if shop in Catalog.CART_NAMES else {"便利店":11,"自动贩卖机":11,"奶茶店":14,"商店街":8}.get(shop,0))
	var a:=AtlasTexture.new()
	a.atlas=load(SCENES)
	var cell:=a.atlas.get_width()/4.
	a.region=Rect2((k%4)*cell+4.,floori(k/4.)*cell+25.,cell-8.,cell-44.)
	a.filter_clip=true
	return a

static func card(b:Button,item:String,ink:String,dim:int,tag:=false)->Button:
	b.icon=image(item)
	b.expand_icon=true
	b.add_theme_constant_override("icon_max_width",dim)
	b.add_theme_constant_override("h_separation",12)
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y=dim+4
	b.self_modulate=Color("fff9eb")
	for state in ["normal","hover","disabled","pressed"]:
		var tile:=StyleBoxFlat.new()
		tile.bg_color=Color(ink,.12 if state=="hover" else (.22 if state=="pressed" else .0))
		tile.content_margin_left=5
		tile.content_margin_right=6
		tile.content_margin_top=2
		tile.content_margin_bottom=2
		tile.border_color=Color(ink,.21)
		tile.border_width_bottom=1
		b.add_theme_stylebox_override(state,tile)
		b.add_theme_color_override("font"+("" if state=="normal" else "_"+state)+"_color",Color(ink))
	return b
