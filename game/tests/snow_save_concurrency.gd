extends SceneTree
## 圣诞生活存档专项：真实两个 Godot 进程竞争手动档、自动槽、活锁与崩溃遗留锁。
## 仅允许后台静音运行；user:// 与日志都位于 game/builds/verify/snow-save-concurrency/<唯一目录>。

const Sim:=preload("res://snow_street/life_state.gd")
const Checkpoint:=preload("res://snow_street/winter_checkpoint.gd")
const SaveStore:=preload("res://snow_street/save_store.gd")

const RACE_SLOT:="user://winter_life_1.cfg"
const LIVE_SLOT:="user://live_lock.cfg"
const CRASH_SLOT:="user://crash_lock.cfg"
const AUTO_ROUNDS:=12
const PAYLOAD_BYTES:=131072

class FakeTitle:
	var active:=false

class FakeWelcome:
	var active:=false

class FakeEve:
	var capturing:=false

class FakeOuting:
	var active:=false
	var replay:=false

class FakeTale:
	var prior_save:=false
	func before_cut()->bool:return false

class FakeUI:
	var notices:Array[String]=[]
	func notice(text:String)->void:notices.append(text)
	func is_inside_tree()->bool:return true

class FakeGame:
	var user_save:=""
	var sim
	var title:=FakeTitle.new()
	var welcome:=FakeWelcome.new()
	var snapping:=false
	var eve:=FakeEve.new()
	var tale:=FakeTale.new()
	var outing:=FakeOuting.new()
	var ui:=FakeUI.new()
	func _init(path:String,state)->void:
		user_save=path
		sim=state

var checks:=0
var failures:=0

func _initialize()->void:
	var options:=_options()
	var work:=str(options.get("work","")).replace("\\","/").trim_suffix("/")
	if not _isolated(work):
		printerr("ABORT: 只允许 --headless --audio-driver Dummy，且 APPDATA 必须在 game/builds/verify/snow-save-concurrency/ 的唯一目录下。")
		quit(2)
		return
	if options.has("worker"):
		quit(_worker(str(options.worker),work,options))
		return
	quit(_coordinator(work))

func _check(ok:bool,label:String,detail:="") -> bool:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",label,"" if detail=="" else "  实际: "+detail)
	return ok

func _options()->Dictionary:
	var args:=OS.get_cmdline_user_args()
	var found:={}
	var i:=0
	while i<args.size():
		var arg:=str(args[i])
		if arg.begins_with("--"):
			var key:=arg.substr(2)
			if i+1<args.size() and not str(args[i+1]).begins_with("--"):
				found[key]=str(args[i+1])
				i+=2
			else:
				found[key]=true
				i+=1
		else:
			i+=1
	return found

func _isolated(work:String)->bool:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		return false
	var user_dir:=OS.get_user_data_dir().replace("\\","/").to_lower()
	var root:=ProjectSettings.globalize_path("res://builds/verify/snow-save-concurrency").replace("\\","/").to_lower().trim_suffix("/")
	var target:=work.to_lower().trim_suffix("/")
	return not target.is_empty() and target.begins_with(root+"/") \
		and user_dir.begins_with(target+"/appdata/")

func _write(path:String,body:String)->bool:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(body)
	file.close()
	return true

func _read(path:String)->String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

func _wait_file(path:String,timeout_ms:=20000)->bool:
	var deadline:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<deadline:
		if FileAccess.file_exists(path):
			return true
		OS.delay_msec(10)
	return false

func _wait_done(path:String,timeout_ms:=20000)->String:
	var deadline:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<deadline:
		if FileAccess.file_exists(path):
			var body:=_read(path)
			if body.contains("end=1"):
				return body
		OS.delay_msec(10)
	return ""

func _wait_exit(pid:int,timeout_ms:=15000)->bool:
	var deadline:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<deadline:
		if not OS.is_process_running(pid):
			return true
		OS.delay_msec(10)
	return not OS.is_process_running(pid)

