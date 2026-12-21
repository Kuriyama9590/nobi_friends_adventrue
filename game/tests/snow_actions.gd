extends SceneTree
## 从生活试玩原始出生点安排任务。用正式寻路、任务和关节，测试存档隔离。
const Cycle=preload("res://snow_street/cycle.gd")
const FILE="user://snow_motion_test.cfg"
var app
var s
var art
var bad:=0
var checks:=0

func check(ok:bool,key:String):
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",key," ",s.message)

func step():
	s.update(.05,Vector2.ZERO,Cycle._street_cycle(2.95+s.time).walk)

func finish():
	for frame in 5000:
		step()
		if s.people.all(func(p):return p.tasks.is_empty()):return
	check(false,"行程超时")

func bath(outside:bool):
	s.choose_preset(0)
	s.teams=[[0,1,2,3,4]]
	app.ui.bath(outside)
	var n:=5 if outside else 2
	var all_in:=0
	var max_swim:=0.
	var water:=0.
	var reached:={}
	var closest_wall:=-INF
	var fruit_gap:=INF
	var lowest:=INF
	var y_peak:=-10.
	for frame in 4200:
		step()
		var busy:=0
		for i in n:
			var a:Dictionary=s.people[i]
			if a.busy.begins_with("泡澡"):
				busy+=1
				reached[i]=true
				art.animate(i,s.at(i))
				var p:Vector3=art.models[i].position
				y_peak=maxf(y_peak,p.y)
				if outside and absf(p.x-13.965)<.45 and p.z< -2.99:lowest=minf(lowest,p.y)
				water=maxf(water,art.wake[i].z)
				if not i and a.remaining>4. and a.remaining<9.:max_swim=maxf(max_swim,p.x)
		if outside and s.actor().busy.begins_with("泡澡"):
			app._update_view()
			closest_wall=maxf(closest_wall,app.camera.position.z)
			for j in 6:
				var q:Vector2=app.citrus.points[j]+app.citrus.CENTER
				for i in n:
					var body:Vector3=art.models[i].position
					if body.y>.49 or not art.models[i].visible:continue
					var gap:float=(Vector2(body.x,body.z)-q).length()-.105-(.65 if i==2 else .58)*art.RATIO[i]
					fruit_gap=minf(fruit_gap,gap)
		if busy==n:
			all_in+=1
			if all_in==91:
				var pos:Vector3=art.models[1].position
				check(s.save_at(FILE) and s.read_at(FILE),"泡澡中保存读回")
				art.animate(1,s.at(1))
				check(art.models[1].position.distance_to(pos)<.001,"读回姿势")
				s.pace=0.
				step()
				s.pace=1.
				art.animate(1,s.at(1))
				check(art.models[1].position.distance_to(pos)<.001,"暂停位置")
				s.clear(0)
				art.animate(1,s.at(1))
				check(art.models[1].position.distance_to(pos)<.001,"伙伴取消不换位")
				check(s.read_at(FILE),"恢复同行")
		if s.people.all(func(p):return p.tasks.is_empty()):break
	print("bath ",outside," members ",reached," together ",all_in*.05," crest ",y_peak," travel ",max_swim)
	check(reached.size()==n and all_in>=91,"同行下水")
	check(y_peak>(.7 if outside else 5.2) and water>.81,"越沿和水花")
	if outside:
		check(max_swim>18.6,"游过池心")
		print("Hedge clearance y ",lowest)
		check(lowest>.91 and is_finite(lowest),"跨过积雪")
		print("Swimmer to citrus surface gap ",fruit_gap)
		check(is_finite(fruit_gap) and fruit_gap>=.034 and fruit_gap<.5,"实际入池时橘子与角色外轮廓留有间距")
		check(closest_wall<=-1.039,"默认镜头进出温泉不进屋檐")
	check(s.people.all(func(p):return p.tasks.is_empty()),"泡澡结束")
	app._update_view()
	check(art.drops.all(func(node):return not node.visible),"收起水花")

