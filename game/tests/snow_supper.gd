extends SceneTree
## 正常开局，真实路线与街灯，分别跑一个人和三人分工。无菜单停顿，不代表手动通关时长。
const Sim=preload("res://snow_street/life_state.gd")
const Cycle=preload("res://snow_street/cycle.gd")
const SLOT="user://snow_supper_test.cfg"
const CASES={
	"栗色小熊":["胡萝卜浓汤","苹果"],"赤狐":["热可可","牛奶"],
	"三花猫":["草莓牛奶","鸡蛋"],"大熊猫":["姜饼","茶叶"],
	"垂耳犬":["胡萝卜浓汤","面粉"],"花栗鼠":["姜饼","草莓"]
}
var sim:Sim
var roads:Array
var bad:=0
var count:=0

func check(v:bool,what:String):
	count+=1
	if not v:
		bad+=1
		print("FAIL ",what," ",sim.message)

func step():
	sim.update(.05,Vector2.ZERO,Cycle._street_cycle(2.95+sim.time).walk)

func finish():
	for n in 7200:
		if sim.people.all(func(a):return a.tasks.is_empty()):return
		step()
	check(false,"超时")

func earnings(parallel:bool):
	sim=Sim.new(roads)
	sim.choose_preset(0)
	var target:=0
	for price in Sim.Days.Ledger.PRICES.values():target+=price
	check(sim.bag.money==150 and target==224,"初始余额和总价")
	var expected:=150
	for round_id in 3:
		for row in 3:
			sim.select(row if parallel else 0)
			var job:Dictionary=sim.days.ledger.offers()[row]
			check(sim.days.accept(sim,job.token),"接委托")
			expected+=job.pay-Sim.Pantry.PRICES.get(job.item,0)
			if not parallel:finish()
		finish()
		print("parallel=",parallel," jobs=",sim.days.ledger.total," seconds=",snappedf(sim.time,.01)," money=",sim.bag.money)
		check(sim.bag.money==expected and sim.days.ledger.total==3*(round_id+1),"九项委托净额")
	check(sim.days.ledger.history.size()==6 and expected>=target,"认识六位街坊并攒够零钱")
	var slot:=sim.save_at(SLOT)
	check(slot,"存入进度")
	for k in Sim.Days.Ledger.PRICES:check(sim.days.buy(sim,k),"买入"+k)
	check(sim.bag.money==expected-target,"买齐余额")

func reset():
	sim=Sim.new(roads)
	check(sim.read_at(SLOT),"读取九单后进度")

func host(who:String):
	var dish:String=CASES[who][0]
	var gift:String=CASES[who][1]
	var d:=sim.days
	check(d.invite(who),"邀请"+who)
	var before:=sim.bag.money
	var p:=d.supper_plan(sim)
	check(p.dish==dish,"喜好"+who)
	check(d.prepare_guest(sim),"准备"+dish)
	check(not d.prepare_guest(sim) and sim.bag.money==before,"防重复备餐，不提前扣款")
	finish()
	check(sim.bag.money==before-p.cost and d.party_food(sim)==dish,"正确采购与上桌")
	check(not d.prepare_guest(sim),"不重复做已上桌的菜")
	var held:int=sim.bag.items(5).get(gift,0)
	var dishes:=sim.dirty_dishes
	d.reunion(sim)
	check(d.shared==dish and sim.dirty_dishes==dishes+1 and not sim.bag.items(7).has(dish),"只吃一份")
	check(d.treats.get(who)==1 and sim.bag.items(5).get(gift)==held+1 and gift in d.last_moment,"回礼"+gift)
	var state:=d.save()
	var saved:=Sim.Days.new()
	check(saved.restore(state) and saved.treats==d.treats,"招待记录")
	state.treats[who]=99
	check(not Sim.Days.new().restore(state),"坏记录")
	print(who," ",dish," → ",gift," ¥",p.cost)

func _initialize():
	var district=load("res://snow_street/district.scn").instantiate()
	roads=district.get_meta("paths")
	district.free()
	earnings(false)
	earnings(true)
	reset()
	for who in CASES:host(who)
	var balance:=sim.bag.dump()
	sim.days.reunion(sim)
	check(sim.days.shared=="" and balance==sim.bag.dump(),"空手再聚不重复领奖")
	reset()
	var d:=sim.days
	var old:=d.save()
	old.erase("treats")
	check(Sim.Days.new().restore(old),"兼容旧档")
	d.invite("大熊猫")
	check(d.supper_plan(sim).cost==11,"冰箱有牛奶，少买一份")
	check(sim.bag.transfer(6,1,"牛奶") and d.supper_plan(sim).cost==15,"伙伴私人物品不可代取")
	sim.bag.money=14
	check(not d.prepare_guest(sim) and sim.actor().tasks.is_empty(),"预算不足不排半单")
	sim.bag.money=15
	check(d.prepare_guest(sim),"刚好够姜饼")
	sim.relocate(4,-1)
	check(sim.actor().tasks.back().kind=="烹饪","不能先做后买")
	for n in 4000:
		step()
		if sim.bag.money<15:break
	sim.relocate(0,0)
	check(sim.actor().tasks.is_empty() and sim.bag.money==11 and sim.bag.items(sim.selected).get("面粉")==1,"撤单保留已购")
	d.invite("赤狐")
	check(sim.bag.transfer(1,6,"牛奶"),"放回冰箱")
	sim.bag.cook(0,"胡萝卜浓汤")
	check(d.prepare_guest(sim),"汤不妨碍准备可可")
	finish()
	d.reunion(sim)
	check(d.shared=="热可可" and sim.bag.items(7).get("胡萝卜浓汤")==1,"客人优先，汤留给大家")
	d.invite("三花猫")
	d.reunion(sim)
	check(d.shared=="胡萝卜浓汤" and not d.treats.has("三花猫"),"其他热食也能招待")
	d.invite("三花猫")
	d.reunion(sim)
	check(d.visiting=="三花猫" and d.shared=="" and not d.treats.has("三花猫"),"空手招待")
	reset()
	d=sim.days
	d.invite("三花猫")
	for i in 23:sim.visit("厨房",true,"","",0.,true)
	check(not d.prepare_guest(sim) and sim.actor().tasks.size()==23,"队列空间不足，不排半单")
	sim.cancel()
	check(d.prepare_guest(sim),"重新备餐")
	sim.bag.money=0
	finish()
	check(sim.actor().tasks.is_empty() and sim.bag.items(7).is_empty() and sim.bag.items(6).get("牛奶")==1,"结账时没钱，保留材料")
	d.invite("栗色小熊")
	check(d.prepare_guest(sim),"零余额用家中原料")
	finish()
	d.reunion(sim)
	check(d.treats.get("栗色小熊")==1 and sim.bag.money==0,"原料齐备不扣款")
	print("Supper ",count," checks, ",bad," failures")
	quit(1 if bad else 0)
