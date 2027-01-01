extends "res://tests/snow_autonomous_daily_05.gd"
## 原用例保留泄漏时的读档分支。这里显式构造旧档，并在新档上先验磁盘，再验读回。
const Store = preload("res://snow_street/save_store.gd")
const LEGACY := "user://autonomous_legacy.cfg"

func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	if not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base):
		quit(2)
		return
	super._initialize()

func read_back(path: String, expected: Array) -> void:
	var cfg := ConfigFile.new()
	if not check(cfg.load(path) == OK,"实际档案可打开"): return
	var saved: Array = cfg.get_value("life","people",[])
	if not check(saved.size() == 5,"写盘人数"): return
	var restored := Sim.new(app.district.get_meta("paths"))
	if not check(restored.read_at(path),"未经自主层清理即可正式读回"): return
	check(restored.teams == sim.teams and restored.selected == sim.selected,"队伍与领队")
	for i in 5:
		check(saved[i].tasks == expected[i] and restored.people[i].tasks == expected[i],"任务顺序和字段 "+str(i))
		check(restored.people[i].zone == sim.people[i].zone and restored.people[i].p.distance_to(sim.people[i].p)<.001,"原位 "+str(i))
		if expected[i].is_empty():
			check(saved[i].path.is_empty() and not saved[i].moving and saved[i].remaining == 0. and saved[i].busy == "" and not saved[i].waiting and saved[i].stair < 0.,"空队列无残余 "+str(i))

func route_saves(kind: String) -> void:
	reset_scene()
	if not check(trigger_kind(kind,2 if kind=="hide_seek" else 0),kind+" 真实触发"): return
	for phase in ["approach","live","return"]:
		if kind=="banban_pad" and phase=="return": break
		if not check(drive_until(func(): return daily.route_phase==phase,700),kind+" "+phase): return
		play_frame()
		var before: Array = sim.people.duplicate(true)
		check(total_own_tasks()>0,kind+" 有内部任务 "+phase)
		check(sim.save_at(SLOT,0,false,null,0,Callable(app.autosave,"prepare_save")),"手动写盘 "+phase)
		read_back(SLOT,[[],[],[],[],[]])
		check(before == sim.people and daily.active() and daily.route_phase == phase,kind+" 保存不中断 "+phase)
		sample(kind+" "+phase+" own="+str(total_own_tasks()))

func nap_save() -> void:
	reset_scene()
	daily.nap_cooldown=0.
	if not check(daily.try_start_nap(app),"真实趴睡双人走位"): return
	check(total_own_tasks()==2 and sim.save_at(SLOT),"趴睡在途手动存档")
	read_back(SLOT,[[],[],[],[],[]])
	check(daily.active() and total_own_tasks()==2,"手动存档保留两人走位")
	var cfg: ConfigFile = sim.snapshot()
	var saved: Array = cfg.get_value("life","people")
	saved[2].tasks.append({"kind":"probe"})
	check(total_own_tasks()==2 and sim.people[2].tasks.size()==1,"快照队列无现场别名")