func kitchen():
	s.choose_preset(0)
	for i in 5:
		s.select(i)
		if i:
			for ingredient in ["胡萝卜","胡萝卜","牛奶"]:s.bag.buy(i,ingredient)
		s.visit("厨房",true,"烹饪","胡萝卜浓汤",5.,true)
		var samples:=0
		var radius:=0.
		var low:=10.
		var high:=0.
		var error:=0.
		for frame in 4000:
			step()
			var a:Dictionary=s.actor()
			if a.tasks.is_empty():break
			if a.remaining>1. and a.remaining<4.:
				art.animate(i,s.at(i))
				var grip:Vector3=art.models[i].parts.left_hand.global_position
				var tip:Vector3=art.supper.spoon_tip
				error=maxf(error,grip.distance_to(art.supper.ladle.global_position))
				radius=maxf(radius,Vector2(tip.x-14.,tip.z-4.93).length())
				low=minf(low,tip.y)
				high=maxf(high,tip.y)
				samples+=1
		print("chef ",i," samples ",samples," grip ",error," radius ",radius," height ",low," / ",high)
		check(samples>=59 and error<.001,"勺柄握点")
		check(radius<.221 and low<1.99 and high>2.06,"舀汤轨迹")
		check(s.bag.items(7).get("胡萝卜浓汤")==1,"成品只上一份")
		s.visit("餐桌",true,"吃饭","胡萝卜浓汤",5.6,true)
		var seen:=false
		for frame in 2400:
			step()
			if s.actor().tasks.is_empty():break
			if s.actor().remaining>1. and s.actor().remaining<4.:
				art.animate(i,s.at(i))
				seen=art.supper.bowls[i].visible
		app._update_view()
		check(seen and not art.supper.bowls[i].visible and s.bag.items(7).is_empty(),"捧碗归位")
	s.select(0)

func extras():
	s.choose_preset(0)
	s.select(0)
	s.visit("厨房",true,"烹饪","胡萝卜浓汤",5.,true)
	for j in 4000:
		step()
		if s.actor().remaining>0. and s.actor().remaining<3.:break
	app._update_view()
	check(art.supper.cooker.visible,"中途在搅汤")
	s.clear(0)
	app._update_view()
	check(not art.supper.cooker.visible and s.bag.items(6).get("牛奶")==1 and s.bag.items(7).is_empty(),"取消撤锅保留材料")
	for i in 3:
		var a:Dictionary=s.people[i]
		a.zone=2
		a.p=Vector2(17.05+i*.61,4.6)
		s.queue(i,2,a.p,"泡澡 · 浴室","泡澡","浴室",14.)
	step()
	check(s.people[2].bath_wait,"第三只排队")
	for i in 2:s.people[i].tasks.front().erase("seat")
	check(s.save_at(FILE) and s.read_at(FILE),"旧任务不含座号")
	check(s.people[0].tasks.front().seat!=s.people[1].tasks.front().seat,"补齐不同座号")
	s.clear(0)
	step()
	check(s.people[2].busy.begins_with("泡澡") and s.people[2].tasks.front().seat==0,"先走留空位")
	finish()
	for i in 5:
		s.people[i].zone=1
		s.people[i].p=s.PARTY[i]
	s.days.shared="热可可"
	s.story=7.
	app._update_view()
	check(art.supper.cups.all(func(n):return n.visible),"五只捧杯")
	s.story=0.
	s.days.shared=""
	app._update_view()
	check(art.supper.cups.all(func(n):return not n.visible),"结束放杯")

func bridge():
	app._update_view()
	check(not art.bridge.visible,"挂灯前")
	for j in 2:
		var job:Dictionary=s.days.ledger.offers()[2]
		check(s.days.accept(s,job.token),"接桥头前置与挂灯")
		finish()
	s.minutes=1200.
	app._update_view()
	check(s.done.get("bridge_lights",false) and art.bridge.visible and art.bridge.lit,"桥灯夜景")
	check(s.save_at(FILE) and s.read_at(FILE),"桥灯读回")
	s.minutes=600.
	app._update_view()
	check(art.bridge.visible and not art.bridge.lit and art.bridge.loops.size()==9,"白天灯罩")
	s.visit("客厅")
	finish()
	app._update_view()
	check(not art.bridge.visible,"室内隔离")
	for j in 3:
		check(s.days.accept(s,s.days.ledger.offers()[2].token),"再访轮换")
		finish()
	app._update_view()
	check(art.bridge.visible and art.bridge.loops.size()==9 and art.bridge.get_child_count()==3,"重挂不重复")

func _initialize():run.call_deferred()
func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	s=app.sim
	art=app.art
	bath(true)
	bath(false)
	kitchen()
	bridge()
	s=app.Sim.new(app.district.get_meta("paths"))
	app.sim=s
	art.sim=s
	app.ui.sim=s
	extras()
	print("Snow actions ",checks," checks, ",bad," failures")
	quit(1 if bad else 0)
