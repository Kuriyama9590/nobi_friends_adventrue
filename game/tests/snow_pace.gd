extends SceneTree
## 旧委托路线的敏感性检查。停留时间为假设，菜单打开时仍走时；不作为实玩样本或调价依据。
const Sim=preload("res://snow_street/life_state.gd")
const Cycle=preload("res://snow_street/cycle.gd")
var roads:Array
var sim:Sim
var errors:=0

func check(ok:bool,what:String)->void:
	if not ok:
		errors+=1
		push_error(what+" "+sim.message)

func step()->void:
	sim.update(.05,Vector2.ZERO,Cycle._street_cycle(2.95+sim.time).walk)

func linger(seconds:int)->void:
	for k in seconds*20:step()

func arrive()->void:
	for tick in 7200:
		if sim.people.all(func(a):return a.tasks.is_empty()):return
		step()
	check(false,"行程超时")

func measure(parallel:bool,read:int,browse:int,choose:int)->void:
	sim=Sim.new(roads)
	sim.choose_preset(0)
	for round_id in 3:
		for row in 3:
			sim.select(row if parallel else 0)
			var job:Dictionary=sim.days.ledger.offers()[row]
			linger(read)
			check(sim.days.accept(sim,job.token),"接单 "+job.label)
			if not parallel:arrive()
		arrive()
		check(sim.days.ledger.total==3*(round_id+1),"未完成一轮")
		linger(browse)
	check(sim.bag.money==231,"九项委托净额")
	var work_time:=sim.time
	sim.select(0)
	check(sim.days.invite("赤狐"),"邀请赤狐")
	check(sim.days.prepare_guest(sim),"热可可")
	arrive()
	check(sim.days.party_food(sim)=="热可可","已上桌")
	var cook_time:=sim.time-work_time
	var budget:=sim.bag.money
	for key in Sim.Days.Ledger.PRICES:
		linger(choose)
		check(sim.days.buy(sim,key),"购入 "+key)
	check(sim.bag.money==budget-224,"买齐余额")
	print("crew=",3 if parallel else 1," pauses=",Vector3i(read,browse,choose)," jobs=",snappedf(work_time,.01),
		" cocoa=",snappedf(cook_time,.01)," cost=",231-budget," total=",snappedf(sim.time,.01),
		" cash=",sim.bag.money," date=",sim.date," ",sim.clock_text())

func _initialize()->void:
	var street=load("res://snow_street/district.scn").instantiate()
	roads=street.get_meta("paths")
	street.free()
	for parallel in [false,true]:
		for pauses in [[0,0,0],[5,12,4],[12,25,8]]:
			measure(parallel,pauses[0],pauses[1],pauses[2])
	print("Snow pace 6 cases, errors ",errors)
	quit(int(errors!=0))