func mixed() -> void:
	reset_scene()
	if not check(trigger_kind("bobo_kitchen"),"混排触发"): return
	for i in 4: play_frame()
	var a: Dictionary = sim.people[1]
	var internal: Dictionary = a.tasks[0].duplicate(true)
	check(not a.path.is_empty() and a.moving,"保存时确在移动")
	check(sim.queue(1,1,Sim.PARTY[1],"玩家步行"),"追加空 kind")
	check(sim.queue(1,1,Sim.PARTY[1],internal.label,"","autonomous_daily:kitchen_extra"),"相似标识")
	check(sim.queue(1,1,Sim.PARTY[1],"玩家行动","整理",internal.item),"同名物品但不同任务")
	var expected := [[],a.tasks.slice(1).duplicate(true),[],[],[]]
	var other: Dictionary = sim.people[4]
	check(sim.queue(4,1,other.p,"走到这里","","",5.),"玩家在前")
	other.remaining=2.
	other.busy="走到这里"
	other.waiting=true
	expected[4]=other.tasks.duplicate(true)
	for item in Autonomous.OWN_ITEMS:
		var task := internal.duplicate(true)
		task.item=item
		other.tasks.append(task)
	check(sim.queue(4,1,other.p,"后续步行"),"玩家在后")
	expected[4].append(other.tasks.back().duplicate(true))
	var before: Array = sim.people.duplicate(true)
	var cfg: ConfigFile = sim.snapshot()
	var people: Array = cfg.get_value("life","people")
	check(people[1].path.is_empty() and not people[1].moving and people[1].remaining==0. and people[1].busy=="","清除队首内部走位")
	check(people[4].remaining==2. and people[4].busy==other.busy and people[4].waiting,"保留玩家队首状态")
	check(people[1].tasks==expected[1] and people[4].tasks==expected[4],"只滤内部项")
	check(sim.save_at(SLOT),"混排落盘")
	read_back(SLOT,expected)
	check(sim.people==before and daily.active(),"现场保持")
	# 旧档显式保留临时项，覆盖独立脚本仅泄漏时才会执行的两个断言。
	cfg.set_value("life","people",before.duplicate(true))
	check(cfg.save(LEGACY)==OK,"生成旧档反例")
	var old := Sim.new(app.district.get_meta("paths"))
	if check(old.read_at(LEGACY),"旧档读回"):
		check(old.people[1].tasks.size()==4,"旧档确含自主项")
		Autonomous.new().sanitize(old)
		check(old.people[1].tasks==expected[1] and old.people[4].tasks==expected[4],"旧档清理保留混排玩家项")
		check(old.people[1].p.distance_to(a.p)<.001 and old.teams==sim.teams,"旧档原地原队伍")
	var digest := FileAccess.get_sha256(SLOT)
	check(not sim.save_at(SLOT,0,false,null,0,func(_cfg):return false),"手动写前拒绝")
	check(not sim.save_at(SLOT,0,false,Store.ABSENT,0),"手动槽位冲突")
	check(FileAccess.get_sha256(SLOT)==digest and sim.people==before and daily.active(),"失败保留原档、任务与演出")

func auto_failure() -> void:
	reset_scene()
	app.title.active=false
	app.welcome.active=false
	app.user_save=AUTO_SLOT
	app.autosave.bind(AUTO_SLOT,true)
	app.autosave.begin(app,false)
	if not check(trigger_kind("bobo_kitchen"),"自动档失败前走位"): return
	play_frame()
	check(sim.queue(1,1,Sim.PARTY[1],"自动档后继续步行"),"自动档追加玩家任务")
	var expected := [[],sim.people[1].tasks.slice(1).duplicate(true),[],[],[]]
	var before: Array=sim.people.duplicate(true)
	var lock:=Store.new()
	if not check(lock.acquire(AUTO_SLOT),"隔离槽上锁"): return
	var success: bool=app.autosave.flush(app)
	lock.release()
	check(not success,"自动档遇锁失败")
	check(before==sim.people and daily.active() and total_own_tasks()==1,"自动档写入失败不中断现场")
	sample("autosave_failed active="+str(daily.active())+" own="+str(total_own_tasks()))
	check(app.autosave.flush(app),"解锁后自动保存")
	check(not daily.active() and total_own_tasks()==0,"成功后撤下临时任务")
	read_back(app.autosave._last_path,expected)
	check(sim.people[1].tasks==expected[1],"解锁重试后玩家任务仍在现场")

func run() -> void:
	setup_game()
	for kind in ["bobo_kitchen","banban_pad","hide_seek"]: route_saves(kind)
	nap_save()
	mixed()
	auto_failure()
	print("AUTONOMOUS_SAVE checks=",checks," failures=",failures)
	app.free()
	await process_frame
	quit(int(failures>0))
