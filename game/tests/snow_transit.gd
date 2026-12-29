extends SceneTree
## 旧地点迁移回归：旧门与旧停靠点保留、三条旧委托和旧外景名迁到新地点、arcade 字段可选。
## 只写自己的测试存档 user://winter_transit_test.cfg，不读写玩家进度，不开窗口或音频。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --quit-after 600 --path game --script res://tests/snow_transit.gd
const Sim=preload("res://snow_street/life_state.gd")
const House=Sim.Plan
const SLOT="user://winter_transit_test.cfg"
var sim:Sim
var roads:Array
var count:=0
var errors:=0

func check(ok:bool,label:String)->void:
	count+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label,"  ",sim.message)

func _initialize()->void:run.call_deferred()

func xy(name:String)->Vector2:
	var loc:Array=House.PLACES[name]
	return Vector2(loc[1],loc[2])

func task(zone:int,goal:Vector2,kind:String,item:String,label:String)->Dictionary:
	return {"z":zone,"goal":goal,"kind":kind,"item":item,"label":label,"duration":0.0}

func run()->void:
	var district=load("res://snow_street/district.scn").instantiate()
	roads=district.get_meta("paths").duplicate(true)
	district.free()
	sim=Sim.new(roads)
	check(House.DOORS[0][0].is_equal_approx(Vector2(14,15.65)) and House.DOORS[2][1].is_equal_approx(Vector2(17,8.85)) and House.DOORS[3][0].is_equal_approx(Vector2(6,-1.5)),"旧门原样保留")
	check(xy("街角歇脚处").is_equal_approx(Vector2(-24.5,-37)) and xy("静雪花园").is_equal_approx(Vector2(46.5,-37)),"旧停靠点保留")
	sim.choose_preset(0)
	sim.people[0].zone=0
	sim.people[0].p=Vector2(10,23)
	sim.people[0].tasks=[
		task(0,Vector2(-24.5,-37),"街坊委托","slot2:0","帮大熊猫把信分进邮筒"),
		task(0,Vector2(46.5,-37),"街坊委托","slot0:1","帮三花猫把绘本摆回书架"),
		task(0,Vector2(-24.5,-37),"街坊委托","slot1:2","给大熊猫送茶叶"),
		task(0,Vector2(-24.5,-37),"街坊委托","slot9:9","帮大熊猫把信分进邮筒"),
		task(0,Vector2(46.5,-37),"","","绘本馆"),
	]
	check(sim.save_at(SLOT),"旧行程存档")
	var read:=Sim.new(roads)
	check(read.read_at(SLOT),"旧行程读档")
	var t:Array=read.people[0].tasks
	check(t.size()==5,"旧任务数不变")
	check(int(t[0].z)==4 and t[0].goal.is_equal_approx(xy("兑换台")) and t[0].label=="帮大熊猫整理兑换台的奖券","分信→兑换台")
	check(int(t[1].z)==0 and t[1].goal.is_equal_approx(xy("静雪花园")) and t[1].label=="帮三花猫摆好静雪花园的陈列品","还书→静雪花园")
	check(int(t[2].z)==0 and t[2].goal.is_equal_approx(xy("街角歇脚处")) and t[2].label=="给大熊猫送茶叶到街角歇脚处","送茶叶→街角歇脚处")
	check(t[3].label=="帮大熊猫整理兑换台的奖券","失效 token 用旧名兜底")
	check(t[4].label=="静雪花园" and t[4].goal.is_equal_approx(xy("静雪花园")),"旧外景名迁到新地块")
	read.select(0)
	var done:=false
	for n in 5000:
		read.update(.1,Vector2.ZERO,true)
		if read.people[0].tasks.size()<5:
			done=true
			break
	check(done and read.people[0].zone==4,"迁移后的兑换台委托走进电玩城一层")
	# 旧版（version 1）存档同样迁移委托。
	var cfg:=ConfigFile.new()
	cfg.load(SLOT)
	cfg.set_value("life","version",1)
	for k in ["days","year","month"]:cfg.erase_section_key("life",k)
	var legacy_bag:Dictionary=cfg.get_value("life","bag")
	legacy_bag.version=1
	cfg.set_value("life","bag",legacy_bag)
	cfg.save(SLOT)
	var legacy:=Sim.new(roads)
	check(legacy.read_at(SLOT) and legacy.people[0].tasks[0].label=="帮大熊猫整理兑换台的奖券","旧版存档同样迁移")
	# arcade 字段可选：带字段可还原，缺字段的旧档读成空字典。
	var a:=Sim.new(roads)
	a.arcade={"floor":5,"mix":[1,2]}
	a.people[3].zone=5
	a.people[3].p=xy("二楼电梯")
	check(a.save_at(SLOT),"带 arcade 存档")
	var b:=Sim.new(roads)
	check(b.read_at(SLOT),"带 arcade 读档")
	check(int(b.arcade.get("floor",-1))==5 and b.arcade.get("mix",[])==[1,2] and b.people[3].zone==5,"arcade 与二层站位还原")
	cfg.load(SLOT)
	cfg.erase_section_key("life","arcade")
	cfg.save(SLOT)
	var c:=Sim.new(roads)
	check(c.read_at(SLOT) and c.arcade=={},"旧档缺 arcade 仍可读")
	print("snow_transit ",count," checks, ",errors," failures")
	quit(1 if errors else 0)
