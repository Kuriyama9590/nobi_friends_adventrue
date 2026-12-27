extends SceneTree
## 用真实生活时钟、厨房食材和日记做规则测试。拒收场景只用一只拒收的冰箱。
const Sim=preload("res://snow_street/life_state.gd")
const Garden=preload("res://snow_street/patch_garden.gd")
const Art=preload("res://snow_street/patch_garden_art.gd")
const Menu=preload("res://snow_street/patch_garden_menu.gd")
var sim:=Sim.new([])
var g:=Garden.new()
var checks:=0
var failed:=0

class Full extends "res://snow_street/pantry.gd":
	func store_harvest(_crop:String,_amount:int)->bool:return false

func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1

func restart()->void:
	var copy:=Garden.new()
	var data:=g.save()
	check(copy.restore(data) and copy.save()==data and copy.event.is_empty(),"存读只保留种植进度")
	g=copy

func orchard()->void:
	var before:=g.beds.duplicate(true)
	var legacy:={"version":1,"beds":before,"measured":true}
	check(g.restore(legacy) and g.beds==before and g.measured and g.grove==[{},{}],"旧 1 版保留四床进度和比身高")
	check(not g.plant(sim,4,"苹果") and not g.plant(sim,2,"茶叶") and not g.water(sim,6),"树和茶花不占菜床")
	check(not g.harvest(sim,Garden.TREE) and not g.harvest(sim,Garden.TEA),"未照料不结算")
	for index in [Garden.TREE,Garden.TEA]:
		check(g.water(sim,index,2) and g.event.people==[0,2] and g.watered(sim,index),"首次照料 "+Garden.site(index))
		check(not g.water(sim,index) and not g.harvest(sim,index),"不可重复照料和早收")
	restart()
	var good:=g.save()
	for damaged in [null,[],[{},{} ,{}],[g.grove[1],g.grove[0]],[g.beds[2],{}],[g.grove[0],{"crop":"茶叶"}]]:
		var bad:=good.duplicate(true)
		bad.grove=damaged
		check(not g.restore(bad) and g.save()==good,"拒绝损坏的果树或茶花记录")
	sim.month=3
	sim.date=1
	check(g.stage(sim,4)==Garden.SPROUT and g.water(sim,4) and g.stage(sim,4)==Garden.FLOWER,"闰日后新芽和开花")
	sim.date=2
	check(g.stage(sim,4)==Garden.READY and g.stage(sim,5)==Garden.FLOWER,"茶花未浇也长，苹果可采")
	var ripe:=g.save()
	var diary:=sim.days.diary.save()
	var real:=sim.bag
	sim.bag=Full.new()
	check(not g.harvest(sim,4) and g.save()==ripe and sim.days.diary.save()==diary,"收成拒收时不重置也不记账")
	sim.bag=real
	sim.year=2036
	var money:=real.money
	for i in [Garden.TREE,Garden.TEA]:
		var item:String=Garden.PERENNIALS[i-Garden.BOXES]
		check(g.stage(sim,i)==Garden.READY,"多年久别仍成熟 "+item)
		check(g.harvest(sim,i,[2]) and real.quantity(6,item)==2 and g.event.people==[0,2],"真实冰箱入库 "+item)
		restart()
		check(not g.harvest(sim,i) and g.stage(sim,i)==Garden.SEED and real.quantity(6,item)==2,"不砍树不重复领 "+item)
	sim.date+=3
	check(g.stage(sim,4)==Garden.READY and g.stage(sim,5)==Garden.READY,"无需补种，下一茬成熟")
	check(g.beds==before and real.money==money and g.measured,"果树茶花不改四床、钱包和比高")

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	run.call_deferred()