func _fields(body:String)->Dictionary:
	var out:={}
	for line in body.split("\n",false):
		var at:=line.find("=")
		if at>0:
			out[line.substr(0,at)]=line.substr(at+1)
	return out

func _spawn_worker(work:String,role:String,extra:Array=[])->int:
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
	var args:=PackedStringArray([
		"--headless","--audio-driver","Dummy","--path",project,
		"--log-file",work+"/worker_"+role+".log",
		"--script","res://tests/snow_save_concurrency.gd",
		"--","--worker",role,"--work",work
	])
	for item in extra:
		args.append(str(item))
	return OS.create_process(OS.get_executable_path(),args)

func _new_sim():
	return Sim.new([[-120,-120,120,120]])

func _leftovers(slot:String)->Array[String]:
	var target:=ProjectSettings.globalize_path(slot).replace("\\","/")
	var folder:=target.get_base_dir()
	var prefix:=target.get_file()
	var found:Array[String]=[]
	var dir:=DirAccess.open(folder)
	if dir==null:
		return found
	for name in dir.get_files():
		if name==prefix+".lock" or name.begins_with(prefix+".part.") or name.begins_with(prefix+".lock."):
			found.append(name)
	for name in dir.get_directories():
		if name==prefix+".lock" or name.begins_with(prefix+".lock."):
			found.append(name)
	return found

