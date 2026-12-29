extends RefCounted
## 购买、入锅、上桌都复用街坊的库存。只在玩家确定要做这件事时结账。
const ScriptBook=preload("res://snow_street/tale_script.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const SOUP:="胡萝卜浓汤"
const DINER:="灯下大排档"

static func ingredient(st)->String:
	return "胡萝卜" if st.key=="market" else "牛奶"

static func total(sim,action:String)->int:
	var st=sim.days.tale
	if action=="buy":return st.cost(sim,ingredient(st))
	if action=="snack":return Catalog.CART_PRICES[ScriptBook.STALL[st.key]]
	if action=="order":
		var price:=0
		for item in ScriptBook.DISHES:price+=Catalog.price(DINER,item)
		return price
	return 0

static func payment(sim,action:String)->String:
	var st=sim.days.tale
	var price:=total(sim,action)
	var cost:=" %d 枚萝卜币"%price
	if price>sim.bag.money:return "跟 Bobo 凑"+cost
	if action=="snack":return ["分盒章鱼烧","掰开烤红薯","分鲷鱼烧","举起苹果糖"][ScriptBook.STALL.keys().find(st.key)]+cost
	if action=="order":return "五只入座 "+cost
	var item:=ingredient(st)
	var count:int=st.needed(sim,item)
	if count==0:return "带上已有的"+item
	return ("买%d根胡萝卜"%count if item=="胡萝卜" else "买一瓶牛奶")+cost

static func pay(game,action:String)->bool:
	var sim=game.sim
	var st=sim.days.tale
	var bag=sim.bag
	var actor:int=sim.selected
	var price:=total(sim,action)
	var cost:int=maxi(0,price-bag.money)
	var backup:Dictionary=bag.dump()
	# 玩家离开故事自由购物后，Bobo 可以在这一餐凑差额。不会把备用的萝卜币发进背包。
	if cost>0:bag.money+=cost
	var ok:=false
	match action:
		"buy":ok=st.purchase(sim,ingredient(st))
		"snack":
			var index:int=ScriptBook.STALL[st.key]
			var shop:String=Catalog.CART_NAMES[index]
			var item:String=Catalog.CART_ITEMS[index]
			ok=sim.actor().zone==0 and game.north.stall(sim.actor().p,game.CART_X)==item and sim.open(shop)
			if ok:ok=bag.buy(actor,item,shop) and bag.eat(actor,item)
		"order":
			ok=game.dining_id()==Shops.DINER and game.can_sit()
			for item in ScriptBook.DISHES:
				if not ok:break
				ok=bag.buy(actor,item,DINER) and bag.eat(actor,item)
	if not ok:
		bag.restore(backup)
		return false
	if cost>0:sim.note("Bobo 摸了摸口袋，又掏出了 %d 枚萝卜币。"%cost)
	return true

static func missing(sim)->String:
	for item in ["胡萝卜","牛奶"]:
		if sim.days.tale.needed(sim,item)>0:return item
	return ""

static func cook(sim,phone:=false)->bool:
	if sim.bag.quantity(7,SOUP)>0:return true
	return sim.days.tale.gather_food(sim) and sim.days.night.prepare(sim,phone)