func run()->void:
	check(g.restore({}) and g.beds==[{},{},{},{}],"旧档四空箱")
	check(not g.plant(sim,0,"胡萝卜"),"圣诞午餐前不占用")
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.date=31
	check(sim.bag.cook(0,"胡萝卜浓汤") and sim.bag.eat(7,"胡萝卜浓汤") and sim.bag.kitchen_stock(0,"胡萝卜")==0,"先用完初始汤料，单独检验自产食材")
	check(not g.plant(sim,0,"胡萝卜"),"远程不能种")
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=3
		a.p=sim.position_for(3,Garden.LANDING,i)
		check(sim.nav.allows(3,a.p),"田埂可落脚 "+str(i))
	check(not g.plant(sim,4,"胡萝卜") and not g.plant(sim,-1,"胡萝卜") and not g.plant(sim,0,"南瓜"),"越界和错误品种无效")
	check(not g.water(sim,0) and not g.harvest(sim,0),"空箱无产出")
	sim.queue(4,3,sim.people[4].p,"先去泡温泉")
	var tasks:Array=sim.people[4].tasks.duplicate(true)
	var team:=sim.teams.duplicate(true)
	var money:=sim.bag.money
	for i in 4:
		check(g.plant(sim,i,Garden.CROPS[i%2]) and g.stage(sim,i)==Garden.SEED,"播种 "+str(i))
	check(not g.plant(sim,0,"草莓") and not g.harvest(sim,0),"播种不覆盖，不能提前摘")
	check(not g.water(sim,0,4) and sim.people[4].tasks==tasks,"正忙伙伴不能代浇")
	sim.clear(4)
	check(g.water(sim,0,4) and g.watered(sim,0) and g.event.people==[0,4],"约身边 Yesbi 代浇")
	check(not g.water(sim,0) and g.stage(sim,0)==Garden.SEED,"一天只浇一次")
	check(g.water(sim,1) and g.event.people==[0],"自己浇")
	sim.minutes=1439.9
	sim.update(.12,Vector2.ZERO,true)
	check(sim.year==2027 and sim.month==1 and sim.date==1 and g.stage(sim,0)==Garden.SPROUT and g.stage(sim,2)==Garden.SPROUT,"自然跨年，干湿都发芽")
	restart()
	sim.minutes=1342.
	check(g.stage(sim,0)==Garden.SPROUT and not g.watered(sim,0),"调时不加天数")
	check(g.water(sim,0) and g.stage(sim,0)==Garden.FLOWER and g.caption(sim,0)=="长叶了","两次浇水长叶")
	check(g.water(sim,1,3) and g.caption(sim,1)=="开花了","草莓开花")
	var good:=g.save()
	for bad in [0,{"crop":"草莓"},{"crop":"草莓","planted":3,"owner":0,"water":[]}]:
		var d:=good.duplicate(true)
		d.beds[2]=bad
		check(not g.restore(d) and g.save()==good,"损坏箱子整份拒绝")
	for key in ["version","beds","measured"]:
		var d:=good.duplicate(true)
		d[key]=null
		check(not g.restore(d) and g.save()==good,"字段校验 "+key)
	for key in ["owner","planted","crop","water"]:
		var d:=good.duplicate(true)
		d.beds[0][key]=null
		check(not g.restore(d) and g.save()==good,"进度校验 "+key)
	var today:=Garden.today(sim)
	for water in [[today,today],[today,today-1],[today-4],[today+4],[today,today+1,today+2]]:
		var d:=good.duplicate(true)
		d.beds[0].water=water
		check(not g.restore(d) and g.save()==good,"错误浇水序列 "+str(water))
	sim.date=2
	check(g.stage(sim,0)==Garden.READY and g.stage(sim,1)==Garden.READY and g.stage(sim,2)==Garden.FLOWER,"两次跨日成熟，未浇仍生长")
	check(not g.water(sim,0) and not g.harvest(sim,2),"成熟不浇，尚小不摘")
	check(not g.harvest(sim,0,[0]) and not g.harvest(sim,0,[4,4]) and not g.harvest(sim,0,[8]),"错误参与者不能收")
	var real:=sim.bag
	sim.bag=Full.new()
	check(not g.harvest(sim,0,[4]) and not g.measured and g.save()==good,"冰箱拒收保留作物")
	sim.bag=real
	# 固定网格和不同阶段的植株在无画面环境也要有实际顶点、有效尺寸。
	var mesh:=Art.Parts.new()
	for crop in Garden.CROPS:
		for step in range(1,5):
			var m:=mesh.crop(crop,step,false)
			check(m.get_surface_count()==1 and m.get_aabb().size.y>0. and m.get_aabb().end.y<.62 and m==mesh.crop(crop,step,false),crop+" 生长网格 "+str(step))
	check(mesh.roof(true).get_aabb().size.x>2.4 and mesh.prop("尺子").get_aabb().size.y>.75,"暖盖与比高尺")
	check(sim.bag.has_method("store_harvest"),"真实冰箱有原料入库接口")
	if sim.bag.has_method("store_harvest"):
		check(g.harvest(sim,0,[1,2,3,4]) and g.measured and sim.bag.quantity(6,"胡萝卜")==2,"全员合力，第一茬够汤")
		var funds:=sim.bag.dump()
		var diary:=sim.days.diary.save()
		check(not g.harvest(sim,0) and g.portrait(sim,false) and g.portrait(sim,true) and sim.bag.dump()==funds and sim.days.diary.save()==diary,"空箱重复点击与重赛不结算")
		restart()
		check(g.measured and not g.harvest(sim,0) and sim.bag.dump()==funds,"读档后不能重复领奖")
		check(g.harvest(sim,1) and sim.bag.quantity(6,"草莓")==3 and sim.bag.money==money,"独自摘草莓，不花钱")
		sim.year=2032
		sim.month=2
		sim.date=29
		check(g.stage(sim,2)==Garden.READY and g.stage(sim,3)==Garden.READY,"久别到闰日不枯")
		sim.people[4].zone=0
		check(g.harvest(sim,2) and g.event.people==[0] and not g.portrait(sim,false),"Yesbi 不在场也能收")
		check(g.plant(sim,2,"草莓") and g.stage(sim,2)==Garden.SEED,"收后再种")
		check(sim.bag.buy(0,"牛奶") and sim.bag.cook(0,"胡萝卜浓汤") and sim.bag.quantity(6,"胡萝卜")==2 and sim.bag.quantity(7,"胡萝卜浓汤")==1,"收成可直接用旧菜谱")
		check(sim.bag.buy(0,"牛奶") and sim.bag.cook(0,"草莓牛奶") and sim.bag.quantity(6,"草莓")==2,"草莓入厨")
		check(sim.teams==team and sim.selected==0 and sim.people.all(func(a):return a.tasks.is_empty()),"不改队伍和其他行程")
	orchard()
	print("snow_patch_garden checks=",checks," failures=",failed)
	quit(1 if failed else 0)
