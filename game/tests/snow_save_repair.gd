extends SceneTree
## 圣诞 0.5.0 存档修复专项：持久代次、时钟回拨、冲突确认、坏槽保护与活锁。
## 只能由 game/tests/verify_snow_save_repair.ps1 在隔离 APPDATA 中启动。

const Sim := preload("res://snow_street/life_state.gd")
const Checkpoint := preload("res://snow_street/winter_checkpoint.gd")
const SaveStore := preload("res://snow_street/save_store.gd")
const SaveGuard := preload("res://snow_street/save_guard.gd")

class FakeTitle:
	var active := false

class FakeWelcome:
	var active := false

class FakeEve:
	var capturing := false

class FakeOuting:
	var active := false
	var replay := false

class FakeTale:
	var prior_save := false
	func before_cut() -> bool:return false

class FakeUI:
	var notices:Array[String] = []
	func notice(text:String) -> void:notices.append(text)
	func is_inside_tree() -> bool:return true

class FakeGame:
	var user_save := ""
	var sim
	var title := FakeTitle.new()
	var welcome := FakeWelcome.new()
	var snapping := false
	var eve := FakeEve.new()
	var tale := FakeTale.new()
	var outing := FakeOuting.new()
	var ui := FakeUI.new()
	func _init(path:String,state) -> void:
		user_save=path
		sim=state

var checks := 0
var failures := 0
var work := ""
var options:Dictionary = {}

func _initialize() -> void:
	options=_options()
	work=str(options.get("work","")).replace("\\","/").trim_suffix("/")
	if not _isolated(work):
		printerr("ABORT: 仅允许在 game/builds/verify/save-repair 独立 APPDATA 中无头静音运行")
		quit(2)
		return
	var mode:=str(options.get("mode",""))
	if mode in ["worker_hold","worker_lockrace","reclaim_once","prepare_clock","restart_check",
			"prepare_unreadable","prepare_malformed","malformed_check"]:
		quit(_run_sync(mode))
		return
	run_deferred.call_deferred()

func _options() -> Dictionary:
	var args:=OS.get_cmdline_user_args()
	var found:Dictionary={}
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

func _isolated(target_work:String) -> bool:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		return false
	var root:=ProjectSettings.globalize_path("res://builds/verify/save-repair").replace("\\","/").to_lower().trim_suffix("/")
	var target:=target_work.replace("\\","/").to_lower().trim_suffix("/")
	var raw_app:=OS.get_environment("APPDATA").replace("\\","/")
	var app_path:=raw_app.to_lower().trim_suffix("/")
	var raw_xdg:=OS.get_environment("XDG_DATA_HOME").replace("\\","/")
	var xdg_path:=raw_xdg.to_lower().trim_suffix("/")
	var user_dir:=OS.get_user_data_dir().replace("\\","/").to_lower().trim_suffix("/")
	return not target.is_empty() and target.begins_with(root+"/") \
		and app_path==target+"/appdata" and DirAccess.dir_exists_absolute(raw_app) \
		and xdg_path==target+"/appdata" and DirAccess.dir_exists_absolute(raw_xdg) \
		and user_dir.begins_with(target+"/appdata/godot/app_userdata/")

func _check(ok:bool,label:String,detail:="") -> bool:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",label,"" if detail.is_empty() else " | "+detail)
	return ok

func _summary(kind:String) -> void:
	print("SNOW_SAVE_REPAIR %s checks=%d failures=%d" % [kind,checks,failures])

func _new_sim() -> Variant:
	return Sim.new([[-120,-120,120,120]])

