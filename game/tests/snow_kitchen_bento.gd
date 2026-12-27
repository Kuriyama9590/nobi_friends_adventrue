extends SceneTree
## 「我的拿手菜」与三格便当独立无头回归。数据段走真实厨房账本、回家回礼协议与家庭存档，
## UI 段走真实厨房页：装盒入口、格位与加菜、帮我搭配、饭盒取回，鼠标、触屏与键盘并用。
const Sim = preload("res://snow_street/life_state.gd")
const Book = preload("res://snow_street/kitchen_book.gd")
const Menu = preload("res://snow_street/kitchen_menu.gd")
const Bento = preload("res://snow_street/kitchen_bento.gd")
const Skills = preload("res://snow_street/kitchen_practice.gd")
const Finds = preload("res://snow_street/kitchen_finds.gd")
const Daily = preload("res://snow_street/daily_pages.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const Icon = preload("res://snow_street/daily_icons.gd")
const Picture = preload("res://snow_street/kitchen_print.gd")
const Catalog = Sim.Pantry.Catalog
const R = Book.Recipes
const Cake := "基础蛋糕胚"
const Soup := "胡萝卜浓汤"

var checks := 0
var failed := 0

func check(ok:bool, title:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",title)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_learn()
	_portions()
	_propose_rules()
	_pack_rules()
	_choose_rules()
	_save_load()
	_homecoming_flow()
	await _ui_flow()
	print("snow_kitchen_bento ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _home() -> Sim:
	var sim := Sim.new([])
	for i in 5:
		sim.people[i].zone=1
		sim.people[i].p=Vector2(14.55,2.05)+Vector2(i*.31,0)
		sim.people[i].stair=-1.
		sim.people[i].busy=""
	return sim

func _away(sim:Sim,who:int) -> void:
	sim.people[who].zone=0
	sim.people[who].p=Vector2(58.,-4.)
	sim.people[who].stair=-1.
	sim.people[who].busy=""

func _floor(sim:Sim,who:int,level:int) -> void:
	sim.people[who].zone=level
	sim.people[who].p=Vector2(14.55,2.05)
	sim.people[who].stair=-1.
	sim.people[who].busy=""

func _stock(sim:Sim,needs:Dictionary) -> void:
	for item in needs:
		for n in needs[item]:
			var done := false
			if Catalog.KITCHEN_ORDER.has(item):
				done=sim.days.kitchen.order(sim,item)
			else:
				for shop in Catalog.SHOPS:
					if Catalog.sells(shop,item):
						done=sim.bag.buy(sim.selected,item,shop)
						if done:break
			check(done,"购买 "+item)

func _cook_plan(sim:Sim,plan:Dictionary,label:String,helper:=-1) -> int:
	_stock(sim,R.needs(plan))
	var id:int=sim.days.kitchen.cook(sim,plan,helper)
	check(id>=0,"制作 "+label)
	return id

func _cook(sim:Sim,dish:String,helper:=-1) -> int:
	return _cook_plan(sim,R.recipe(dish),dish,helper)

func _cook_harvest(sim:Sim,dish:String) -> int:
	return _cook_harvest_plan(sim,R.recipe(dish),dish)

func _cook_harvest_plan(sim:Sim,plan:Dictionary,label:String) -> int:
	for item in R.needs(plan):
		if item in Sim.Pantry.HARVEST:
			check(sim.bag.store_harvest(item,R.needs(plan)[item]),"自种收成入库 "+item)
		else:
			_stock(sim,{item:R.needs(plan)[item]})
	var id:int=sim.days.kitchen.cook(sim,plan)
	check(id>=0,"用自种收成制作 "+label)
	check(id>=0 and sim.days.kitchen.entries[id].has("harvest"),"自种用料记进成品")
	return id

const RicePlan := "煎炒"

func _next_day(sim:Sim) -> void:
	var dim:int=[31,28,31,30,31,30,31,31,30,31,30,31][sim.month-1]
	if sim.month==2 and sim.year%4==0 and (sim.year%100!=0 or sim.year%400!=0):dim=29
	sim.date+=1
	if sim.date>dim:
		sim.date=1
		sim.month+=1
		if sim.month>12:
			sim.month=1
			sim.year+=1

func _all_lines(sim:Sim) -> Array:
	var out:Array=[]
	for key in sim.days.diary.pages:
		out.append_array(sim.days.diary.pages[key].lines)
	return out

func _last_button(ui:Host,prefix:String) -> Button:
	var found:Button=null
	for b in ui.content.find_children("*","Button",true,false):
		if is_instance_valid(b) and b.text.begins_with(prefix):found=b
	return found

func _dbg_page(ui:Host,where:String,k) -> void:
	var words:PackedStringArray=[]
	for b in ui.content.find_children("*","Button",true,false):
		if is_instance_valid(b):words.append(b.text)
	var texts:PackedStringArray=[]
	for l in ui.content.find_children("*","Label",true,false):
		if is_instance_valid(l):texts.append(str(l.text))
	print("DBG ",where," screen=",ui.menu.screen," drawer=",ui.menu.drawer,
		" selected=",ui.menu.selected," recipient=",ui.menu.recipient," box=",ui.menu.box,
		" packs=",k.packs.size()," slots=",ui.menu.slot,
		" buttons=",words," labels=",texts)

func _learn() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	check(Skills.learned(k,0).is_empty(),"没下厨就没有拿手菜")
	var egg:int=_cook(sim,"煎蛋")
	_cook(sim,Soup)
	_cook_plan(sim,Finds.example("家常炒饭"),"家常炒饭")
	var learned:Dictionary=Skills.learned(k,0)
	check(learned.size()==Skills.MIX_AFTER,"三道不同菜解锁帮我搭配")
	check(learned["煎蛋"].id==egg and learned["煎蛋"].count==1,"拿手菜记到具体那次")
	k.rename(egg,"我的午饭")
	check(Skills.learned(k,0).size()==3,"改名不多记一次")
	var egg2:int=_cook(sim,"煎蛋")
	learned=Skills.learned(k,0)
	check(learned["煎蛋"].count==2 and learned["煎蛋"].id==egg2,"同一道菜按次数累计且指向最近一次")
	var egg3:int=_cook(sim,"煎蛋",1)
	check(Skills.learned(k,1).size()==1 and Skills.learned(k,1)["煎蛋"].id==egg3,"帮厨也算学过一起做的菜")
	check(k.practice(0)==5 and k.practice(1)==1,"手记按制作次数累计")
	var best:Array=Skills.best(learned)
	check(best.size()==3 and best[0]=="煎蛋","拿手菜榜单按次数排序")
	var dark:Dictionary=R.plan("搅打",{"鲜鱼":1,"草莓":1,"浓可可":1})
	_stock(sim,R.needs(dark))
	var dark_id:int=k.cook(sim,dark)
	check(dark_id>=0,"黑暗料理入账")
	check(not Skills.learned(k,0).has("黑暗料理"),"黑暗料理不算拿手菜")
	var sunk:Dictionary=R.recipe(Cake)
	sunk.bake={"mix":"快速搅打","heat":"高温快烤","job":"看烤箱","rescued":false}
	_stock(sim,R.needs(sunk))
	var sunk_id:int=k.cook(sim,sunk)
	check(sunk_id>=0,"烤塌入账")
	check(not Skills.learned(k,0).has(R.SUNKEN),"塌胚不算拿手菜")

func _portions() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var cake:int=_cook_plan(sim,R.recipe(R.BASE_NAME),Cake)
	check(k.left(cake)==5,"整只蛋糕算五份")
	var offers:Array=k.market_items()
	check(offers.size()==1 and offers[0].whole and offers[0].remaining==1,"未切蛋糕按整只上架")
	check(k.cut(cake),"切开蛋糕")
	check(k.left(cake)==5,"切开不减少份数")
	check(k._offer(cake).remaining==5,"切开后按片上架")
	check(k.sell(cake,2),"集市卖出两片")
	check(k.left(cake)==3,"卖出后份数减少")
	check(k.share(sim,cake,[0]),"自己吃掉一片")
	check(k.left(cake)==2,"分食消耗一片")
	check(k.pack_meal(sim,[{"id":cake,"slot":0}],0,"竹编盒"),"装出一格便当")
	check(k.left(cake)==1,"装盒再预留一份")
	check(k.reclaim(sim,0),"放回料理台")
	check(k.left(cake)==2,"取回还原份数")
	var soup:int=_cook(sim,Soup)
	check(k.left(soup)==1,"单份菜只有一份")
	check(k.pack_meal(sim,[{"id":soup,"slot":0}],0,"竹编盒"),"单份菜也能装盒")
	check(k.left(soup)==0,"装盒后没有剩余")
	check(not k.pack_meal(sim,[{"id":soup,"slot":1}],0,"竹编盒") and k.error.contains("已经分完"),"份数不够不能重复装")

func _propose_rules() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var egg:int=_cook(sim,"煎蛋")
	var fish:int=_cook_plan(sim,Finds.example("清炖鱼汤"),"清炖鱼汤")
	_cook_plan(sim,Finds.example("家常炒饭"),"家常炒饭")
	check(Skills.propose(k,0,1,[]).is_empty(),"没有已选菜不给建议")
	check(Skills.propose(k,0,-1,[egg]).is_empty(),"收饭人无效不给建议")
	check(Skills.propose(k,0,1,[egg,fish,egg]).is_empty(),"三格已满不给建议")
	var fresh:=_home()
	var f1:int=_cook(fresh,"煎蛋")
	check(Skills.propose(fresh.days.kitchen,0,1,[f1]).is_empty(),"只做过一道菜还不能帮我搭配")
	var fish2:int=_cook_plan(sim,Finds.example("清炖鱼汤"),"清炖鱼汤")
	check(k.taste(sim,fish2,1)!="","伙伴尝过清炖鱼汤")
	check(k.prefer(fish2,1),"记下伙伴的偏爱")
	var picks:Array=Skills.propose(k,0,1,[egg])
	check(picks.size()==2,"帮我搭配补到三格")
	check(picks[0]==fish2,"优先收饭人偏爱的做法")
	check(not picks.has(egg) and picks.count(fish2)==1,"建议不与已选的菜重名")
	var fish3:int=_cook_harvest_plan(sim,Finds.example("清炖鱼汤"),"清炖鱼汤")
	picks=Skills.propose(k,0,1,[egg])
	check(picks[0]==fish3 and not picks.has(fish2),"自种收成在偏爱的同款里排前")
	check(picks[1]==_rice_id(k),"偏爱的自种胜出后接着补主食")
	picks=Skills.propose(k,0,2,[egg])
	check(picks.size()==2 and picks[0]==_rice_id(k),"没有偏爱时先补主食")
	check(picks.has(fish3) and not picks.has(fish2),"自种收成的鱼汤胜过普通同款")
	var cake:int=_cook_plan(sim,R.recipe(R.BASE_NAME),Cake)
	check(not Skills._stock(k,[egg]).has(cake),"未切蛋糕不进建议候选")
	check(k.cut(cake) and Skills._stock(k,[egg]).has(cake),"切开以后进候选")

func _rice_id(k) -> int:
	for i in k.entries.size():
		if R.resolve(k.entries[i].plan).dish=="家常炒饭":return i
	return -1

func _pack_rules() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var cake:int=_cook_plan(sim,R.recipe(R.BASE_NAME),Cake)
	var soup:int=_cook(sim,Soup)
	var soup2:int=_cook(sim,Soup)
	var dark:Dictionary=R.plan("搅打",{"鲜鱼":1,"草莓":1,"浓可可":1})
	_stock(sim,R.needs(dark))
	var dark_id:int=k.cook(sim,dark)
	check(dark_id>=0,"黑暗料理入账")
	check(not k.pack_meal(sim,[{"id":cake,"slot":0}],0,"竹编盒") and k.error.contains("切成五块"),"未切蛋糕不能装盒")
	check(k.cut(cake),"切开蛋糕")
	var before:Dictionary=sim.bag.dump()
	var used0:int=k.entries[cake].used
	check(k.pack_meal(sim,[{"id":cake,"slot":0}],0,"竹编盒"),"装出一格便当")
	check(sim.bag.dump()==before and k.entries[cake].used==used0,"装盒不动材料也不扣成品")
	check(not k.pack_meal(sim,[{"id":soup,"slot":0}],0,"竹编盒") and k.error.contains("这格已有菜"),"同格不能重复装")
	check(not k.pack_meal(sim,[{"id":soup,"slot":1}],0,"兔耳盒") and k.error.contains("另一种盒子"),"同一只盒不能混盒型")
	check(k.pack_meal(sim,[{"id":soup,"slot":0}],1,"留饭"),"留饭可与便当装同一格")
	_away(sim,2)
	check(not k.pack_meal(sim,[{"id":soup2,"slot":2}],2,"竹编盒") and k.error.contains("改成留饭"),"伙伴不在身边不能装便当")
	check(k.pack_meal(sim,[{"id":soup2,"slot":2}],2,"留饭"),"不在家也能留饭")
	check(k.homecoming.waiting.size()==1,"留饭登记等待回家")
	check(not k.pack_meal(sim,[{"id":dark_id,"slot":0}],3,"竹编盒") and k.error.contains("黑暗"),"黑暗料理不能装盒")
	check(k.sell(cake,3),"集市卖到只剩一份可装")
	check(not k.pack_meal(sim,[{"id":cake,"slot":0},{"id":cake,"slot":1},{"id":cake,"slot":2}],1,"竹编盒") and k.error.contains("不够装进这些格子"),"整盒清点份数不足")
	var cake2:int=_cook_plan(sim,R.recipe(R.BASE_NAME),"再来一只蛋糕")
	k.cut(cake2)
	check(not k.pack_meal(sim,[{"id":cake,"slot":1},{"id":cake,"slot":2},{"id":cake,"slot":0},{"id":cake,"slot":1}],0,"竹编盒") and k.error.contains("一到三格"),"一只饭盒最多三格")
	check(k.pack_meal(sim,[{"id":cake2,"slot":1},{"id":cake2,"slot":2}],1,"竹编盒"),"剩余份数够时可以装满")
	sim.select(1)
	check(not k.reclaim(sim,0),"别人的留饭不能取回")
	sim.select(0)
	var waiting_id:int=k.homecoming.waiting[0].id
	check(k.reclaim(sim,2),"留饭人可以取回自己留的饭")
	check(k.homecoming.waiting.is_empty() and k.packs.any(func(p):return p.id==waiting_id)==false,"取回后撤销等待")

class _KStub:
	var _book
	var _sim
	var recipient := 0
	var box := "兔耳盒"
	var slot := 0
	var selected := -1
	var drawer := "送给"
	var refreshes := 0
	func _refresh(_hard := false) -> void:
		refreshes += 1

func _choose_rules() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var cake:int=_cook_plan(sim,R.recipe(R.BASE_NAME),Cake)
	k.cut(cake)
	var cake2:int=_cook_plan(sim,R.recipe(R.BASE_NAME),"预览主格蛋糕")
	var soup:int=_cook(sim,Soup)
	var soup2:int=_cook(sim,Soup)
	var soup3:int=_cook(sim,Soup)
	# Bobo 的竹编盒先只锁左格：A 验证主格保留与附加菜挪位，B 再锁主格，D 装满第三格。
	check(k.pack_meal(sim,[{"id":soup3,"slot":1}],1,"竹编盒"),"Bobo 竹编盒先装左格")
	var packs_locked:String=var_to_str(k.packs)
	var used_locked:String=var_to_str(k.entries.map(func(e):return e.used))
	var b:Bento=Bento.new()
	var ks:=_KStub.new()
	ks._book=k
	ks._sim=sim
	ks.recipient=0
	ks.box="兔耳盒"
	b.begin(ks)
	ks.selected=soup
	b._extra[1]=soup2
	# A 换收饭人：沿用对方已有盒型，冲突的那份附加菜挪到空格，主格不动。
	b._choose(ks,"recipient",1)
	check(ks.recipient==1 and ks.box=="竹编盒","切收饭人后沿用对方竹编盒")
	check(b._extra.size()==1 and int(b._extra.get(2,-1))==soup2,"冲突附加菜挪到右格")
	check(ks.slot==0,"主格摆位保留")
	check(b._feedback.contains("先沿用这只盒子"),"沿用盒型有提示")
	check(ks.drawer=="" and ks.refreshes>=1,"选完收起抽屉并刷新")
	check(var_to_str(k.packs)==packs_locked and var_to_str(k.entries.map(func(e):return e.used))==used_locked,"A 预览不扣菜也不动已锁的格")
	# B 主格撞锁格：只挪主格到右格，附加菜保持。
	check(k.pack_meal(sim,[{"id":cake,"slot":0}],1,"竹编盒"),"Bobo 竹编盒再装主格")
	packs_locked=var_to_str(k.packs)
	used_locked=var_to_str(k.entries.map(func(e):return e.used))
	var b2:Bento=Bento.new()
	var ks2:=_KStub.new()
	ks2._book=k
	ks2._sim=sim
	ks2.recipient=0
	ks2.box="兔耳盒"
	b2.begin(ks2)
	ks2.selected=cake2
	ks2.slot=1
	b2._choose(ks2,"recipient",1)
	check(ks2.slot==2 and b2._extra.is_empty(),"主格撞锁格挪到右格")
	check(ks2.box=="竹编盒" and ks2.recipient==1,"B 沿用竹编盒")
	check(var_to_str(k.packs)==packs_locked and var_to_str(k.entries.map(func(e):return e.used))==used_locked,"B 预览不扣菜也不动已锁的格")
	# C 两份放不下：整单拒绝，摆法、收饭人与盒型都保持。
	var b3:Bento=Bento.new()
	var ks3:=_KStub.new()
	ks3._book=k
	ks3._sim=sim
	ks3.recipient=0
	ks3.box="兔耳盒"
	b3.begin(ks3)
	ks3.selected=cake2
	b3._extra[1]=soup
	b3._choose(ks3,"recipient",1)
	check(b3._feedback.contains("放不下这 2 份") and b3._feedback.contains("摆法留着"),"两份放不下整单拒绝")
	check(ks3.recipient==0 and ks3.box=="兔耳盒","拒绝后收饭人与盒型不变")
	check(b3._extra.size()==1 and int(b3._extra.get(1,-1))==soup and ks3.slot==0,"拒绝后摆法原处保留")
	check(var_to_str(k.packs)==packs_locked and var_to_str(k.entries.map(func(e):return e.used))==used_locked,"C 预览不扣菜也不动已锁的格")
	# D 单份进满盒：仍可切过去查看满盒。
	check(k.pack_meal(sim,[{"id":soup2,"slot":2}],1,"竹编盒"),"Bobo 竹编盒装满第三格")
	var b4:Bento=Bento.new()
	var ks4:=_KStub.new()
	ks4._book=k
	ks4._sim=sim
	ks4.recipient=0
	ks4.box="兔耳盒"
	b4.begin(ks4)
	ks4.selected=soup2
	packs_locked=var_to_str(k.packs)
	used_locked=var_to_str(k.entries.map(func(e):return e.used))
	b4._choose(ks4,"recipient",1)
	check(ks4.recipient==1 and ks4.box=="竹编盒","单份可切进满盒")
	check(b4._feedback.contains("先沿用这只盒子") and not b4._feedback.contains("放不下"),"满盒单份沿用提示不放不下")
	check(b4._existing(ks4).size()==3,"满盒三格都在")
	check(ks4.slot==0 and b4._extra.is_empty(),"单份摆位不变")
	check(var_to_str(k.packs)==packs_locked and var_to_str(k.entries.map(func(e):return e.used))==used_locked,"D 预览不扣菜也不动已锁的格")
	# E 盒型条件不变：留饭始终独立可选。
	var b5:Bento=Bento.new()
	var ks5:=_KStub.new()
	ks5._book=k
	ks5._sim=sim
	ks5.recipient=1
	ks5.box="竹编盒"
	b5.begin(ks5)
	ks5.selected=soup2
	b5._choose(ks5,"box","留饭")
	check(ks5.box=="留饭" and ks5.recipient==1,"留饭不受对方盒型影响")
	check(b5._feedback=="","选留饭无沿用提示")
	check(Book.BOXES==["竹编盒","兔耳盒","留饭"],"盒型清单保持不变")
	check(var_to_str(k.packs)==packs_locked and var_to_str(k.entries.map(func(e):return e.used))==used_locked,"E 预览不扣菜也不动已锁的格")

func _save_load() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var cake:int=_cook_plan(sim,R.recipe(R.BASE_NAME),Cake)
	k.cut(cake)
	var soup:int=_cook(sim,Soup)
	k.pack_meal(sim,[{"id":cake,"slot":0},{"id":cake,"slot":1}],0,"竹编盒")
	_away(sim,2)
	k.pack_meal(sim,[{"id":soup,"slot":0}],2,"留饭")
	k.taste(sim,cake,1)
	k.prefer(cake,1)
	var data:Dictionary=k.save()
	var k2 := Book.new()
	check(k2.restore(str_to_var(var_to_str(data))),"便当账本完整存读")
	check(k2.packs.size()==3 and k2.entries.size()==2,"装盒与成品一起还原")
	check(k2.left(cake)==3 and k2.packs[2].box=="留饭","份数与盒位一致")
	check(k2.homecoming.waiting.size()==1,"留饭等待一起存读")
	check(k2.favorites.has(1),"偏爱一起存读")
	check(sim.days.restore(str_to_var(var_to_str(sim.days.save()))),"家庭档整包存读")
	check(sim.days.kitchen.packs.size()==3,"家庭档保留便当")
	var single:Dictionary=str_to_var(var_to_str(data))
	single.erase("homecoming")
	single.packs=[data.packs[0]]
	var k3 := Book.new()
	check(k3.restore(single),"单格旧档可以读入")
	check(k3.packs.size()==1 and k3.left(cake)==4,"旧档份数照旧")
	var bad:Dictionary=str_to_var(var_to_str(single))
	var row:Dictionary=bad.packs[0]
	bad.packs=[row,{"id":row.id,"who":row.who,"sender":row.sender,"box":row.box,"slot":row.slot}]
	check(not Book.new().restore(str_to_var(var_to_str(bad))),"同格两份被拒绝")

func _homecoming_flow() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var soup:int=_cook(sim,Soup)
	_away(sim,2)
	check(k.pack_meal(sim,[{"id":soup,"slot":0}],2,"留饭"),"给晚归的伙伴留饭")
	var day:int=Diary.day(sim)
	check(k.homecoming.waiting[0].left==day,"等待登记当天日期")
	_floor(sim,2,1)
	k.update(sim,.016)
	check(k.homecoming.waiting[0].found==day,"回家当天自动发现留饭")
	check(_all_lines(sim).any(func(t):return "留饭" in str(t)),"发现记进家庭日记")
	var parcel:Dictionary=k.packs[0]
	check(k.homecoming.thanks(sim,k,parcel)!="","饭盒能拿到感谢语")
	sim.select(1)
	check(not k.eat_pack(sim,0) and k.error.contains("留给别人"),"别人的留饭不能动")
	sim.select(2)
	_away(sim,2)
	check(not k.eat_pack(sim,0) and k.error.contains("到家"),"没到家不能吃留饭")
	_floor(sim,2,1)
	check(k.eat_pack(sim,0),"到家吃掉留饭")
	check(k.packs.is_empty() and k.entries[soup].used==1,"吃完结清份数")
	check(k.homecoming.waiting.is_empty() and k.homecoming.cards.size()==1,"吃完生成回礼卡")
	check(sim.dirty_dishes==1,"留饭碗筷进洗碗池")
	var card:Dictionary=k.homecoming.cards[0]
	check(card.who==2 and card.sender==0,"回礼记下双方")
	sim.select(0)
	check(k.homecoming.tomorrow(sim).contains("明天"),"吃完当天饭盒提示明晚再来看")
	_next_day(sim)
	check(k.homecoming.visible_cards(sim).size()==1,"次日回礼可见")
	var wave:int=sim.days.wave
	check(k.homecoming.open(sim,card),"拆开回礼")
	check(sim.days.wave==wave+1,"拆盒翻一页")
	check(k.homecoming.keep(sim,card),"回礼可收藏")
	var soup2:int=_cook(sim,Soup)
	check(k.pack_meal(sim,[{"id":soup2,"slot":1}],2,"留饭"),"再留一份给在家伙伴")
	check(k.homecoming.waiting.is_empty(),"在家的伙伴不留等待")
	sim.select(1)
	check(not k.reclaim(sim,0),"别人的留饭不能取回")
	sim.select(0)
	check(k.reclaim(sim,0),"留饭人可以取回自己的留饭")

class Host extends ScrollContainer:
	var phone := false
	var content := VBoxContainer.new()
	var menu
	var daily
	var game := {}
	var page := ""
	var destination := ""
	var portable := false
	var bold:Font = Folio.RoundFace
	var regular:Font = Folio.RoundFace
	func build(sim,touch:bool) -> void:
		phone=touch
		menu=Menu.new()
		daily=Daily.new()
		daily.ui=self
		daily.sim=sim
		game={"sim":sim,"near_name":"客厅","celebrate":Callable(self,"_noop"),
			"after":{"go":Callable(self,"_noop")}}
		size=Vector2(430,760)
		horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		add_child(content)
	func _noop(_x=0) -> void: pass
	func button(parent:Node,words:String,action:Callable,_active:bool,pt:int=0) -> Button:
		var b := Button.new()
		b.text=words
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		parent.add_child(b)
		b.pressed.connect(action)
		return b
	func label(parent:Node,words:String,pt:int,color:String) -> Label:
		var l := Label.new()
		l.text=words
		l.add_theme_font_size_override("font_size",pt)
		l.add_theme_color_override("font_color",Color(color))
		parent.add_child(l)
		return l
	func style(color:String,radius:int) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color=Color(color)
		s.set_corner_radius_all(radius)
		s.set_border_width_all(0)
		return s
	func bar(parent:Node) -> HBoxContainer:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",4)
		parent.add_child(row)
		return row
	func show_page(where:String) -> void:
		page=where
		destination=where
		rebuild()
	func travel(place:String) -> void:
		destination=place
	func rebuild() -> void:
		for c in content.get_children():
			content.remove_child(c)
			c.queue_free()
		if portable:menu.packed_page(self)
		else:menu.page(self)
	func find_button(prefix:String) -> Button:
		for b in content.find_children("*","Button",true,false):
			if is_instance_valid(b) and b.text.begins_with(prefix):return b
		return null
	func find_link(words:String) -> Button:
		for b in content.find_children("*","Button",true,false):
			if is_instance_valid(b) and words in b.text:return b
		return null

func _labels(ui:Host) -> Array:
	var out:Array=[]
	for l in ui.content.find_children("*","Label",true,false):
		if is_instance_valid(l):out.append(str(l.text))
	return out

func _has_text(ui:Host,needle:String) -> bool:
	return _labels(ui).any(func(t):return needle in t)

func _click_at(b:Button,item:String) -> void:
	var center:Vector2=b.get_global_rect().get_center()
	check(Rect2(Vector2.ZERO,Vector2(root.size)).has_point(center),item+" 屏内位置")
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=center
		click.global_position=center
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click,true)
		await process_frame
	await process_frame

func _touch_at(b:Button,item:String) -> bool:
	var center:Vector2=b.get_global_rect().get_center()
	var hit:=[false]
	b.pressed.connect(func():hit[0]=true)
	for down in [true,false]:
		var tap:=InputEventScreenTouch.new()
		tap.index=2
		tap.position=center
		tap.pressed=down
		root.push_input(tap,true)
		await process_frame
	await process_frame
	check(hit[0],item+" 触屏可按下并触发")
	return hit[0]

func _key_on(b:Button,item:String) -> bool:
	var hit:=[false]
	b.pressed.connect(func():hit[0]=true)
	b.grab_focus()
	await process_frame
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=KEY_ENTER
		key.physical_keycode=KEY_ENTER
		key.pressed=down
		root.push_input(key,true)
		await process_frame
	await process_frame
	check(hit[0],item+" 键盘回车可触发")
	return hit[0]

func _scroll_to(ui:Host,b:Control) -> void:
	# 导航链接排在页面底部，真实滚动到可见处再点。
	var scroll:=ui.content.get_parent() as ScrollContainer
	if scroll!=null:
		var target:=int(b.global_position.y-ui.content.global_position.y)
		scroll.scroll_vertical=clampi(target,0,int(ui.content.size.y))
		await process_frame
		await process_frame

func _open_via_parcels(ui:Host,id:int) -> void:
	ui.menu._open_entry(id)
	await process_frame
	var link:Button=ui.find_button("便当与留饭")
	check(link!=null,"成品页有便当与留饭入口")
	if link!=null:await _click_at(link,"真实点击便当与留饭")
	await process_frame
	check(ui.menu.screen=="装盒","进入装盒页")

func _ui_flow() -> void:
	root.size=Vector2i(480,800)
	var sim := _home()
	var k := sim.days.kitchen
	var soup1:int=_cook(sim,Soup)
	var egg:int=_cook(sim,"煎蛋")
	var rice:int=_cook_plan(sim,Finds.example("家常炒饭"),"家常炒饭")
	var cake:int=_cook_plan(sim,R.recipe(R.BASE_NAME),Cake)
	k.cut(cake)
	var soup2:int=_cook(sim,Soup)
	var ui:Host=Host.new()
	root.add_child(ui)
	ui.build(sim,false)
	await process_frame
	await process_frame
	ui.menu.page(ui)
	await process_frame
	var daily_link:Button=ui.find_button("手记与饭盒")
	check(daily_link!=null,"厨房首页有日常抽屉入口")
	if daily_link!=null:await _click_at(daily_link,"真实展开日常抽屉")
	await process_frame
	var box_btn:Button=ui.find_button("饭盒")
	check(box_btn!=null,"日常抽屉里有饭盒入口")
	if box_btn!=null:await _click_at(box_btn,"真实点击饭盒入口")
	await process_frame
	check(ui.menu.screen=="饭盒","进入饭盒页")
	var note_btn:Button=ui.find_button("手记")
	check(note_btn!=null,"饭盒可回手记")
	if note_btn!=null:await _click_at(note_btn,"真实点击手记")
	await process_frame
	var soup_row:Button=_last_button(ui,Soup)
	check(soup_row!=null,"手记列出做好的蛋花汤")
	if soup_row!=null:await _click_at(soup_row,"真实点开蛋花汤成品")
	await process_frame
	var located: bool = ui.menu.screen=="出锅" and ui.menu.selected==soup1
	check(located,"成品页定位到蛋花汤")
	if not located:
		print("DBG 定位失败 screen=",ui.menu.screen," selected=",ui.menu.selected," want=",soup1)
	await _open_via_parcels(ui,soup1)
	check(_has_text(ui,sim.HEROES[0]+" 的竹编盒"),"装盒页写明收饭人与盒型")
	check(_has_text(ui,"装给身边的伙伴"),"便当说明带出门")
	var cell_count:int=0
	var empty_icons:int=0
	var preview_dish:Control=null
	for b in ui.content.find_children("*","Button",true,false):
		if is_instance_valid(b) and b.text in ["主格","左格","右格"]:
			cell_count+=1
			var stamp:=b.get_node_or_null("DailyIcon")
			if stamp is Icon and stamp.kind=="餐点":empty_icons+=1
			for c in b.find_children("*","Control",true,false):
				if c is Picture:preview_dish=c
	check(cell_count==3,"装盒页摆出三格")
	check(empty_icons==2,"另两格空位带餐点图标")
	check(preview_dish!=null and preview_dish.thumbnail,"主菜进预览格并带缩略画")
	check(_has_text(ui,"主格　"),"活动格先落在主格")
	_dbg_page(ui,"首个装盒页",k)
	check(ui.find_button("装好这一份")!=null,"可装单格")
	check(ui.find_button("换一位伙伴")!=null and ui.find_button("换饭盒或留饭")!=null,"可换伙伴与盒型")
	check(ui.find_button("再装一道")!=null and ui.find_button("暂时不装")!=null,"可加菜也可取消")
	var snapshot:Dictionary=sim.bag.dump()
	var cancel:Button=ui.find_button("暂时不装")
	if cancel!=null:await _click_at(cancel,"真实点击暂时不装")
	await process_frame
	check(ui.menu.screen=="出锅" and k.packs.is_empty(),"取消不装盒")
	check(sim.bag.dump()==snapshot,"取消不动任何材料")
	await _open_via_parcels(ui,soup1)
	var confirm:Button=ui.find_button("装好这一份")
	check(confirm!=null,"装盒页再次给出确认键")
	if confirm!=null:await _key_on(confirm,"装好这一份")
	await process_frame
	check(k.packs.size()==1 and k.packs[0].slot==0 and k.packs[0].who==0,"键盘确认装出主格便当")
	check(k.left(soup1)==0 and k.entries[soup1].used==0,"装盒只预留成品，不直接扣份数")
	check(sim.bag.dump()==snapshot,"装盒不动冰箱材料")
	check(ui.menu.screen=="出锅","装好回到成品页")
	check(sim.message.contains("装好了便当"),"装盒提示写进留言")
	ui.menu._go("手记")
	await process_frame
	var egg_row:Button=ui.find_button("煎蛋")
	check(egg_row!=null,"手记列出煎蛋")
	if egg_row!=null:await _click_at(egg_row,"真实点开煎蛋成品")
	await process_frame
	await _open_via_parcels(ui,egg)
	var filled:Button=ui.find_button("主格 · 已装")
	check(filled!=null and filled.disabled,"已装的主格上锁不可再点")
	check(_has_text(ui,"左格"),"空位自动让给左格")
	ui.menu.box="兔耳盒"
	ui.menu._go("装盒")
	await process_frame
	check(_has_text(ui,"的竹编盒") and not _has_text(ui,"的兔耳盒"),"同一只随身盒沿用原盒型")
	var box_link:Button=ui.find_button("换饭盒或留饭")
	if box_link!=null:await _click_at(box_link,"真实展开换盒抽屉")
	await process_frame
	var liu:Button=ui.find_button("留饭")
	check(liu!=null,"盒型抽屉有留饭")
	if liu!=null:await _click_at(liu,"真实选择留饭")
	await process_frame
	check(_has_text(ui,"的留饭") and _has_text(ui,"留在家里"),"切到留饭盒说明用途")
	var back_box:Button=ui.find_button("换饭盒或留饭")
	if back_box!=null:await _click_at(back_box,"真实展开换盒抽屉")
	await process_frame
	var zhu:Button=ui.find_button("竹编盒")
	if zhu!=null:await _click_at(zhu,"真实换回竹编盒")
	await process_frame
	check(ui.find_button("主格 · 已装")!=null,"换回竹编盒后已装格仍在")
	# 新增：俯视饭盒格位与视觉位置对应，点空格换位置。
	var tray:Control=null
	for c in ui.content.find_children("*","Control",true,false):
		if c.name=="LunchBox":tray=c
	check(tray!=null,"装盒页有俯视饭盒插画")
	if tray!=null:
		var cells:Array=tray.find_children("*","Button",true,false)
		check(cells.size()==3,"饭盒三格都可点")
		if cells.size()==3:
			var c0:Control=null
			var c1:Control=null
			var c2:Control=null
			for b in cells:
				var label:=str(b.text)
				if label.begins_with("主格"):c0=b
				elif label.begins_with("左格"):c1=b
				elif label.begins_with("右格"):c2=b
			check(c0!=null and c1!=null and c2!=null,"主左右三格按钮齐备")
			if c0!=null and c1!=null and c2!=null:
				var r0:=c0.get_global_rect()
				var r1:=c1.get_global_rect()
				var r2:=c2.get_global_rect()
				var mx:float=r0.position.x+r0.size.x*.5
				var lx:float=r1.position.x+r1.size.x*.5
				var rx:float=r2.position.x+r2.size.x*.5
				check(lx<mx and mx<rx,"视觉左右依次为左格主格右格")
				check(absf(mx-tray.global_position.x-tray.size.x*.5)<2.0,"主格落在饭盒视觉中心")
				check(absf(r0.position.y-r1.position.y)<1.0 and absf(r0.position.y-r2.position.y)<1.0,"三格在同一行")
				var caps:Array=tray.find_children("*","Label",true,false)
				check(caps.size()==3,"格位标注三条")
				if caps.size()==3:
					var ordered:=caps.duplicate()
					ordered.sort_custom(func(a,b):return a.get_global_rect().position.x+a.get_global_rect().size.x*.5<b.get_global_rect().position.x+b.get_global_rect().size.x*.5)
					check(ordered[0]==caps[1] and ordered[1]==caps[0] and ordered[2]==caps[2],"标注按视觉左中右对应主左格居中右格")
			await _click_at(c2,"真实点击空右格换位置")
			await process_frame
			check(_has_text(ui,"右格　"),"点空格后主菜换到右格")
			var tray_back:Control=null
			for c in ui.content.find_children("*","Control",true,false):
				if c.name=="LunchBox":tray_back=c
			if tray_back!=null:
				var again:Array=tray_back.find_children("*","Button",true,false)
				if again.size()==3:await _click_at(again[1],"真实点回空左格")
			await process_frame
			check(_has_text(ui,"左格　"),"点空格可换回左格")
	var add_link:Button=ui.find_button("再装一道")
	check(add_link!=null,"还能往空格加菜")
	if add_link!=null:await _click_at(add_link,"真实展开加菜抽屉")
	await process_frame
	var cake_line:Button=ui.find_button(Cake)
	check(cake_line!=null,"加菜单列出切好的蛋糕")
	check(ui.find_button(Soup)!=null and ui.find_button("家常炒饭")!=null,"加菜单列出剩余份数的菜")
	check(ui.find_button("煎蛋")==null,"已进预览的菜不再重复上单")
	check(ui.find_button("下一页")==null,"四道以内不翻页")
	if cake_line!=null:
		var photo:Control=null
		for c in cake_line.find_children("*","Control",true,false):
			if c is Picture:photo=c
		check(photo is Picture and photo.thumbnail,"加菜行带缩略摆盘画")
	var rice_line:Button=ui.find_button("家常炒饭")
	if rice_line!=null:await _click_at(rice_line,"真实挑家常炒饭")
	await process_frame
	_dbg_page(ui,"挑家常炒饭",k)
	check(ui.find_button("一起装好 2 格")!=null,"两格一起装")
	check(ui.find_button("取下右格的家常炒饭")!=null,"可取下待装菜")
	var take_off:Button=ui.find_button("取下右格的家常炒饭")
	if take_off!=null:await _click_at(take_off,"真实取下家常炒饭")
	await process_frame
	check(ui.find_button("装好这一份")!=null,"取下后回到单格")
	var add2:Button=ui.find_button("再装一道")
	if add2!=null:await _click_at(add2,"真实再展开加菜抽屉")
	await process_frame
	var cake_line2:Button=ui.find_button(Cake)
	if cake_line2!=null:await _click_at(cake_line2,"真实挑蛋糕")
	await process_frame
	_dbg_page(ui,"挑蛋糕",k)
	check(ui.find_button("一起装好 2 格")!=null,"蛋糕进待装格")
	var right_cell:Button=ui.find_button("右格")
	if right_cell!=null:await _click_at(right_cell,"真实点击右格换位置")
	await process_frame
	check(_has_text(ui,"右格　"),"活动格切到右格")
	var pack2:Button=ui.find_button("一起装好 2 格")
	check(pack2!=null,"确认两格一起装")
	_dbg_page(ui,"两格确认",k)
	if pack2!=null:await _click_at(pack2,"真实点击一起装好")
	await process_frame
	check(k.packs.size()==3,"两批共装三格")
	check(k.packs.any(func(p):return p.who==0 and p.slot==1 and p.id==cake),"蛋糕落在左格")
	check(k.left(cake)==4 and k.entries[cake].used==0,"多格装盒份数正确且不扣成品")
	check(sim.message.contains("装好了 2 格便当"),"两格装盒写进留言")
	ui.menu._open_entry(cake)
	await process_frame
	_dbg_page(ui,"满盒前成品",k)
	await _open_via_parcels(ui,cake)
	var full:int=0
	for name in ["主格 · 已装","左格 · 已装","右格 · 已装"]:
		var cell:Button=ui.find_button(name)
		if cell!=null and cell.disabled:full+=1
	check(full==3,"满盒三格全部上锁")
	check(_has_text(ui,"三格都装好啦"),"满盒给出提示")
	check(ui.find_button("装好这一份")==null and ui.find_button("一起装好")==null,"满盒不再给装盒键")
	var see_box:Button=ui.find_button("去看饭盒")
	check(see_box!=null,"满盒可去看饭盒")
	if see_box!=null:await _click_at(see_box,"真实点击去看饭盒")
	await process_frame
	check(ui.menu.screen=="饭盒","进入饭盒页")
	check(_has_text(ui,"主格") and _has_text(ui,"左格") and _has_text(ui,"右格"),"饭盒按格位列出便当")
	var back_btn:Button=ui.find_button("放回料理台")
	check(back_btn!=null,"饭盒可放回料理台")
	if back_btn!=null:await _click_at(back_btn,"真实放回第一份")
	await process_frame
	check(k.packs.size()==2 and k.left(soup1)==1,"放回后份数还原")
	ui.menu._open_entry(soup2)
	await process_frame
	await _open_via_parcels(ui,soup2)
	var people_link:Button=ui.find_button("换一位伙伴")
	if people_link!=null:await _click_at(people_link,"真实展开换伙伴抽屉")
	await process_frame
	_away(sim,4)
	var far:Button=ui.find_button(sim.HEROES[4])
	check(far!=null,"换伙伴抽屉列出五人")
	if far!=null:await _touch_at(far,"触屏选择伙伴")
	await process_frame
	check(_has_text(ui,sim.HEROES[4]+" 的竹编盒"),"切到晚归伙伴")
	var far_pack:Button=ui.find_button("装好这一份")
	if far_pack!=null:await _click_at(far_pack,"真实尝试装给不在场的伙伴")
	await process_frame
	check(_has_text(ui,"改成留饭"),"不在身边时提示改留饭")
	check(k.packs.size()==2,"便当没有装出去")
	var box_link2:Button=ui.find_button("换饭盒或留饭")
	if box_link2!=null:await _click_at(box_link2,"真实展开换盒抽屉")
	await process_frame
	var liu2:Button=ui.find_button("留饭")
	if liu2!=null:await _click_at(liu2,"真实改选留饭")
	await process_frame
	var far_ok:Button=ui.find_button("装好这一份")
	if far_ok!=null:await _click_at(far_ok,"真实装一份留饭")
	await process_frame
	check(k.packs.size()==3 and k.packs.any(func(p):return p.who==4 and p.box=="留饭"),"留饭装给晚归伙伴")
	check(k.homecoming.waiting.size()==1 and k.homecoming.waiting[0].who==4,"留饭登记等待回家")
	_floor(sim,4,1)
	k.update(sim,.016)
	check(k.homecoming.waiting[0].found==Diary.day(sim),"晚归伙伴到家发现留饭")
	check(k.homecoming.thanks(sim,k,k.packs[2])!="","留饭带感谢语")
	sim.select(4)
	ui.menu._go("饭盒")
	await process_frame
	var eat_btn:Button=ui.find_button("吃这一份")
	check(eat_btn!=null and not eat_btn.disabled,"到家后可吃留饭")
	if eat_btn!=null:await _touch_at(eat_btn,"触屏吃留饭")
	await process_frame
	check(k.packs.size()==2 and k.entries[soup2].used==1,"留饭吃完结清")
	check(k.homecoming.cards.size()==1 and sim.dirty_dishes==1,"回礼卡与洗碗记账")
	sim.select(0)
	check(k.homecoming.tomorrow(sim).contains("明天"),"饭盒提示明晚再来看")
	_next_day(sim)
	sim.select(0)
	check(k.homecoming.visible_cards(sim).size()==1,"次日回礼可见")
	check(k.homecoming.tomorrow(sim)=="","次日饭盒不再重复提示")
	var wave:int=sim.days.wave
	check(k.homecoming.open(sim,k.homecoming.cards[0]),"拆开回礼")
	check(sim.days.wave==wave+1,"拆盒翻一页")
	check(k.homecoming.keep(sim,k.homecoming.cards[0]),"回礼可收藏")
	# 新增：换伙伴开新盒，空格换位置，两个已放附加菜切换主格，三格逐项落位。
	ui.menu._open_entry(rice)
	await process_frame
	await _open_via_parcels(ui,rice)
	check(_has_text(ui,"主格　"),"新便当主菜先落在主格")
	var box_fix:Button=ui.find_button("换饭盒或留饭")
	check(box_fix!=null,"新便当可选盒型")
	if box_fix!=null:await _click_at(box_fix,"真实展开换盒抽屉")
	await process_frame
	var zhu3:Button=ui.find_button("竹编盒")
	check(zhu3!=null,"盒型抽屉有竹编盒")
	if zhu3!=null:await _click_at(zhu3,"真实选回竹编盒")
	await process_frame
	check(_has_text(ui,"的竹编盒"),"新便当用随身竹编盒")
	var people:Button=ui.find_button("换一位伙伴")
	check(people!=null,"便当页可换伙伴")
	if people!=null:await _click_at(people,"真实展开换伙伴抽屉")
	await process_frame
	var pal:Button=ui.find_button(sim.HEROES[1])
	check(pal!=null,"换伙伴抽屉列出伙伴")
	if pal!=null:await _click_at(pal,"真实切到伙伴1")
	await process_frame
	check(_has_text(ui,sim.HEROES[1]+" 的竹编盒"),"新伙伴从空盒开始")
	check(_has_text(ui,"主格　"),"换人后主菜回主格")
	var tray2:Control=null
	for c in ui.content.find_children("*","Control",true,false):
		if c.name=="LunchBox":tray2=c
	check(tray2!=null,"新便当也有俯视饭盒")
	if tray2!=null:
		var cells2:Array=tray2.find_children("*","Button",true,false)
		check(cells2.size()==3,"新便当三格可点")
		if cells2.size()==3:
			await _click_at(cells2[2],"真实点空右格换位置")
			await process_frame
			check(_has_text(ui,"右格　"),"空格点击换位置生效")
	var addx1:Button=ui.find_button("再装一道")
	check(addx1!=null,"可加第一道附加菜")
	if addx1!=null:await _click_at(addx1,"真实展开加菜抽屉")
	await process_frame
	var cake3:Button=ui.find_button(Cake)
	check(cake3!=null,"附加菜单列出蛋糕")
	if cake3!=null:await _click_at(cake3,"真实挑蛋糕进附加格")
	await process_frame
	check(ui.find_button("取下主格的基础蛋糕胚")!=null,"点空格后附加菜先落主格")
	var addx2:Button=ui.find_button("再装一道")
	if addx2!=null:await _click_at(addx2,"真实再展开加菜抽屉")
	await process_frame
	var soup3:Button=ui.find_button(Soup)
	check(soup3!=null,"附加菜单列出蛋花汤")
	if soup3!=null:await _click_at(soup3,"真实挑蛋花汤进附加格")
	await process_frame
	_dbg_page(ui,"换人便当加两道",k)
	check(ui.find_button("取下左格的胡萝卜浓汤")!=null,"第二道附加菜落左格")
	check(ui.find_button("一起装好 3 格")!=null,"三格齐活可一起装")
	var pick_cell:Button=null
	var tray3:Control=null
	for c in ui.content.find_children("*","Control",true,false):
		if c.name=="LunchBox":tray3=c
	if tray3!=null:
		var cs:Array=tray3.find_children("*","Button",true,false)
		if cs.size()==3:pick_cell=cs[0]
	check(pick_cell!=null,"主格已放菜可点")
	if pick_cell!=null:await _click_at(pick_cell,"真实点已放菜切主格")
	await process_frame
	check(_has_text(ui,"主格　"),"点已放菜后主菜切到主格")
	check(ui.find_button("取下右格的基础蛋糕胚")!=null,"蛋糕胚换到右格")
	var tray4:Control=null
	for c in ui.content.find_children("*","Control",true,false):
		if c.name=="LunchBox":tray4=c
	var pick2:Button=null
	if tray4!=null:
		var cs2:Array=tray4.find_children("*","Button",true,false)
		if cs2.size()==3:pick2=cs2[1]
	if pick2!=null:await _click_at(pick2,"真实点左格再切主格")
	await process_frame
	check(_has_text(ui,"左格　"),"主菜可再切到左格")
	check(ui.find_button("取下主格的胡萝卜浓汤")!=null,"胡萝卜浓汤换到主格")
	check(ui.find_button("取下右格的基础蛋糕胚")!=null,"蛋糕胚停在右格")
	var commit3:Button=ui.find_button("一起装好 3 格")
	check(commit3!=null,"切换后仍可三格一起装")
	if commit3!=null:await _click_at(commit3,"真实三格一起装")
	await process_frame
	check(k.packs.any(func(p):return p.who==1 and p.slot==1 and p.id==rice),"家常炒饭按切换落在左格")
	check(k.packs.any(func(p):return p.who==1 and p.slot==0 and p.id==soup1),"胡萝卜浓汤按切换落在主格")
	check(k.packs.any(func(p):return p.who==1 and p.slot==2 and p.id==cake),"蛋糕按切换落在右格")
	check(sim.message.contains("装好了 3 格便当"),"三格装盒写进留言")
	# 新增：多盒排序。去看饭盒优先刚才那只，手动进饭盒保留原顺序。
	ui.menu._open_entry(cake)
	await process_frame
	await _open_via_parcels(ui,cake)
	_dbg_page(ui,"多盒排序入口",k)
	var folks:Button=ui.find_button("换一位伙伴")
	check(folks!=null,"重开装盒页可换伙伴")
	if folks!=null:await _click_at(folks,"真实切回刚装满的伙伴")
	await process_frame
	var mate:Button=ui.find_button(sim.HEROES[1])
	check(mate!=null,"换伙伴抽屉列出满盒伙伴")
	if mate!=null:await _click_at(mate,"真实选满盒伙伴")
	await process_frame
	check(_has_text(ui,"三格都装好啦"),"刚装满的盒子给满盒提示")
	var see2:Button=ui.find_button("去看饭盒")
	check(see2!=null,"满盒页可去看饭盒")
	if see2!=null:await _click_at(see2,"真实点去看饭盒")
	await process_frame
	var heads:Array=[]
	for l in ui.content.find_children("*","Label",true,false):
		var s:=str(l.text)
		if s.ends_with(" 的竹编盒") and (s.begins_with(sim.HEROES[0]+" ") or s.begins_with(sim.HEROES[1]+" ")):heads.append(s)
	check(heads.size()>=2 and heads[0]==sim.HEROES[1]+" 的竹编盒","去看饭盒先看到刚装好的那只")
	var note:Button=ui.find_button("手记")
	check(note!=null,"饭盒可回手记")
	if note!=null:await _scroll_to(ui,note)
	if note!=null:await _click_at(note,"真实回手记")
	await process_frame
	var back:Button=ui.find_button("饭盒")
	check(back!=null,"手记可再进饭盒")
	if back!=null:await _scroll_to(ui,back)
	if back!=null:await _click_at(back,"真实手动进饭盒")
	await process_frame
	heads.clear()
	for l in ui.content.find_children("*","Label",true,false):
		var s2:=str(l.text)
		if s2.ends_with(" 的竹编盒") and (s2.begins_with(sim.HEROES[0]+" ") or s2.begins_with(sim.HEROES[1]+" ")):heads.append(s2)
	check(heads.size()>=2 and heads[0]==sim.HEROES[0]+" 的竹编盒","手动进饭盒保留原顺序")
	# 触屏饭盒：吃自己的便当
	var ui2:Host=Host.new()
	root.add_child(ui2)
	ui2.build(sim,true)
	ui2.size=Vector2(640,550)
	ui2.menu.open_boxes(ui2)
	await process_frame
	await process_frame
	var mine:int=0
	for b in ui2.content.find_children("*","Button",true,false):
		if is_instance_valid(b) and b.text.begins_with("吃这一份"):mine+=1
	check(mine==2,"触屏饭盒列出自己的便当")
	var bite:Button=ui2.find_button("吃这一份")
	if bite!=null:await _touch_at(bite,"触屏吃便当")
	await process_frame
	check(k.packs.size()==4 and k.left(cake)==3,"触屏吃完便当盒少一份，家里还有给 Bobo 的三格，蛋糕份数另扣")