func _coordinator(work:String)->int:
	var sync:=work+"/sync"
	DirAccess.make_dir_recursive_absolute(sync)

	# 1. 另一真实进程持有锁时拒绝写入，正常释放后锁不残留。
	var live_pid:=_spawn_worker(work,"hold",["--slot",LIVE_SLOT,"--tag","live"])
	_check(live_pid>0,"启动真实持锁子进程")
	var live_ready:=_wait_done(sync+"/ready_live.txt")
	_check(_fields(live_ready).get("ok","")=="1","子进程取得锁",live_ready)
	var live_lock:=ProjectSettings.globalize_path(LIVE_SLOT+".lock")
	_check(DirAccess.dir_exists_absolute(live_lock),"活锁是独立目录",live_lock)
	var second_store:=SaveStore.new()
	_check(not second_store.acquire(LIVE_SLOT,0),"另一进程不能抢占活锁")
	var live_sim=_new_sim()
	var live_base:=SaveStore.fingerprint(LIVE_SLOT)
	_check(not live_sim.save_at(LIVE_SLOT,101,false,live_base,0) \
		and live_sim.last_save_result==SaveStore.Result.BUSY,"活锁阻塞手动存档写入")
	_check(SaveStore.fingerprint(LIVE_SLOT)==live_base,"阻塞时不改变目标存档")
	_write(sync+"/release_live.txt","go")
	_check(_wait_done(sync+"/released_live.txt")!="","持锁子进程正常退出")
	_check(_wait_exit(live_pid),"持锁子进程已结束")
	_check(not FileAccess.file_exists(live_lock) and not DirAccess.dir_exists_absolute(live_lock),"正常释放后无锁残留")
	_check(live_sim.save_at(LIVE_SLOT,102,false,live_base,600),"锁释放后同一槽可原子保存")
	_check(_leftovers(LIVE_SLOT).is_empty(),"解锁后无临时档或锁目录残渣",str(_leftovers(LIVE_SLOT)))

	# 2. 强制终止持锁进程，确认僵死锁会自动回收，不再永久锁死存档。
	var crash_pid:=_spawn_worker(work,"hold",["--slot",CRASH_SLOT,"--tag","crash"])
	_check(crash_pid>0,"启动崩溃回收用的持锁子进程")
	var crash_ready:=_wait_done(sync+"/ready_crash.txt")
	_check(_fields(crash_ready).get("ok","")=="1","崩溃测试前已取得真实锁",crash_ready)
	var crash_lock:=ProjectSettings.globalize_path(CRASH_SLOT+".lock")
	_check(DirAccess.dir_exists_absolute(crash_lock),"崩溃测试锁存在")
	OS.kill(crash_pid)
	_check(_wait_exit(crash_pid),"模拟持锁进程异常结束")
	_check(DirAccess.dir_exists_absolute(crash_lock),"异常结束后锁目录确为遗留物")
	OS.delay_msec(SaveStore.DEAD_OWNER_GRACE_MS+120)
	var crash_sim=_new_sim()
	_check(crash_sim.save_at(CRASH_SLOT,103,false,"-",1400),"僵死锁到期后可自动回收并保存")
	_check(not FileAccess.file_exists(crash_lock) and not DirAccess.dir_exists_absolute(crash_lock),"回收后无遗留锁")
	_check(_leftovers(CRASH_SLOT).is_empty(),"崩溃恢复后无临时档残渣",str(_leftovers(CRASH_SLOT)))

	# 3. 两个独立进程同时以相同旧指纹写手动档：只能有一个提交成功。
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RACE_SLOT))
	var race_a:=_spawn_worker(work,"race_a")
	var race_b:=_spawn_worker(work,"race_b")
	_check(race_a>0 and race_b>0,"启动两个真实存档进程")
	_check(_wait_done(sync+"/ready_manual_a.txt")!="" and _wait_done(sync+"/ready_manual_b.txt")!="",
		"两进程都读到同一空手动档基线")
	_write(sync+"/go_manual.txt","go")
	var manual_a:=_fields(_wait_done(sync+"/result_manual_a.txt"))
	var manual_b:=_fields(_wait_done(sync+"/result_manual_b.txt"))
	var manual_ok:=int(manual_a.get("ok","0"))+int(manual_b.get("ok","0"))
	_check(manual_ok==1,"双进程手动档竞争只有一方成功",str([manual_a,manual_b]))
	var manual_loser:=manual_b if int(manual_a.get("ok","0"))==1 else manual_a
	_check(int(manual_loser.get("code","0")) in [SaveStore.Result.BUSY,SaveStore.Result.CONFLICT],
		"手动档失败方明确报告锁冲突或内容冲突",str(manual_loser))
	var manual_winner:="manual_a" if int(manual_a.get("ok","0"))==1 else "manual_b"
	var manual_cfg:=ConfigFile.new()
	_check(manual_cfg.load(RACE_SLOT)==OK,"竞争后的手动档仍可解析")
	_check(manual_cfg.get_value("life","done",{}).get("race_owner","")==manual_winner,
		"手动档内容来自唯一成功者",str(manual_cfg.get_value("life","done",{}).get("race_owner","")))
	var manual_reader=_new_sim()
	_check(manual_reader.read_at(RACE_SLOT) and manual_reader.done.get("race_owner","")==manual_winner,
		"竞争后的手动档可由正式 Sim 完整读回")
	_check(_leftovers(RACE_SLOT).is_empty(),"手动档竞争后无锁或临时档残留",str(_leftovers(RACE_SLOT)))

	# 4. 两个独立进程逐轮同时写两个自动槽：每轮仅一份提交，另一份冲突/忙碌退出。
	for round in AUTO_ROUNDS:
		var slot:="user://race_auto_%02d.cfg"%round
		_check(_wait_done(sync+"/ready_auto_a_%d.txt"%round)!="" \
			and _wait_done(sync+"/ready_auto_b_%d.txt"%round)!="",
			"自动槽第 %d 轮两进程就绪"%round)
		_write(sync+"/go_auto_%d.txt"%round,"go")
		var auto_a:=_fields(_wait_done(sync+"/result_auto_a_%d.txt"%round))
		var auto_b:=_fields(_wait_done(sync+"/result_auto_b_%d.txt"%round))
		var auto_ok:=int(auto_a.get("ok","0"))+int(auto_b.get("ok","0"))
		_check(auto_ok==1,"自动槽第 %d 轮只有一方提交"%round,str([auto_a,auto_b]))
		var auto_loser:=auto_b if int(auto_a.get("ok","0"))==1 else auto_a
		_check(str(auto_loser.get("error","")).contains("另一份进度"),
			"自动槽第 %d 轮失败方给出并行冲突提示"%round,str(auto_loser))
		var winner:="auto_a" if int(auto_a.get("ok","0"))==1 else "auto_b"
		var auto_a_path:=slot.get_basename()+".auto_a.cfg"
		var auto_b_path:=slot.get_basename()+".auto_b.cfg"
		var target:=auto_a_path if round%2==0 else auto_b_path
		var cfg:=ConfigFile.new()
		_check(cfg.load(target)==OK,"自动槽第 %d 轮落盘档可解析"%round,target)
		_check(cfg.get_value("life","done",{}).get("race_owner","")==winner,
			"自动槽第 %d 轮内容来自唯一成功者"%round,str(cfg.get_value("life","done",{}).get("race_owner","")))
		_check(int(cfg.get_value("life","saved_ms",0))>0,"自动槽第 %d 轮带 saved_ms"%round)
		var junk:Array[String]=_leftovers(slot)+_leftovers(auto_a_path)+_leftovers(auto_b_path)
		_check(junk.is_empty(),"自动槽第 %d 轮无残留"%round,str(junk))

	_check(_wait_exit(race_a) and _wait_exit(race_b),"两个竞争进程正常退出")
	_check(_wait_done(sync+"/done_race_a.txt")!="" and _wait_done(sync+"/done_race_b.txt")!="",
		"两进程完整跑完所有轮次")

	var summary:="Snow save concurrency: %d checks, %d failures"%[checks,failures]
	print(summary)
	_write(work+"/summary.txt",summary+"\n")
	_write("user://snow_save_concurrency_result.txt",summary+"\nuser:// = "+OS.get_user_data_dir()+"\n")
	return 1 if failures else 0