func _text(path:String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

func _write_file(path:String,body:String) -> bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_string(body)
	f.close()
	return true

func _remove_path(path:String) -> void:
	if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	var lock:=path+".lock"
	if DirAccess.dir_exists_absolute(lock):
		var d:=DirAccess.open(lock)
		if d:
			d.list_dir_begin()
			while true:
				var name:=d.get_next()
				if name.is_empty():break
				if not d.current_is_dir():DirAccess.remove_absolute(lock+"/"+name)
				d.list_dir_end()
		DirAccess.remove_absolute(lock)

func _lock_residuals(slot:String) -> Array[String]:
	var found:Array[String]=[]
	var dir:=DirAccess.open(slot.get_base_dir())
	if dir==null:return found
	var base:=slot.get_file()
	dir.list_dir_begin()
	while true:
		var name:=dir.get_next()
		if name.is_empty():break
		if name==base+".lock" or name.begins_with(base+".lock."):found.append(name)
	dir.list_dir_end()
	return found

func _owner_files(lock_dir:String) -> Array[String]:
	var found:Array[String]=[]
	var dir:=DirAccess.open(lock_dir)
	if dir==null:return found
	dir.list_dir_begin()
	while true:
		var name:=dir.get_next()
		if name.is_empty():break
		if not dir.current_is_dir() and name.begins_with("owner."):found.append(name)
	dir.list_dir_end()
	return found

func _fields(path:String) -> Dictionary:
	var found:Dictionary={}
	if not FileAccess.file_exists(path):return found
	for line in _text(path).split("\n",false):
		var at:=line.find("=")
		if at>0:found[line.substr(0,at)]=line.substr(at+1)
	return found

func _wait_file(path:String,timeout_ms:=10000) -> bool:
	var until:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<until:
		if FileAccess.file_exists(path):return true
		OS.delay_msec(10)
	return FileAccess.file_exists(path)

func _wait_exit(pid:int,timeout_ms:=10000) -> bool:
	var until:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<until:
		if not OS.is_process_running(pid):return true
		OS.delay_msec(10)
	return not OS.is_process_running(pid)

func _spawn_hold(slot:String,tag:String) -> int:
	var folder:=slot.get_base_dir()
	var ready:=folder+"/"+tag+"_ready.txt"
	var release:=folder+"/"+tag+"_release.txt"
	_remove_path(ready)
	_remove_path(release)
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
	var args:=PackedStringArray([
		"--headless","--audio-driver","Dummy","--path",project,
		"--log-file",folder+"/"+tag+"_worker.log",
		"--script","res://tests/snow_save_repair.gd","--",
		"--work",work,"--mode","worker_hold","--slot",slot,
		"--ready",ready,"--release",release
	])
	var pid:=OS.create_process(OS.get_executable_path(),args)
	options[tag+"_pid"]=pid
	options[tag+"_ready"]=ready
	options[tag+"_release"]=release
	return pid

func _spawn_lock_race(slot:String,tag:String,guard:String,start:String,ready:String,result:String,rounds:int) -> int:
	var folder:=slot.get_base_dir()
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
	var args:=PackedStringArray([
		"--headless","--audio-driver","Dummy","--path",project,
		"--log-file",folder+"/"+tag+"_worker.log",
		"--script","res://tests/snow_save_repair.gd","--",
		"--work",work,"--mode","worker_lockrace","--slot",slot,
		"--tag",tag,"--guard",guard,"--start",start,"--ready",ready,
		"--result",result,"--rounds",str(rounds)
	])
	return OS.create_process(OS.get_executable_path(),args)

func _spawn_reclaim(slot:String,result:String) -> int:
	var folder:=slot.get_base_dir()
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
	var args:=PackedStringArray([
		"--headless","--audio-driver","Dummy","--path",project,
		"--log-file",folder+"/reclaim_worker.log",
		"--script","res://tests/snow_save_repair.gd","--",
		"--work",work,"--mode","reclaim_once","--slot",slot,"--result",result
	])
	return OS.create_process(OS.get_executable_path(),args)

func _stop_hold(pid:int,tag:String,force_kill:=false) -> void:
	if force_kill and OS.is_process_running(pid):
		var code:=OS.kill(pid)
		_check(code==OK,"结束持锁测试进程",str(code))
		if OS.get_name()=="Windows":_wait_exit(pid)
		return
	_write_file(str(options.get(tag+"_release","")),"go=1\n")
	_wait_exit(pid)

func _run_sync(mode:String) -> int:
	if mode=="worker_hold":
		var slot:=str(options.get("slot",""))
		var store:=SaveStore.new()
		var ok:=store.acquire(slot,1500)
		_write_file(str(options.get("ready","")),"pid=%d\nok=%d\nend=1\n" % [OS.get_process_id(),1 if ok else 0])
		if not ok:return 3
		var release:=str(options.get("release",""))
		var until:=Time.get_ticks_msec()+30000
		while not FileAccess.file_exists(release) and Time.get_ticks_msec()<until:
			OS.delay_msec(10)
		store.release()
		return 0
	if mode=="worker_lockrace":
		return _worker_lockrace()
	if mode=="reclaim_once":
		return _reclaim_once(str(options.get("slot","")),str(options.get("result","")))
	if mode=="prepare_clock":
		return _prepare_clock(str(options.get("fixture","")),str(options.get("kind","legacy")))
	if mode=="restart_check":
		return _restart_check(str(options.get("fixture","")))
	if mode=="prepare_unreadable":
		return _prepare_unreadable(str(options.get("file","")))
	if mode=="prepare_malformed":
		return _prepare_malformed(str(options.get("fixture","")))
	if mode=="malformed_check":
		return _malformed_check(str(options.get("fixture","")))
	return 4

func _worker_lockrace() -> int:
	var slot:=str(options.get("slot",""))
	var tag:=str(options.get("tag",""))
	var guard:=str(options.get("guard",""))
	var start:=str(options.get("start",""))
	var ready:=str(options.get("ready",""))
	var result:=str(options.get("result",""))
	var rounds:=maxi(1,int(options.get("rounds","4")))
	_write_file(ready,"ready\n")
	var until:=Time.get_ticks_msec()+15000
	while not FileAccess.file_exists(start) and Time.get_ticks_msec()<until:
		OS.delay_msec(10)
	if not FileAccess.file_exists(start):return 5
	var store:=SaveStore.new()
	var successes:=0
	var overlaps:=0
	var busies:=0
	var release_failures:=0
	for i in rounds:
		if store.acquire(slot,1000):
			_write_file(guard,tag+"\n")
			OS.delay_msec(40)
			if _text(guard).strip_edges()!=tag:overlaps+=1
			successes+=1
			store.release()
			if not store._held_dir.is_empty():release_failures+=1
		else:
			busies+=1
		OS.delay_msec(3)
	_write_file(result,"successes=%d\noverlaps=%d\nbusies=%d\nrelease_failures=%d\n" % [successes,overlaps,busies,release_failures])
	return 0

func _reclaim_once(slot:String,result:String) -> int:
	var store:=SaveStore.new()
	var ok:=store.acquire(slot,2000)
	_write_file(result,"ok=%d\n" % [1 if ok else 0])
	if ok:store.release()
	return 0 if ok else 3

func _prepare_malformed(dir:String) -> int:
	DirAccess.make_dir_recursive_absolute(dir)
	var lock:=dir+"/clock_malformed.cfg.lock"
	if DirAccess.dir_exists_absolute(lock):return 3
	if DirAccess.make_dir_absolute(lock)!=OK:return 3
	var dead_pid:=2147483646
	var born:=int(Time.get_unix_time_from_system()*1000.)+7200000
	if not _write_file(lock+"/owner.truncated","%d\n%d" % [dead_pid,born]):return 3
	print("PREPARE_MALFORMED ",lock)
	_summary("prepare_malformed")
	return 0

func _malformed_check(dir:String) -> int:
	var slot:=dir+"/clock_malformed.cfg"
	var lock:=slot+".lock"
	_check(DirAccess.dir_exists_absolute(lock) and FileAccess.file_exists(lock+"/owner.truncated"),
		"重启进程看见未来时间的截断 PID+时间 owner 夹具")
	var store:=SaveStore.new()
	_check(not store.acquire(slot,0),"截断 PID+时间 owner 不因负 mtime 立即抢锁")
	_check(DirAccess.dir_exists_absolute(lock),"等待期间原锁目录保持")
	OS.delay_msec(SaveStore.UNTRUSTED_LOCK_GRACE_MS+120)
	_check(store.acquire(slot,1200),"单调宽限满后新进程回收未来时间截断 PID+时间锁")
	store.release()
	_check(_lock_residuals(slot).is_empty(),"负龄截断锁回收后无残留",str(_lock_residuals(slot)))
	_summary("malformed_restart")
	return 0 if failures==0 else 1

func _prepare_clock(dir:String,kind:String) -> int:
	DirAccess.make_dir_recursive_absolute(dir)
	var slot:=dir+"/base.cfg"
	var cp:=Checkpoint.new()
	cp.bind(slot)
	var now_ms:=int(Time.get_unix_time_from_system()*1000.)
	var a= _new_sim()
	a.selected=1
	a.done["repair_probe"]=1.0
	var b= _new_sim()
	b.selected=3
	b.done["repair_probe"]=2.0
	var ca= a.snapshot()
	var cb= b.snapshot()
	if kind=="rev":
		ca.set_value("life","saved_ms",now_ms)
		ca.set_value("life","save_rev",10)
		cb.set_value("life","saved_ms",now_ms-60000)
		cb.set_value("life","save_rev",11)
	else:
		ca.set_value("life","saved_ms",now_ms)
		cb.set_value("life","saved_ms",now_ms+1)
	if ca.save(cp.auto_paths[0])!=OK or cb.save(cp.auto_paths[1])!=OK:return 3
	print("PREPARE_CLOCK kind=",kind," dir=",dir)
	_summary("prepare_clock")
	return 0

func _restart_check(dir:String) -> int:
	var slot:=dir+"/base.cfg"
	var cp:=Checkpoint.new()
	cp.bind(slot)
	var sim= _new_sim()
	var game:=FakeGame.new(slot,sim)
	if not _check(cp.read(game),"新进程读取时钟夹具"):
		_summary("restart")
		return 1
	_check(cp.loaded==cp.auto_paths[1],"时钟回拨后仍选 B",cp.loaded)
	_check(sim.done.get("repair_probe",-1.0)==2.0 and sim.selected==3,"恢复 B 的完整状态",str([sim.done.get("repair_probe",-1.0),sim.selected]))
	var b_before:=_text(cp.auto_paths[1])
	cp.begin(game,false)
	sim.done["repair_post"]=5.0
	_check(cp.flush(game),"读取后下一次自动保存写入较旧槽",cp.error)
	_check(_text(cp.auto_paths[1])==b_before,"不覆盖已选中的较新 B",cp.auto_paths[1])
	_check(sim.selected==3,"保护其余槽不改变已选状态",str(sim.selected))
	_summary("restart")
	return 0 if failures==0 else 1

func _prepare_unreadable(path:String) -> int:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var sim= _new_sim()
	sim.done["repair_probe"]=7.0
	var cfg=sim.snapshot()
	cfg.set_value("life","saved_ms",int(Time.get_unix_time_from_system()*1000.))
	if cfg.save(path)!=OK:return 3
	print("PREPARE_UNREADABLE ",path)
	_summary("prepare_unreadable")
	return 0

func run_deferred() -> void:
	var mode:=str(options.get("mode",""))
	if mode=="core":
		run_core.call_deferred()
	elif mode=="unreadable":
		run_unreadable.call_deferred()
	else:
		printerr("未知 mode: ",mode)
		quit(2)

func _write_external(path:String,sim,rev:int,stamp_ms:int) -> bool:
	var cfg=sim.snapshot()
	cfg.set_value("life","saved_ms",stamp_ms)
	cfg.set_value("life","save_rev",rev)
	return cfg.save(path)==OK

func _same_second_old_and_bad(slot:String,old_cfg:ConfigFile,bad_cfg:ConfigFile) -> bool:
	var base:=slot.get_basename()
	for attempt in 8:
		var frac:=fmod(Time.get_unix_time_from_system(),1.0)
		if frac>.15:OS.delay_msec(int((1.-frac)*1000.)+20)
		if old_cfg.save(base+".auto_a.cfg")!=OK:return false
		if bad_cfg.save(base+".auto_b.cfg")!=OK:return false
		if FileAccess.get_modified_time(base+".auto_a.cfg")==FileAccess.get_modified_time(base+".auto_b.cfg"):return true
	return false

func _core_revision(core:String) -> void:
	var slot:=core+"/revision.cfg"
	var cp:=Checkpoint.new()
	cp.bind(slot)
	var sim= _new_sim()
	sim.selected=1
	var game:=FakeGame.new(slot,sim)
	cp.begin(game,false)
	cp._next=cp.auto_paths[0]
	sim.done["repair_probe"]=1.0
	_check(cp.flush(game),"自动保存 1 成功",cp.error)
	var cfg_a:=ConfigFile.new()
	_check(cfg_a.load(cp.auto_paths[0])==OK,"自动 A 可解析")
	var rev_a:int=int(cfg_a.get_value("life","save_rev",0))
	var ms_a:int=int(cfg_a.get_value("life","saved_ms",0))
	sim.selected=3
	sim.done["repair_probe"]=2.0
	_check(cp.flush(game),"自动保存 2 成功",cp.error)
	var cfg_b:=ConfigFile.new()
	_check(cfg_b.load(cp.auto_paths[1])==OK,"自动 B 可解析")
	var rev_b:int=int(cfg_b.get_value("life","save_rev",0))
	_check(rev_a>0 and rev_b>rev_a,"持久代次递增",str([rev_a,rev_b]))
	# 重写 B 的 saved_ms 为更早值，模拟回拨后仅凭时间会把 A 当选；代次必须仍选 B。
	cfg_b.set_value("life","saved_ms",ms_a-30000)
	_check(cfg_b.save(cp.auto_paths[1])==OK,"构造较旧 saved_ms 的 B")
	var reload:=Checkpoint.new()
	reload.bind(slot)
	var sim2= _new_sim()
	var game2:=FakeGame.new(slot,sim2)
	_check(reload.read(game2),"重新绑定后读档成功")
	_check(reload.loaded==reload.auto_paths[1] and sim2.done.get("repair_probe",-1.0)==2.0,"重启后选较新代次 B",reload.loaded)
	_check(sim2.selected==3,"读档保持 B 的已选角色",str(sim2.selected))
	var b_saved:=_text(reload.auto_paths[1])
	reload.begin(game2,false)
	sim2.done["repair_probe"]=3.0
	_check(reload.flush(game2),"较旧 A 被下一次自动保存使用",reload.error)
	_check(_text(reload.auto_paths[1])==b_saved,"下次自动保存不覆盖 B",reload.auto_paths[1])

func _core_saved_ms(core:String) -> void:
	var path:=core+"/extreme.cfg"
	var sim= _new_sim()
	var now_ms:=int(Time.get_unix_time_from_system()*1000.)
	var cases:Array=[9999999999999,4102444799999,-1,"9999999999999",now_ms+200000000]
	var cp:=Checkpoint.new()
	cp.bind(core+"/extreme_meta.cfg")
	for value in cases:
		var cfg=sim.snapshot()
		cfg.set_value("life","saved_ms",value)
		_check(cp._saved_ms(cfg,now_ms)==0,"拒绝非法或远期 saved_ms: "+str(value),
			str(cp._saved_ms(cfg,now_ms)))
	var good= sim.snapshot()
	good.set_value("life","saved_ms",now_ms)
	_check(cp._saved_ms(good,now_ms)==now_ms,"接受正常 saved_ms")
	_check(good.save(path)==OK,"写入合法夹具")
	var unbound:=Checkpoint.new()
	var manual_cfg=sim.snapshot()
	unbound.prepare_save(manual_cfg)
	_check(int(manual_cfg.get_value("life","saved_ms",0))>0 and int(manual_cfg.get_value("life","save_rev",0))>0,
		"未 bind 自动槽时手动准备仍安全")

func _core_manual_no_swallow(core:String) -> void:
	var slot:=core+"/manual_no_swallow.cfg"
	var cp:=Checkpoint.new()
	cp.bind(slot)
	var sim= _new_sim()
	var game:=FakeGame.new(slot,sim)
	cp.begin(game,false)
	var ext= _new_sim()
	ext.done["external_owner"]=1.0
	_check(_write_external(cp.auto_paths[0],ext,1,int(Time.get_unix_time_from_system()*1000.)),
		"外部写入自动槽 A")
	var before:=SaveStore.fingerprint(slot)
	sim.done["manual_save"]=1.0
	_check(sim.save_at(slot,0,false,before,350,Callable(cp,"prepare_save")),
		"无冲突手动保存成功")
	_check(cp.manual_saved(slot),"无冲突手动确认返回可用")
	_check(cp._known.get(cp.auto_paths[0],"")!=SaveStore.fingerprint(cp.auto_paths[0]),
		"手动保存未无条件吞掉自动槽外部改动")
	var ext_bytes:=_text(cp.auto_paths[0])
	sim.done["after_manual"]=2.0
	_check(not cp.flush(game),"随后自动保存仍能发现并发冲突")
	_check(cp.error.contains("另一份进度有变动"),"保留明确冲突提示",cp.error)
	_check(_text(cp.auto_paths[0])==ext_bytes,"未确认外部自动档原样保留")

func _core_conflict_recover(core:String) -> void:
	var slot:=core+"/conflict_recover.cfg"
	var cp:=Checkpoint.new()
	cp.bind(slot)
	var sim= _new_sim()
	var game:=FakeGame.new(slot,sim)
	cp.begin(game,false)
	cp._next=cp.auto_paths[0]
	sim.done["stage"]=0.0
	_check(cp.flush(game),"建立自动 A")
	sim.done["stage"]=1.0
	_check(cp.flush(game),"建立自动 B")
	var ext= _new_sim()
	ext.done["external_owner"]=9.0
	_check(_write_external(cp.auto_paths[0],ext,5,int(Time.get_unix_time_from_system()*1000.)),
		"外部进程写 A")
	var ext_bytes:=_text(cp.auto_paths[0])
	sim.done["stage"]=2.0
	_check(not cp.flush(game),"自动保存因 A 外部改动暂停")
	_check(cp.error.contains("另一份进度有变动") and _text(cp.auto_paths[0])==ext_bytes,
		"首次冲突保留 A 原件")
	var before:=SaveStore.fingerprint(slot)
	sim.done["stage"]=3.0
	_check(sim.save_at(slot,0,false,before,350,Callable(cp,"prepare_save")),
		"冲突后手动保存成功")
	_check(cp.manual_saved(slot),"手动确认只重建已确认冲突基准",cp.error)
	_check(cp._next==cp.auto_paths[1],"下一次自动写改走未确认的 B",cp._next)
	sim.done["stage"]=4.0
	_check(cp.flush(game),"手动确认后自动保存恢复",cp.error)
	_check(_text(cp.auto_paths[0])==ext_bytes,"恢复轮换时保留刚确认的外部 A",cp.auto_paths[0])
	var b:=ConfigFile.new()
	_check(b.load(cp.auto_paths[1])==OK and b.get_value("life","done",{}).get("stage",0.0)==4.0,
		"B 写入新进度")

func _core_conflict_changed(core:String) -> void:
	var slot:=core+"/conflict_changed.cfg"
	var cp:=Checkpoint.new()
	cp.bind(slot)
	var sim= _new_sim()
	var game:=FakeGame.new(slot,sim)
	cp.begin(game,false)
	cp._next=cp.auto_paths[0]
	var ext= _new_sim()
	ext.done["external"]=1.0
	var now_ms:=int(Time.get_unix_time_from_system()*1000.)
	_check(_write_external(cp.auto_paths[0],ext,1,now_ms),"外部写 A")
	sim.done["local"]=1.0
	_check(not cp.flush(game),"检测到 A 外部改动")
	var a_snapshot:=_text(cp.auto_paths[0])
	# 确认期间 A 再次变化，B 也被另一进程写入。
	ext.done["external"]=2.0
	_check(_write_external(cp.auto_paths[0],ext,1,now_ms+1),"确认期间 A 再变")
	var ext_b= _new_sim()
	ext_b.done["external"]=2.0
	_check(_write_external(cp.auto_paths[1],ext_b,2,now_ms+2),"确认期间 B 被写入")
	var before:=SaveStore.fingerprint(slot)
	_check(sim.save_at(slot,0,false,before,350,Callable(cp,"prepare_save")),"第一次手动保存成功")
	_check(not cp.manual_saved(slot),"确认期间自动槽变化时拒绝刷新基准",cp.error)
	_check(cp.error.contains("确认期间又有变动"),"提示确认期间再次变化",cp.error)
	var a_after:=_text(cp.auto_paths[0])
	var b_after:=_text(cp.auto_paths[1])
	_check(a_after!=a_snapshot and cp._known.get(cp.auto_paths[0],"")=="-","未吞掉确认期间新改动")
	sim.done["local"]=2.0
	_check(not cp.flush(game) and _text(cp.auto_paths[0])==a_after and _text(cp.auto_paths[1])==b_after,
		"仍暂停且保留两份外来自动档")
	before=SaveStore.fingerprint(slot)
	_check(sim.save_at(slot,0,false,before,350,Callable(cp,"prepare_save")),"第二次手动保存成功")
	_check(not cp.manual_saved(slot),"两份自动档均需保留时继续禁用自动写",cp.error)
	_check(cp._awaiting_resume and cp._next.is_empty() and cp.error.contains("未确认的外来进度"),
		"无安全自动槽时进入显式等待继续状态",cp.error)
	var resume_prompt:=cp.error
	sim.done["local"]=3.0
	_check(not cp.flush(game),"自动槽均无确认时不覆盖")
	_check(_text(cp.auto_paths[0])==a_after and _text(cp.auto_paths[1])==b_after,
		"两份外来自动档字节保持")
	# 玩家未重新继续，连续第三次、第四次手动保存也不能清掉等待继续的提示或恢复误写。
	for retry in 2:
		sim.done["local"]=4.0+retry
		before=SaveStore.fingerprint(slot)
		_check(sim.save_at(slot,0,false,before,350,Callable(cp,"prepare_save")),
			"等待继续时第 %d 次重复手动保存仍成功" % (retry+3))
		_check(not cp.manual_saved(slot),"重复手动保存不抹去等待继续状态")
		_check(cp._awaiting_resume and cp._next.is_empty() and cp.error==resume_prompt,
			"既有成功提示保持为重新继续上次",cp.error)
		_check(not cp.flush(game) and cp.error==resume_prompt,
			"自动保存失败不误报成自动档打不开",cp.error)
		_check(_text(cp.auto_paths[0])==a_after and _text(cp.auto_paths[1])==b_after,
			"重复保存始终保留两份外来进度")
	# 重新从手动档继续，显式接管后再恢复轮换。
	var resume_sim= _new_sim()
	var resume_game:=FakeGame.new(slot,resume_sim)
	_check(cp.read(resume_game) and cp.loaded==slot,"可重新读入刚保存的手动档",cp.loaded)
	_check(not cp._awaiting_resume,"真实重新读档后解除等待继续状态")
	cp.begin(resume_game,false)
	resume_sim.done["resumed"]=1.0
	_check(cp.flush(resume_game),"继续手动档后自动保存恢复",cp.error)
func _core_bad_slot(core:String) -> void:
	var slot:=core+"/bad_slot.cfg"
	var cp:=Checkpoint.new()
	cp.bind(slot)
	var sim= _new_sim()
	var game:=FakeGame.new(slot,sim)
	cp.begin(game,false)
	cp._next=cp.auto_paths[0]
	sim.selected=2
	sim.done["repair_probe"]=10.0
	_check(cp.flush(game),"写入健康 A")
	sim.selected=4
	sim.done["repair_probe"]=20.0
	_check(cp.flush(game) and cp._next==cp.auto_paths[0],"写入健康 B 且下一轮指向 A")
	var broken:=ConfigFile.new()
	_check(broken.load(cp.auto_paths[0])==OK,"读取待损坏 A")
	broken.erase_section_key("life","date")
	_check(broken.save(cp.auto_paths[0])==OK,"构造缺 date 的完整坏 A")
	var bad_bytes:=_text(cp.auto_paths[0])
	var reload:=Checkpoint.new()
	reload.bind(slot)
	var sim2= _new_sim()
	var game2:=FakeGame.new(slot,sim2)
	_check(reload.read(game2) and reload.loaded==reload.auto_paths[1],"重启后读取健康 B",reload.loaded)
	_check(sim2.selected==4 and sim2.done.get("repair_probe",-1.0)==20.0,"独立预检不改变已选 B 状态",str([sim2.selected,sim2.done.get("repair_probe",-1.0)]))
	_check(reload._bad.has(reload.auto_paths[0]) and reload._next==reload.auto_paths[1],"重启后仍记得保护坏 A",str([reload._bad,reload._next]))
	reload.begin(game2,false)
	sim2.done["repair_probe"]=30.0
	_check(reload.flush(game2),"健康 B 可继续写",reload.error)
	_check(_text(reload.auto_paths[0])==bad_bytes,"坏 A 原槽未被覆盖",reload.auto_paths[0])

func _core_same_second_bad(core:String) -> void:
	var slot:=core+"/same_second.cfg"
	var cp:=Checkpoint.new()
	cp.bind(slot)
	var sim= _new_sim()
	var old_cfg= sim.snapshot()
	var bad_cfg= sim.snapshot()
	bad_cfg.erase_section_key("life","date")
	_check(_same_second_old_and_bad(slot,old_cfg,bad_cfg),"构造同秒合法 A 与缺 date/毫秒坏 B")
	var bad_bytes:=_text(cp.auto_paths[1])
	cp._watch()
	var game:=FakeGame.new(slot,sim)
	_check(cp.read(game) and cp.loaded==cp.auto_paths[0],"同秒坏档排序靠后仍选健康 A",cp.loaded)
	_check(cp._bad.has(cp.auto_paths[1]) and cp._next==cp.auto_paths[0],"低排序同秒坏 B 被排除写入",str([cp._bad,cp._next]))
	cp.begin(game,false)
	sim.done["repair_probe"]=77.0
	_check(cp.flush(game),"健康 A 可写",cp.error)
	_check(_text(cp.auto_paths[1])==bad_bytes,"同秒坏 B 原件保留")

func _core_locks(core:String) -> void:
	var slot:=core+"/ttl_live.cfg"
	var pid:=_spawn_hold(slot,"ttl_live")
	_check(pid>0 and _wait_file(str(options.get("ttl_live_ready","")),10000),"启动真实持锁子进程")
	_check(OS.is_process_running(pid),"持锁进程真实存活")
	var lock_dir:=slot+".lock"
	var owner:=""
	var d:=DirAccess.open(lock_dir)
	if d:
		d.list_dir_begin()
		while true:
			var name:=d.get_next()
			if name.is_empty():break
			if not d.current_is_dir() and name.begins_with("owner."):owner=lock_dir+"/"+name
		d.list_dir_end()
	_check(not owner.is_empty(),"存在 owner 标记")
	var original:=FileAccess.get_file_as_string(owner) if not owner.is_empty() else ""
	if not owner.is_empty():
		var lines:=original.split("\n",false)
		_check(lines.size()>=2 and int(lines[0])==pid,"owner 记录真实 PID",str(lines))
		if lines.size()>=2:
			lines[1]=str(int(Time.get_unix_time_from_system()*1000.)-130000)
			var f:=FileAccess.open(owner,FileAccess.WRITE)
			if f:
				f.store_string("\n".join(lines))
				f.close()
	var contender:=SaveStore.new()
	_check(not contender.acquire(slot,0),"存活 PID 的锁即使超过 120 秒也不可抢")
	var sim= _new_sim()
	_check(not sim.save_at(slot,0,false,"-",0) and sim.last_save_result==SaveStore.Result.BUSY,
		"第二写入者明确得到 BUSY")
	_check(DirAccess.dir_exists_absolute(lock_dir) and FileAccess.file_exists(owner),"活锁与原 owner 保持")
	# 还原测试篡改的时间后才能断言原持有者正常释放。陌生内容的保护另有独立负例。
	if not original.is_empty():_check(_write_file(owner,original),"归还活锁原始标记")
	_stop_hold(pid,"ttl_live")
	_check(not DirAccess.dir_exists_absolute(lock_dir),"正常释放后锁目录清除")
	var crash_slot:=core+"/ttl_crash.cfg"
	var crash_pid:=_spawn_hold(crash_slot,"ttl_crash")
	_check(crash_pid>0 and _wait_file(str(options.get("ttl_crash_ready","")),10000),"启动崩溃回收子进程")
	_stop_hold(crash_pid,"ttl_crash",true)
	OS.delay_msec(SaveStore.DEAD_OWNER_GRACE_MS+80)
	var reclaim_result:=core+"/reclaim_result.txt"
	var reclaimer:=_spawn_reclaim(crash_slot,reclaim_result)
	_check(reclaimer>0 and _wait_exit(reclaimer,10000),"重启新进程执行死 PID 锁回收")
	_check(str(_fields(reclaim_result).get("ok","0"))=="1","新进程取得死亡遗留锁")
	_check(_lock_residuals(crash_slot).is_empty(),"重启回收后无锁或 claim 残渣",str(_lock_residuals(crash_slot)))

func _core_claim_publish_race(core:String) -> void:
	var slot:=core+"/claim_race.cfg"
	var lock_dir:=slot+".lock"
	var paused:=SaveStore.new()
	var paused_claim:=paused._prepare_lock_claim(lock_dir)
	_check(not paused_claim.is_empty(),"唯一预备目录已写入并回读完整 owner")
	_check(not DirAccess.dir_exists_absolute(lock_dir) and not FileAccess.file_exists(lock_dir),
		"发布前固定锁名保持不存在")
	_check(DirAccess.dir_exists_absolute(str(paused_claim.get("dir",""))),
		"完整 owner 只存在于唯一预备目录")
	var winner:=SaveStore.new()
	_check(winner.acquire(slot,0),"首写者暂停在发布前时另一写者可正常取得锁")
	var winner_owners:=_owner_files(lock_dir)
	_check(winner_owners.size()==1 and winner_owners[0]!=str(paused_claim.get("marker","")),
		"固定锁内仅有胜者一份 owner",str(winner_owners))
	var winner_body:=FileAccess.get_file_as_string(lock_dir+"/"+winner_owners[0]) if winner_owners.size()==1 else ""
	_check(not paused._publish_lock_claim(paused_claim,lock_dir),
		"暂停者恢复发布时被已有活锁拒绝，不能复用目录制造双 owner")
	_check(_owner_files(lock_dir)==winner_owners and FileAccess.get_file_as_string(lock_dir+"/"+winner_owners[0])==winner_body,
		"拒绝覆盖后胜者 owner 字节完全不变")
	_check(not DirAccess.dir_exists_absolute(str(paused_claim.get("dir",""))),
		"失败发布者只清理自己的预备目录")
	winner.release()
	_check(_lock_residuals(slot).is_empty(),"首轮发布竞争释放后无残渣",str(_lock_residuals(slot)))
	# 两个完整预备目录同时存在时，后发布一方在 Windows 或 Android/POSIX 都不能混入第二 owner。
	var first:=SaveStore.new()
	var second:=SaveStore.new()
	var claim_a:=first._prepare_lock_claim(lock_dir)
	var claim_b:=second._prepare_lock_claim(lock_dir)
	_check(not claim_a.is_empty() and not claim_b.is_empty(),"两写者各自预备完整 owner")
	_check(first._publish_lock_claim(claim_a,lock_dir),"先发布者取得固定锁")
	first._held_dir=lock_dir
	first._held_owner=lock_dir+"/"+str(claim_a.get("marker",""))
	first._held_body=str(claim_a.get("body",""))
	var sole:=_owner_files(lock_dir)
	_check(sole.size()==1 and sole[0]==str(claim_a.get("marker","")),"先发布锁内仅一份 owner",str(sole))
	_check(not second._publish_lock_claim(claim_b,lock_dir),"后发布者遇到非空活锁被拒绝")
	_check(_owner_files(lock_dir)==sole,"后发布失败不混入第二 owner",str(_owner_files(lock_dir)))
	_check(not DirAccess.dir_exists_absolute(str(claim_b.get("dir",""))),"后发布者的预备目录被清理")
	first.release()
	_check(_lock_residuals(slot).is_empty(),"双预备竞争释放后无残渣",str(_lock_residuals(slot)))
	# 旧写者可在新写者完成预检/预备之后才 mkdir 出空目录并随后补 owner。
	# 新写者发布必须被固定名 atomic mkdir 拒绝，不能改动旧写者目录或混入第二 owner。
	var blocked:=SaveStore.new()
	var blocked_claim:=blocked._prepare_lock_claim(lock_dir)
	_check(not blocked_claim.is_empty() and DirAccess.make_dir_absolute(lock_dir)==OK,
		"旧写者在预检后抢先建立空锁目录")
	var old_marker_name:="owner.old.writer"
	var old_body:="%d\n%d\nold.writer" % [OS.get_process_id(),int(Time.get_unix_time_from_system()*1000.)]
	_write_file(lock_dir+"/"+old_marker_name,old_body)
	_check(not blocked._publish_lock_claim(blocked_claim,lock_dir),
		"旧写者进入 mkdir 到写 owner 窗口时新协议发布失败")
	_check(_owner_files(lock_dir)==[old_marker_name] and _text(lock_dir+"/"+old_marker_name)==old_body,
		"旧写者锁目录与 owner 原样保留且无第二 owner",str(_owner_files(lock_dir)))
	DirAccess.remove_absolute(lock_dir+"/"+old_marker_name)
	_check(DirAccess.remove_absolute(lock_dir)==OK,"清理旧写者竞争夹具")

func _core_reclaim_guard(core:String) -> void:
	var slot:=core+"/reclaim_guard.cfg"
	var lock_dir:=slot+".lock"
	var dead_pid:=2147483646
	var raw:="%d\n%d" % [dead_pid,int(Time.get_unix_time_from_system()*1000.)]
	_check(DirAccess.make_dir_absolute(lock_dir)==OK and _write_file(lock_dir+"/owner.truncated",raw),
		"构造可回收的死亡截断 owner")
	var probe:=SaveStore.new()
	var stale:=probe._lock_snapshot(lock_dir)
	_check(not stale.is_empty(),"回收前保存旧 owner 快照")
	if not stale.is_empty():
		var marker:=str(stale.get("marker",""))
		probe._untrusted_seen[marker]={"at":Time.get_ticks_msec()-SaveStore.UNTRUSTED_LOCK_GRACE_MS-20,
			"sig":probe._snapshot_signature(stale)}
	_check(probe._reclaim_stale(lock_dir),"单调宽限满后回收旧代次")
	_check(not DirAccess.dir_exists_absolute(lock_dir) and not FileAccess.file_exists(lock_dir),
		"回收后活动锁名释放")
	var recovery:=slot.get_base_dir()+"/"+SaveStore.RECOVERY_DIR
	_check(DirAccess.dir_exists_absolute(recovery),"旧代次移入独立非空回收目录")
	var winner:=SaveStore.new()
	_check(winner.acquire(slot,0),"旧代次移走后新写者可取得活动锁")
	var before_names:=_owner_files(lock_dir)
	var before_body:=_text(lock_dir+"/"+before_names[0]) if before_names.size()==1 else ""
	_check(not probe._detach_stale(lock_dir,stale),
		"迟到回收者携带旧代次不能改名或抢占新活锁")
	_check(before_names.size()==1 and _owner_files(lock_dir)==before_names \
			and _text(lock_dir+"/"+before_names[0])==before_body,
		"迟到回收失败后新活锁 owner 与内容原样保留",str(_owner_files(lock_dir)))
	winner.release()
	_check(_lock_residuals(slot).is_empty(),"新活锁正常释放后无活动锁残渣")

func _core_untrusted_owner(core:String) -> void:
	var dead_pid:=2147483646
	# 1. 两行 PID+时间截断 owner：即使 PID 已死也只走 1500ms 单调宽限，不走完整 owner 的 250ms。
	var slot:=core+"/untrusted_owner.cfg"
	var lock_dir:=slot+".lock"
	var raw:="%d\n%d" % [dead_pid,int(Time.get_unix_time_from_system()*1000.)]
	DirAccess.make_dir_absolute(lock_dir)
	_write_file(lock_dir+"/owner.truncated",raw)
	var probe:=SaveStore.new()
	_check(not probe.acquire(slot,0),"截断 PID+时间 owner 不立即抢占")
	_check(DirAccess.dir_exists_absolute(lock_dir) and _text(lock_dir+"/owner.truncated")==raw,
		"截断 PID+时间 owner 原件保留等待单调宽限")
	OS.delay_msec(SaveStore.UNTRUSTED_LOCK_GRACE_MS+120)
	_check(probe.acquire(slot,1200),"忽略未来 mtime 的单调宽限到期后可回收截断锁")
	probe.release()
	_check(_lock_residuals(slot).is_empty(),"截断锁回收后无活动锁残渣",str(_lock_residuals(slot)))
	# 2. 精确区分完整 owner：确认死亡的完整三行 owner 在 250ms 后可直接回收。
	var complete_slot:=core+"/dead_complete.cfg"
	var complete_lock:=complete_slot+".lock"
	var complete_token:="dead.complete"
	var complete_body:="%d\n%d\n%s" % [dead_pid,int(Time.get_unix_time_from_system()*1000.)-300,complete_token]
	DirAccess.make_dir_absolute(complete_lock)
	_write_file(complete_lock+"/owner."+complete_token,complete_body)
	var complete_probe:=SaveStore.new()
	_check(complete_probe.acquire(complete_slot,0),"死亡完整 owner 达到 250ms 宽限可回收")
	complete_probe.release()
	# 3. 同样死亡 PID 与时间的两行截断格式不可误套 250ms。
	var short_slot:=core+"/dead_truncated_fresh.cfg"
	var short_lock:=short_slot+".lock"
	DirAccess.make_dir_absolute(short_lock)
	_write_file(short_lock+"/owner.short","%d\n%d" % [dead_pid,int(Time.get_unix_time_from_system()*1000.)-300])
	var short_probe:=SaveStore.new()
	_check(not short_probe.acquire(short_slot,0),"死亡截断 owner 已有 300ms 仍不套用完整格式 250ms")
	# 4. 活 PID 的截断、单 PID 旧格式即使宽限早已过期也绝不回收。
	var live_slot:=core+"/reused_pid.cfg"
	var live_lock:=live_slot+".lock"
	DirAccess.make_dir_absolute(live_lock)
	var live_marker:=live_lock+"/owner.reused"
	var live_raw:="%d\n%d" % [OS.get_process_id(),int(Time.get_unix_time_from_system()*1000.)+7200000]
	_write_file(live_marker,live_raw)
	var guard:=SaveStore.new()
	var proc_pid:=1 if OS.get_name()=="Linux" and guard._has_procfs() else OS.get_process_id()
	_check(guard._pid_state(proc_pid)==SaveStore.ProcessState.LIVE,
		"Unix 非子进程活 PID 只从 procfs 判活",str([OS.get_name(),proc_pid,guard._pid_state(proc_pid)]))
	var modified:=FileAccess.get_modified_time(live_marker)*1000
	guard._untrusted_seen[live_marker]={"at":Time.get_ticks_msec()-SaveStore.UNTRUSTED_LOCK_GRACE_MS-100,
		"sig":live_raw+"|"+str(modified)}
	_check(not guard.acquire(live_slot,0),"存活 PID 的截断/复用标记即使超宽限也保守 BUSY")
	_check(DirAccess.dir_exists_absolute(live_lock) and _text(live_marker)==live_raw,
		"保守 BUSY 不改动活 PID 截断锁原件")
	var legacy_slot:=core+"/legacy_live.cfg"
	var legacy_lock:=legacy_slot+".lock"
	_write_file(legacy_lock,str(OS.get_process_id()))
	_check(not guard.acquire(legacy_slot,0),"旧式单 PID 文件锁的存活 PID 仍保守 BUSY")
	# 5. 无 PID 可核对或畸形内容永不猜测回收，避免写一半的活 owner 被抢。
	var unknown_slot:=core+"/unknown_owner.cfg"
	var unknown_lock:=unknown_slot+".lock"
	DirAccess.make_dir_absolute(unknown_lock)
	_write_file(unknown_lock+"/owner.malformed","truncated\n")
	var unknown_probe:=SaveStore.new()
	_check(not unknown_probe.acquire(unknown_slot,0),"无 PID 的畸形 owner 不被猜测回收")
	# 异常篡改后 release 只承认自己的精确内容，不删除陌生 owner。
	var release_slot:=core+"/foreign_release.cfg"
	var release_store:=SaveStore.new()
	_check(release_store.acquire(release_slot,0),"构造待篡改 owner 的持锁实例")
	var foreign_body:="foreign-owner\n"
	_write_file(release_store._held_owner,foreign_body)
	release_store.release()
	var foreign_files:=_owner_files(release_slot+".lock")
	var foreign_text:=_text(release_slot+".lock/"+foreign_files[0]) if foreign_files.size()==1 else ""
	_check(DirAccess.dir_exists_absolute(release_slot+".lock") and foreign_files.size()==1 \
			and foreign_text==foreign_body \
			and not release_store._held_dir.is_empty(),"release 不删除内容已变的陌生 owner 并保留保守状态")
	if foreign_files.size()==1:DirAccess.remove_absolute(release_slot+".lock/"+foreign_files[0])
	DirAccess.remove_absolute(release_slot+".lock")
	# 6. 同一生活对象跨多次 350ms 手动重试保持服务状态；另一个生活对象不共享计时。
	var persist_slot:=core+"/persistent_retry.cfg"
	var persist_lock:=persist_slot+".lock"
	var persist_marker:=persist_lock+"/owner.truncated"
	var persist_raw:="%d\n%d" % [dead_pid,int(Time.get_unix_time_from_system()*1000.)-300]
	DirAccess.make_dir_absolute(persist_lock)
	_write_file(persist_marker,persist_raw)
	var sim=_new_sim()
	_check(not sim.save_at(persist_slot,0,false,"-",350) and sim.last_save_result==SaveStore.Result.BUSY,
		"首次 350ms 手动重试等待截断锁")
	_check(sim._save_store._untrusted_seen.has(persist_marker),
		"生活对象持久保存服务记录首次单调计时")
	var fresh=_new_sim()
	_check(not fresh._save_store._untrusted_seen.has(persist_marker),
		"另一个生活对象不继承前一份锁计时")
	var first_seen:=int(sim._save_store._untrusted_seen.get(persist_marker,{}).get("at",0))
	_check(not fresh.save_at(persist_slot,0,false,"-",350) and fresh.last_save_result==SaveStore.Result.BUSY,
		"独立生活对象 350ms 重试不因共享状态提前成功")
	_check(int(sim._save_store._untrusted_seen.get(persist_marker,{}).get("at",-1))==first_seen,
		"另一实例重试不改写本实例单调计时")
	_check(not sim.save_at(persist_slot,0,false,"-",350) and sim.last_save_result==SaveStore.Result.BUSY,
		"同一生活对象第二次 350ms 重试继续累计而仍安全 BUSY")
	var elapsed:=Time.get_ticks_msec()-first_seen
	OS.delay_msec(maxi(0,SaveStore.UNTRUSTED_LOCK_GRACE_MS-elapsed+20))
	_check(sim.save_at(persist_slot,0,false,"-",350),
		"同一生活对象累计满 1500ms 后 350ms 重试成功回收并保存")
	_check(_lock_residuals(persist_slot).is_empty(),"持久重试回收后无活动锁残渣",str(_lock_residuals(persist_slot)))

func _core_empty_lock_grace(core:String) -> void:
	var slot:=core+"/empty_lock.cfg"
	var lock_dir:=slot+".lock"
	DirAccess.make_dir_recursive_absolute(lock_dir)
	var contender:=SaveStore.new()
	# 超过旧 1.5 秒空锁门限后仍不得删除：无法区分旧协议 mkdir 后暂停的合法写者与崩溃。
	_check(not contender.acquire(slot,SaveStore.EMPTY_LOCK_GRACE_MS+200),
		"空固定锁目录超过旧 1.5 秒宽限仍不抢占")
	_check(DirAccess.dir_exists_absolute(lock_dir),"空固定锁目录及旧写者窗口保持不变")
	DirAccess.remove_absolute(lock_dir)
	var holder:=SaveStore.new()
	_check(holder.acquire(slot,0),"人工清理夹具后正常建立新锁")
	_check(not contender.acquire(slot,0),"观察者不能抢活新写者锁")
	holder.release()
	_check(_lock_residuals(slot).is_empty(),"正常释放后无活动锁残渣",str(_lock_residuals(slot)))

func _core_process_race(core:String) -> void:
	var slot:=core+"/process_race.cfg"
	var guard:=core+"/process_guard.txt"
	var start:=core+"/process_start.txt"
	var ready_a:=core+"/process_ready_a.txt"
	var ready_b:=core+"/process_ready_b.txt"
	var result_a:=core+"/process_result_a.txt"
	var result_b:=core+"/process_result_b.txt"
	var rounds:=4
	var pid_a:=_spawn_lock_race(slot,"race_a",guard,start,ready_a,result_a,rounds)
	var pid_b:=_spawn_lock_race(slot,"race_b",guard,start,ready_b,result_b,rounds)
	_check(pid_a>0 and pid_b>0,"启动两个真实锁竞争子进程")
	_check(_wait_file(ready_a,8000) and _wait_file(ready_b,8000),"两子进程都到达竞争起点")
	_write_file(start,"go\n")
	var exited:=_wait_exit(pid_a,20000) and _wait_exit(pid_b,20000)
	if not exited:
		if OS.is_process_running(pid_a):OS.kill(pid_a)
		if OS.is_process_running(pid_b):OS.kill(pid_b)
	_check(exited,"真实双进程竞争正常结束")
	var fa:=_fields(result_a)
	var fb:=_fields(result_b)
	_check(not fa.is_empty() and not fb.is_empty(),"两子进程写出结果",str([fa,fb]))
	var successes:=int(fa.get("successes","0"))+int(fb.get("successes","0"))
	var busies:=int(fa.get("busies","0"))+int(fb.get("busies","0"))
	var overlaps:=int(fa.get("overlaps","1"))+int(fb.get("overlaps","1"))
	var releases:=int(fa.get("release_failures","1"))+int(fb.get("release_failures","1"))
	_check(overlaps==0 and releases==0,"跨进程临界区无重叠且全部正确释放",str([fa,fb]))
	_check(successes>=rounds and successes+busies==rounds*2,"每次竞争只有取得锁的一方才进入",str([successes,busies]))
	_check(_lock_residuals(slot).is_empty(),"双进程竞争后无锁或 claim 残渣",str(_lock_residuals(slot)))
	var verify:=SaveStore.new()
	_check(verify.acquire(slot,500),"双进程竞争后槽锁仍可正常取得")
	verify.release()
	_check(_lock_residuals(slot).is_empty(),"验证释放后槽锁清空")

func run_core() -> void:
	var core:=work+"/core"
	DirAccess.make_dir_recursive_absolute(core)
	_core_revision(core)
	_core_saved_ms(core)
	_core_manual_no_swallow(core)
	_core_conflict_recover(core)
	_core_conflict_changed(core)
	_core_bad_slot(core)
	_core_same_second_bad(core)
	_core_locks(core)
	_core_claim_publish_race(core)
	_core_process_race(core)
	_core_reclaim_guard(core)
	_core_untrusted_owner(core)
	_core_empty_lock_grace(core)
	_summary("core")
	quit(0 if failures==0 else 1)

func _frames(count:int) -> void:
	for i in count:await process_frame

func run_unreadable() -> void:
	var target:=str(options.get("file",""))
	var guard:=SaveGuard.new()
	var exists:=FileAccess.file_exists(target)
	_check(exists,"独占文件仍被识别为存在")
	_check(guard.needs_confirmation(target),"不可读指纹要求确认")
	_check(guard.last_reason=="unreadable","确认原因为不可读",guard.last_reason)
	_check(not guard.confirm(target),"不可读时安全拒绝确认覆盖")
	_check(guard.last_reason=="unreadable","拒绝原因为不可读",guard.last_reason)
	var app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	await _frames(2)
	app.set_process(false)
	app.user_save=target
	app.autosave.bind(target)
	app.ui.notice_text=""
	app.sim.done["repair_probe"]=99.0
	app.save_game()
	await _frames(2)
	_check(not app.confirming_save(),"不可读时不弹永远无法确认的覆盖框")
	_check(app.ui.notice_text.contains("读不出") and app.ui.notice_text.contains("没有覆盖"),
		"界面明确提示不可读且未覆盖",app.ui.notice_text)
	app.ui.notice_text=""
	app._write_progress("stale-digest")
	await _frames(2)
	_check(app.ui.notice_text.contains("读不出") and app.ui.notice_text.contains("没有覆盖"),
		"写入竞争时转为不可读仍准确提示且不覆盖",app.ui.notice_text)
	app.queue_free()
	await _frames(2)
	_summary("unreadable")
	quit(0 if failures==0 else 1)
