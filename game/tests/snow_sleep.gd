extends SceneTree
const Sim=preload("res://snow_street/life_state.gd")
const House=Sim.Plan
const STEP:=.06
const LIMIT:=20000
const PLAZA:=[-63.55,-50.7,-34.45,-42.9]
var sim:Sim
var roads:Array=[]
var count:=0
var errors:=0
func check(ok:bool,label:String):
	count+=1
	if not ok:
		errors+=1
		print("FAIL ",label,"  ",sim.message)
func asleep(a:Dictionary)->bool:return a.zone==2 and a.busy=="睡觉"
func all_asleep()->bool:return sim.people.all(func(a):return asleep(a))
func reset()->void:
	sim=Sim.new(roads)
	sim.choose_preset(1)
func normal_run()->void:
	var teams:Array=sim.teams.duplicate(true)
	if not sim.has_method("sleep_together"):
		check(false,"待接入·缺少 Sim.sleep_together()")
		return
	sim.sleep_together()
	var started:=false
	var peak:=0.
	var held:=0.
	var woke:=false
	for n in LIMIT:
		sim.update(STEP,Vector2.ZERO,true)
		if all_asleep():
			started=true
			held+=STEP
			peak=maxf(peak,held)
		else:
			held=0.
			if started and sim.people.all(func(a):return a.busy!="睡觉"):
				woke=true
				break
	check(started,"正常·全员抵达 zone 2 并睡下")
	check(peak>=8.,"正常·同时睡下至少 8 秒")
	check(woke,"正常·自动全部起床")
	check(sim.done.get("shared_bed",false),"正常·shared_bed 为 true")
	check(not sim.done.get("folded",false),"正常·folded 为 false")
	check(sim.teams==teams,"正常·原有队伍分组不变")
	check(sim.people.all(func(a):return a.tasks.is_empty() and a.busy==""),"正常·任务清空")
func interrupt_run()->void:
	var teams:Array=sim.teams.duplicate(true)
	if not sim.has_method("sleep_together"):
		check(false,"待接入·缺少 Sim.sleep_together()")
		return
	sim.sleep_together()
	var arrived:=false
	for n in LIMIT:
		sim.update(STEP,Vector2.ZERO,true)
		if all_asleep():
			arrived=true
			break
	check(arrived,"中断·五只先全员睡下")
	if not arrived:return
	sim.clear(0)
	check(sim.people[0].busy!="睡觉","中断·已清掉一名睡着成员")
	var freed:=false
	for n in LIMIT:
		sim.update(STEP,Vector2.ZERO,true)
		if sim.people.slice(1).all(func(a):return a.busy!="睡觉" and a.tasks.is_empty()):
			freed=true
			break
	check(freed,"中断·其余成员自动结束不永久卡住")
	check(sim.teams==teams,"中断·原有队伍分组不变")
func _initialize()->void:
	var district=load("res://snow_street/district.scn").instantiate()
	roads=district.get_meta("paths").duplicate(true)
	district.free()
	var covered:=roads.any(func(r):return r[0]<=PLAZA[0] and r[1]<=PLAZA[1] and r[2]>=PLAZA[2] and r[3]>=PLAZA[3])
	if not covered:roads.append(PLAZA)
	reset()
	normal_run()
	reset()
	interrupt_run()
	print("Sleep checks ",count," errors ",errors)
	quit(1 if errors else 0)