func _worker(role:String,work:String,options:Dictionary)->int:
	var sync:=work+"/sync"
	DirAccess.make_dir_recursive_absolute(sync)
	if role=="hold":
		var slot:=str(options.get("slot",""))
		var tag:=str(options.get("tag","hold"))
		var store:=SaveStore.new()
		var acquired:=store.acquire(slot,1200)
		_write(sync+"/ready_"+tag+".txt","ok=%d\npid=%d\nend=1\n"%[1 if acquired else 0,OS.get_process_id()])
		if not acquired:
			return 3
		while not FileAccess.file_exists(sync+"/release_"+tag+".txt"):
			OS.delay_msec(10)
		store.release()
		_write(sync+"/released_"+tag+".txt","released=1\nend=1\n")
		return 0
	if role not in ["race_a","race_b"]:
		printerr("未知 worker 角色: ",role)
		return 4
	var short:=role.trim_prefix("race_")
	var sim=_new_sim()
	sim.done["race_payload"]="x".repeat(PAYLOAD_BYTES)
	sim.done["race_owner"]="manual_"+short
	var base:=SaveStore.fingerprint(RACE_SLOT)
	_write(sync+"/ready_manual_"+short+".txt","base="+base+"\nend=1\n")
	if not _wait_file(sync+"/go_manual.txt"):
		return 5
	var ok:=sim.save_at(RACE_SLOT,100+(1 if short=="a" else 2),false,base,600)
	_write(sync+"/result_manual_"+short+".txt",
		"ok=%d\ncode=%d\nowner=manual_%s\nend=1\n"%[1 if ok else 0,sim.last_save_result,short])
	for round in AUTO_ROUNDS:
		var slot:="user://race_auto_%02d.cfg"%round
		var cp:=Checkpoint.new()
		cp.bind(slot)
		cp.error=""
		cp._next=cp.auto_paths[round%2]
		sim.done["race_owner"]="auto_"+short
		var game:=FakeGame.new(slot,sim)
		cp.begin(game,false)
		_write(sync+"/ready_auto_%s_%d.txt"%[short,round],"end=1\n")
		if not _wait_file(sync+"/go_auto_%d.txt"%round):
			return 6
		var stored:bool=cp.flush(game)
		_write(sync+"/result_auto_%s_%d.txt"%[short,round],
			"ok=%d\nerror=%s\nend=1\n"%[1 if stored else 0,cp.error.replace("\n"," ")])
	_write(sync+"/done_"+role+".txt","end=1\n")
	return 0
