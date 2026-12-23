extends SceneTree
const Sim=preload("res://snow_street/life_state.gd")
const House=Sim.Plan
var sim:Sim
var count:=0
var errors:=0
func check(ok:bool,label:String):
	count+=1
	if not ok:
		errors+=1
		print("FAIL ",label,"  ",sim.message)
func run_jobs():
	for n in 3000:
		sim.update(.1,Vector2.ZERO,n%240<70)
		if sim.people.all(func(a):return a.tasks.is_empty()):return
	check(false,"队列超时")
const PLAZA:=[-63.55,-50.7,-34.45,-42.9]
func _initialize():
	var district=load("res://snow_street/district.scn").instantiate()
	var roads:Array=district.get_meta("paths").duplicate(true)
	district.free()
	var covered:=roads.any(func(r):return r[0]<=PLAZA[0] and r[1]<=PLAZA[1] and r[2]>=PLAZA[2] and r[3]>=PLAZA[3])
	if not covered:roads.append(PLAZA)
	sim=Sim.new(roads)
	for place in House.PLACES:
		var goal:Array=House.PLACES[place]
		var z:int=goal[0]
		var p:=Vector2(goal[1],goal[2])
		var edge:int=House.door_edge(House.LINKS[z][0],z)
		var source:Vector2=House.door(edge,z)
		var path:=sim.nav.solve(z,source,p)
		check(not path.is_empty(),place+"通行")
		for step in path:
			check(sim.nav.clear(z,source,step),place+"走线")
			source=step
	sim.choose_preset(1)
	sim.visit("便利店",false,"购物","牛奶",1.)
	sim.select(2)
	sim.visit("浴室",false,"泡澡","",1.)
	sim.visit("后院",true)
	sim.select(4)
	sim.visit("厨房",false,"烹饪","胡萝卜浓汤",1.)
	run_jobs()
	for i in 5:check(sim.people[i].zone==[0,0,3,3,1][i],"独立活动 "+str(i))
	check(sim.bag.items(0).has("牛奶"),"购买")
	check(sim.bag.items(7).has("胡萝卜浓汤"),"做饭")
	sim.gather()
	run_jobs()
	for i in 5:check(sim.nearby(i,4),"集合 "+str(i))
	sim.visit("卧室")
	for n in 10:sim.update(.09,Vector2.ZERO,true)
	var path:="user://snow_life_test.cfg"
	check(sim.save_at(path),"保存")
	var folder:="user://snow_life_empty_%d/"%Time.get_ticks_usec()
	check(DirAccess.make_dir_absolute(folder)==OK,"建立临时目录")
	check(not sim.save_at(folder) and not FileAccess.file_exists(folder+".part"),"缺少文件名时不创建临时档")
	check(DirAccess.remove_absolute(folder)==OK,"收起空的临时目录")
	sim.cancel()
	check(sim.read_at(path) and sim.actor().tasks.size()>0,"读档恢复")
	run_jobs()
	for i in 5:check(sim.people[i].zone==2,"上楼"+str(i))
	print("Life checks ",count," errors ",errors)
	quit(1 if errors else 0)
