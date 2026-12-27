extends SceneTree
## 只使用验收存档。实测导航、五种身高的口鼻、泼水、跟随与退回草地。
const Life=preload("res://snow_street/life.tscn")
const Park=preload("res://snow_street/river_park.gd")
const Swim=preload("res://snow_street/river_swim.gd")
const Rig=preload("res://nobi_study/rig_adapter.gd")
const FILE:="user://swim.cfg"
var game
var sim
var count:=0
var errors:=0
var lowest:=[INF,INF,INF,INF,INF]
var farthest:=0.

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "/builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,what:String)->void:
	count+=1
	if ok:return
	if errors<12:print("FAIL ",what)
	errors+=1

func step(dir:=Vector2.ZERO)->void:
	sim.update(.05,dir,true)
	for i in 5:
		var a:Dictionary=sim.people[i]
		check(sim.nav.allows(a.zone,a.p),"通行 "+str(i)+" "+str(a.p))
		if a.zone==0 and a.p.x>75. and a.p.y>7. and a.p.y<17.:
			var dist:float=a.p.x-Park.shore_x(a.p.y)
			farthest=maxf(farthest,dist)
			check(dist<=Park.wade_width(a.p.y)+.0001,"浅湾以外 "+str(a.p))
			check(Park.depth(a.p)<=Park.MAX_DEPTH+.0001,"不得深入河心")
			if Swim.wet(a):check(sim.at(i).y>=Park.height_at(a.p)-.0001,"脚心不沉入河床")

func arrive(who:int)->bool:
	for n in 1700:
		step()
		if sim.people[who].tasks.is_empty():return true
	return false

func mouth(i:int)->float:
	var model=game.art.models[i]
	var point:Vector3=model.root_joint.to_global(Rig.MOUTH_FRUIT) if i==4 else model.parts.head.to_global(Rig.MOUTH_LOCAL)
	return point.y-Park.WATER_Y

func inspect(i:int)->void:
	for k in 38:
		var a:Dictionary=sim.people[i]
		a.moving=k<19
		sim.time+=.045
		a.stride+=.046 if a.moving else 0.
		game.art.animate(i,sim.at(i))
		lowest[i]=minf(lowest[i],mouth(i))
		check(mouth(i)>.067,sim.HEROES[i]+" 口鼻过低 "+str(mouth(i)))
		check(not game.art.shadows[i].visible and not game.art.bags[i].visible,"入水后收好随身物")
		check(not game.art.ring.visible,"水面用水纹代替脚下选中环")

func pick_checks()->void:
	for dest in [Vector2(64.44,12.),Vector2(65.25,-41.),Vector2(56.,-26.75),Vector2(77.,12.6),Vector2(81.4,14.2)]:
		var finish:=Vector3(dest.x,Swim.surface(dest),dest.y)
		for offset in [Vector3(1.9,4.3,3.),Vector3(-3.8,3.8,.4),Vector3(.2,2.6,-4.)]:
			var eye:Vector3=finish+offset
			var ray:Vector3=(finish-eye).normalized()
			var flat:Vector3=eye-ray*eye.y/ray.y
			var hit:=Swim.pick(eye,ray,flat)
			check(hit.distance_to(finish)<.025,"点地 "+str(dest)+" "+str(hit))
	var a:Dictionary=sim.actor()
	game.last_zone=-1
	game._update_view()
	var origin:=Vector3(a.p.x,Park.WATER_Y,a.p.y)
	game.camera.position=origin+Vector3(0.,5.,3.)
	game.camera.look_at(origin)
	game.gesture_pos=Vector2.INF
	var target:=Vector3(81.4,Park.WATER_Y,13.25)
	check(game.direct(game.camera.unproject_position(target),false,true),"相机真实点地")
	check(arrive(sim.selected) and a.p.distance_to(Vector2(target.x,target.z))<.14,"游到点选水面")
	var deep:=Vector3(Park.shore_x(13.25)+3.25,Park.WATER_Y,13.25)
	check(not game.direct(game.camera.unproject_position(deep),false,true) and a.tasks.is_empty(),"点深水不追加移动")
	var old:=Vector3(14.,0.,20.)
	check(Swim.pick(old+Vector3.UP*3.,Vector3.DOWN,old)==old,"旧街点地不变")

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim=game.sim
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=795.
	game.tale.complete()
	sim.choose_preset(0)
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.auto=false
		a.zone=0
		a.p=Vector2(73.,8.+i*1.6)
	for i in 5:
		sim.select(i)
		var a:Dictionary=sim.actor()
		var z:=12.1+.78*i
		a.p=Vector2(76.2,z)
		var before:float=sim.time
		for n in 87:step(Vector2.RIGHT*4.)
		check(sim.time>before and Swim.wet(a) and Park.depth(a.p)>.31,sim.HEROES[i]+" 从岸游到浅水尽头")
		inspect(i)
		check(sim.save_at(FILE),"浅水存盘")
		var old_pos:Vector2=a.p
		var memory:Dictionary=sim.days.diary.save()
		check(sim.read_at(FILE) and sim.actor().p.distance_to(old_pos)<.0001 and memory==sim.days.diary.save(),"浅水再开不产生新事件")
		game.interact()
		check(is_equal_approx(sim.swim.splashed[i],sim.time),"互动键触发泼水")
		for k in 10:step()
		game.art.animate(i,sim.at(i))
		check(game.art.drops[i].visible,"手捧的水花落向前方")
		check(mouth(i)>.067,"泼水时嘴在水面以上")
		if i==4:pick_checks()
		for n in 68:step(Vector2.LEFT*3.8)
		check(not Swim.wet(sim.actor()) and sim.actor().p.x<75.,"自行上岸")
		sim.actor().p=Vector2(71.8,7.5+i*1.85)
	sim.select(0)
	sim.teams=[[0,1,2,3,4]]
	sim.visit("浅水湾")
	for n in 700:
		step()
		if sim.people.all(func(a):return a.tasks.is_empty()):break
	check(sim.people.all(func(a):return a.tasks.is_empty()),"五只成队进湾")
	check(Swim.wet(sim.actor()),"领队真的下水")
	for n in 30:step(Vector2.RIGHT*5.35)
	for n in 90:step()
	check(sim.people.filter(func(a):return Swim.wet(a)).size()>=2,"跟随进入安全浅水")
	game.interact()
	check(sim.swim.splashed.filter(func(t):return t>=sim.time).size()>=2,"水里的伙伴会泼回来")
	sim.visit("雪灯桥")
	for n in 1500:
		step()
		if sim.people.all(func(a):return a.tasks.is_empty()):break
	check(sim.people.all(func(a):return a.tasks.is_empty() and not Swim.wet(a) and a.p.y>21.5),"五只沿斜坡回到桥上")
	check(farthest>2.85 and farthest<=3.0001,"最大入水距离")
	print("mouths ",lowest," max_distance ",farthest)
	print("RIVER_SWIM ",count," checks ",errors," failures")
	game.free()
	quit(1 if errors else 0)
