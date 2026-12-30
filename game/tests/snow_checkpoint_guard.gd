extends SceneTree
## 雪镇正式入口存档可靠性独立回归 · snow_checkpoint_guard
## 覆盖：标题层正式进入与 welcome 离线登记、从未开局不写文件、双自动槽轮写、
## 重复后台通知只写一份、手动档不被自动覆盖、坏档回退（含毫秒 saved_ms 与
## 秒级 mtime 的确定排序）、0.4.0 缺 saved_ms 同秒坏档、外部并行写冲突
## （自动档与手动档）、误点重新开始未行动不覆盖。
##
## 门禁（后台静音，帧数上限，隔离 APPDATA）：
##   --headless --audio-driver Dummy --path game --script res://tests/snow_checkpoint_guard.gd \
##   --quit-after 800 -- --isolated
## user:// 必须落在 game/builds/verify/checkpoint-guard26/<唯一子目录>/appdata 下。

const LIFE:="res://snow_street/life.tscn"
const SAVE:="user://winter_life_1.cfg"
const AUTO_A:="user://winter_life_1.auto_a.cfg"
const AUTO_B:="user://winter_life_1.auto_b.cfg"
const PT:=preload("res://snow_street/playtest.gd")
const Store:=preload("res://snow_street/save_store.gd")
const Transfer:=preload("res://snow_street/save_transfer.gd")
const DRIVE:=6.0	# > BETWEEN(3)：每次进度变化后一次 tick 轮询 + 间隔兜底必落一次盘
const PERIOD:=26.0	# > EVERY(25)：验证无变化时的周期 flush 只去重不写第二份

var checks:=0
var bad:=0
var app
var untested:Array[String]=[]

class ReadProbe:
	extends "res://snow_street/life_state.gd"
	var target:=""
	var calls:=0
	var entered:=false

	func _init(rects:Array)->void:
		super(rects)

	func read_at(path:String)->bool:
		var ok:=super.read_at(path)
		calls+=1
		var other:=SaveStore.new()
		if other.acquire(target):
			entered=true
			other.release()
		return ok

class WatchProbe:
	extends "res://snow_street/winter_checkpoint.gd"
	var watches:=0
	var entered:=false

	func _watch_locked(state:Dictionary)->void:
		watches+=1
		var other:=SaveStore.new()
		if other.acquire(slot):
			entered=true
			other.release()
		super._watch_locked(state)

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var ud:String=OS.get_user_data_dir().replace("\\","/").to_lower()
	var root:String=ProjectSettings.globalize_path("res://builds/verify/checkpoint-guard26").replace("\\","/").to_lower()
	if root.ends_with("/"):root=root.substr(0,root.length()-1)
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not "--isolated" in flags or not ud.begins_with(root+"/") \
			or not ud.contains("/builds/verify/checkpoint-guard26/"):
		printerr("ABORT: 只允许后台静音隔离运行，且 user:// 必须在 game/builds/verify/checkpoint-guard26/ 下，实际为 ",OS.get_user_data_dir())
		quit(2)
		return
	print("CHECKPOINT_GUARD user:// = ",OS.get_user_data_dir())
	run.call_deferred()

func check(ok:bool,label:String,detail:="")->bool:
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",label,"" if detail=="" else "  实际: "+detail)
	return ok

func section(title:String)->void:
	print("── ",title)

func frames(n:int)->void:
	for i in n:await process_frame

func text(path:String)->String:
	return FileAccess.get_file_as_string(path)

func probe(path:String)->Dictionary:
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK:return {}
	var d:Variant=cfg.get_value("life","done",{})
	var ms:Variant=cfg.get_value("life","saved_ms",0)
	return {"probe":d.get("guard_probe",-1.) if d is Dictionary else -1.,
		"ms":ms if ms is int else 0,"text":FileAccess.get_file_as_string(path)}

func files()->String:
	return str([FileAccess.file_exists(SAVE),FileAccess.file_exists(AUTO_A),FileAccess.file_exists(AUTO_B)])

func no_parts()->bool:
	var pid:=str(OS.get_process_id())
	for part in [SAVE+".part",SAVE+".part."+pid,AUTO_A+".part."+pid,AUTO_B+".part."+pid]:
		if FileAccess.file_exists(part):return false
	for lock in [SAVE+".lock",AUTO_A+".lock",AUTO_B+".lock"]:
		if FileAccess.file_exists(lock) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(lock)):return false
	return true

func set_probe(value:float)->void:
	# guard_probe 写进真实的 sim.done，_progress 哈希随之变化，走真实检测链路。
	app.sim.done["guard_probe"]=value
	app.autosave.tick(app,0.55)

func progress_to(value:float)->void:
	# 先给一次 tick 机会（首存立即落盘），再驱动一段真实 _process，让间隔/轮询链路完成其余写入。
	set_probe(value)
	drive(DRIVE)

func drive(seconds:float)->void:
	var step:=0.4
	var left:=seconds
	while left>0.0001:
		var dt:=minf(step,left)
		app._process(dt)
		left-=dt

func notify(what:int)->void:
	app.notification(what)

func write_file(path:String,body:String)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(body)
	f.close()

## 坏档文本：version=99 保证 read_at 失败；saved_ms 取当前毫秒，
## _date 在 ±10 秒内优先 saved_ms，使坏档确定排在所有好档之前（秒级 mtime 会取整抖动）。
func corrupt_body()->String:
	return "[life]\n\nversion=99\n\nsaved_ms=%d\n"%[int(Time.get_unix_time_from_system()*1000.)]

func corrupt_no_ms_body()->String:
	return "[life]\n\nversion=2\n\nshop_plan=2\n"

func write_old_and_bad(old_path:String,old_cfg:ConfigFile,bad_path:String,bad_body:String)->bool:
	for attempt in 4:
		var frac:=fmod(Time.get_unix_time_from_system(),1.0)
		if frac>.2:OS.delay_msec(int((1.-frac)*1000.)+20)
		if old_cfg.save(old_path)!=OK:return false
		write_file(bad_path,bad_body)
		if FileAccess.get_modified_time(old_path)==FileAccess.get_modified_time(bad_path):return true
	return false

func backup_notices()->void:
	app.ui.notice_text=""

func flush_once()->bool:
	var before:String=text(AUTO_A)+"|"+text(AUTO_B)
	var ok:bool=app.autosave.flush(app)
	return ok and before!=text(AUTO_A)+"|"+text(AUTO_B)

func wipe()->void:
	var pid:=str(OS.get_process_id())
	for p in [SAVE,AUTO_A,AUTO_B,SAVE+".part",AUTO_A+".part."+pid,AUTO_B+".part."+pid,
			SAVE+".new",PT.PLAYER,PT.PLAYER+".new",PT.METRICS,PT.METRICS+".new",PT.STOPPED]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func title_button(which:String)->Button:
	if app==null or not is_instance_valid(app) or not app.title.active:return null
	var b:Variant=app.title.panel.get(which)
	return b if b is Button else null

func boot()->void:
	# 走引擎换场景链路，life._ready 的 regular_start 为真：绑定正式自动存档并打开标题层。
	if change_scene_to_file(LIFE)!=OK:
		printerr("ABORT: change_scene_to_file 失败")
		quit(3)
		return
	for i in 10:
		await process_frame
		if current_scene!=null:break
	app=current_scene
	app.set_process(false)
	app.ui.motion_off=true
	app.art.moments.delay=9999.
	app.tick(0.)
	app._update_view()
	app.ui.render()
	await frames(2)

func shutdown()->void:
	if app==null:return
	var old=app
	app=null
	old.queue_free()
	await frames(3)
	current_scene=null

## 点「开始故事」。有自动档时第一次点击只进入「确定重新开始」确认态，需再点一次。
func start_story()->void:
	var b:=title_button("start")
	if b==null:return
	b.pressed.emit()
	await frames(2)
	if app.title.active:
		b=title_button("start")
		if b:b.pressed.emit()
		await frames(2)

## 在 welcome 面板点 enter 真实完成离线登记（不分享）。
func register()->void:
	if not app.welcome.active:return
	app.welcome.panel.opt.button_pressed=false
	app.welcome.panel.edit.text="护档员"
	app.welcome.panel.enter.pressed.emit()
	await frames(2)

func summary()->void:
	print("Snow checkpoint guard: %d checks, %d failures"%[checks,bad])
	for item in untested:
		print("UNTESTED ",item)
	var f:=FileAccess.open("user://snow_checkpoint_guard_result.txt",FileAccess.WRITE)
	if f:
		f.store_line("%s · %d checks, %d failures"%[Time.get_datetime_string_from_system(),checks,bad])
		f.store_line("user:// = %s"%OS.get_user_data_dir())
		for item in untested:
			f.store_line("UNTESTED "+item)
		f.close()

func locked_reads()->void:
	var reader:=ReadProbe.new(app.district.get_meta("paths"))
	reader.target=SAVE
	var game:={"user_save":SAVE,"sim":reader}
	var cp:=WatchProbe.new()
	var other:=Store.new()
	var transfer:=Transfer.new()
	cp.bind(SAVE)
	check(not cp.read(game) and reader.calls==0 and no_parts(),"无档正常失败并放锁")
	check(app.sim.save_at(SAVE),"准备手动档")
	var expected:=transfer.fingerprints(SAVE)
	var known:=cp._known.duplicate()
	check(other.acquire(SAVE),"另一窗口持有槽锁")
	check(not other.acquire(SAVE) and not cp.read(game) and not cp.read(game,true,expected),"重入和两种读取不能抢锁")
	check(reader.calls==0 and cp._known==known,"占用时不读现场也不更换基准")
	other.release()
	var pending:=ProjectSettings.globalize_path(SAVE+Store.RESTORE_SUFFIX)
	check(DirAccess.make_dir_absolute(pending)==OK,"建立未决记录")
	check(not cp.read(game,true,expected) and reader.calls==0,"未决期间拒绝读取")
	check(DirAccess.remove_absolute(pending)==OK,"移除本次空夹具")
	for path:String in [AUTO_A,AUTO_B,SAVE]:
		var body:=text(SAVE)
		write_file(path,corrupt_body())
		check(not cp.read(game,true,expected) and cp._known==known and reader.calls==0,"预期变化不读不认领 "+path)
		if path==SAVE:write_file(SAVE,body)
		else:DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var watches:=cp.watches
	check(cp.read(game,true,expected) and cp._known[SAVE]==expected.manual,"恢复读取与安装指纹一致")
	check(cp.read(game,true) and cp.read(game),"指定手动和常规继续共用锁")
	check(not reader.entered and not cp.entered and cp.watches==watches+3 and reader.calls==3,"读取返回与采集基准期间另一窗口均无法进入")
	check(other.acquire(SAVE),"读取完成已放锁")
	other.release()
	var independent:=WatchProbe.new()
	check(independent.read(game) and independent.loaded==SAVE and independent.slot.is_empty() and not reader.entered,"独立读取锁住手动档且不绑定自动槽")
	check(app.sim.save_at(AUTO_A,int(Time.get_unix_time_from_system()*1000.)+1000),"准备较新自动档")
	check(cp.read(game) and cp.loaded==AUTO_A and not reader.entered and not cp.entered,"自动优先读取也在手动槽锁内")

func locked_writes()->void:
	var cp=app.autosave
	var other:=Store.new()
	cp.bind(SAVE)
	check(cp.read(app,true),"读取待并行替换的手动档")
	var observed:=Store.fingerprint(SAVE)
	var original:=text(SAVE)
	write_file(SAVE,corrupt_body())
	app.save_guard.mark_current(SAVE)
	cp.begin(app,false)
	check(cp._known[SAVE]==observed and app.save_guard.needs_confirmation(SAVE),"读锁释放后 mark_current 不吞掉外来手动档")
	app.save_guard.cancel()
	write_file(SAVE,original)
	app.sim.done["guard_probe"]=71.
	check(app.sim.save_at(SAVE,0,false,observed,0,Callable(cp,"prepare_save")),"手动写入产生锁内回执")
	var committed:=Store.fingerprint(SAVE)
	write_file(SAVE,original)
	app.save_guard.mark_current(SAVE)
	check(not cp.manual_saved(SAVE) and cp._known[SAVE]==committed and app.save_guard.needs_confirmation(SAVE),"提交后外来手动档不成为已确认版本")
	app.save_guard.cancel()
	check(not cp.manual_saved(SAVE) and cp._known[SAVE]==committed,"不能重复消费回执")
	check(cp.read(app,true),"重新接管手动档")
	cp.begin(app,false)
	check(cp.flush(app),"建立去重现场")
	check(other.acquire(SAVE),"另一窗口占用去重现场")
	check(not cp.flush(app),"去重也要取得槽锁")
	other.release()
	check(cp.flush(app),"解除占用后现场仍可核实")
	var next:String=cp._next
	var seen:={}
	app.sim.done["guard_probe"]=72.
	cp.written.connect(func(ok:bool,_usec:int,changed:bool):
		if ok and changed and other.acquire(SAVE):
			seen.digest=Store.fingerprint(next)
			write_file(next,corrupt_body())
			other.release()
	,CONNECT_ONE_SHOT)
	check(cp.flush(app) and seen.has("digest"),"写后回调能模拟另一窗口立即换档")
	var external:=text(next)
	check(cp._known[next]==seen.get("digest") and cp._known[next]!=Store.fingerprint(next),"写后基准只认提交内容")
	check(not cp.flush(app) and text(next)==external,"换档后去重仍报冲突且保留外来原件")

func run()->void:
	wipe()

	section("A · 正式入口与从未开局不写文件")
	await boot()
	check(app.user_save==SAVE,"正式入口使用默认手动档",app.user_save)
	check(app.title.active,"正式进入先到独立标题层")
	check(not app.autosave.active,"标题层期间自动存档未激活")
	check(not app.autosave.available(SAVE),"无档时 available 为假")
	check(not title_button("resume").is_visible_in_tree(),"无档不显示继续上次")
	check(not title_button("manual").is_visible_in_tree(),"无档不显示读手动存档")
	check(files()=="[false, false, false]","进标题层时无手动档与自动档",files())
	drive(28.0)
	notify(Node.NOTIFICATION_APPLICATION_PAUSED)
	notify(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	notify(Node.NOTIFICATION_APPLICATION_PAUSED)
	notify(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(2)
	check(files()=="[false, false, false]","从未开局（含重复挂起/切后台）不写任何存档",files())
	check(no_parts(),"从未开局无临时档残留")

	section("B · 正式进入、离线登记与双自动槽轮写")
	await start_story()
	check(app.welcome.active,"初次启动出现登记卡")
	check(files()=="[false, false, false]","登记前不写档",files())
	await register()
	check(not app.title.active and not app.welcome.active,"点开始并登记后进入游戏")
	check(not app.stats.ask and not app.stats.allowed,"enter 完成离线登记，不再追问且未开启分享")
	check(FileAccess.file_exists(PT.PLAYER),"登记身份写入隔离本机")
	check(files()=="[false, false, false]","登记本身不写存档",files())
	check(app.autosave.active and app.autosave.slot==SAVE,"自动存档绑定默认手动档位",app.autosave.slot)
	check(app.autosave.auto_paths==[AUTO_A,AUTO_B],"自动槽为 auto_a / auto_b 两个固定槽",str(app.autosave.auto_paths))
	check(app.sim.days.tale.key=="paper","新故事从纸条款开始",app.sim.days.tale.key)
	app.sim.pace=0.	# 冻结世界时钟：autosave.tick 仍吃真实 dt，排除闲时系统对进度哈希的噪声
	var slot_a:=AUTO_A
	progress_to(1.0)
	check(probe(slot_a).has("probe") and probe(slot_a).probe==1.0,"首次自动写落在 auto_a",str(probe(slot_a).get("probe")))
	check(files()=="[false, true, false]","首次自动写不写手动档",files())
	check(app.autosave._next==AUTO_B,"写入后轮换到 auto_b",app.autosave._next)
	var first_ms:=int(probe(slot_a).get("ms",0))
	progress_to(2.0)
	check(probe(AUTO_B).has("probe") and probe(AUTO_B).probe==2.0,"第二次自动写落在 auto_b",str(probe(AUTO_B).get("probe")))
	check(int(probe(AUTO_B).get("ms",0))>first_ms,"两次自动写 saved_ms 递增")
	check(files()=="[false, true, true]","两次轮写后手动档仍为空",files())
	progress_to(3.0)
	check(probe(slot_a).get("probe")==3.0,"第三次自动写回到 auto_a，两槽轮换闭环",str(probe(slot_a).get("probe")))
	check(probe(AUTO_B).get("probe")==2.0,"上一槽保留前一次进度",str(probe(AUTO_B).get("probe")))
	var keep_a:=text(AUTO_A)
	var keep_b:=text(AUTO_B)
	drive(PERIOD)
	check(text(AUTO_A)==keep_a and text(AUTO_B)==keep_b,"无进度变化的周期 flush 去重，不写第二份")

	section("C · 只切后台一次：多通知只保留一份自动档")
	app.sim.done["guard_probe"]=4.0	# 只改真实进度，不经 tick，留待通知路径落盘
	var a_before:=text(AUTO_A)
	var b_before:=text(AUTO_B)
	var target:String=app.autosave._next
	backup_notices()
	notify(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	notify(Node.NOTIFICATION_APPLICATION_PAUSED)
	notify(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	notify(Node.NOTIFICATION_APPLICATION_PAUSED)
	await frames(2)
	var changed:int=int(text(AUTO_A)!=a_before)+int(text(AUTO_B)!=b_before)
	check(changed==1,"一次后台切出只更新一个自动槽","changed=%d"%changed)
	check((AUTO_A if text(AUTO_A)!=a_before else AUTO_B)==target,"本次后台写的是轮换队首槽",target)
	check(app.autosave._next==(AUTO_B if target==AUTO_A else AUTO_A),"写入后轮换到另一槽",app.autosave._next)
	check(text(AUTO_A)!=text(AUTO_B),"两槽内容仍不同，另一槽保留上轮进度")
	var same_a:=text(AUTO_A)
	var same_b:=text(AUTO_B)
	notify(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	notify(Node.NOTIFICATION_APPLICATION_PAUSED)
	await frames(2)
	check(text(AUTO_A)==same_a and text(AUTO_B)==same_b,"同一时刻重复后台通知不再写第二份")

	section("D · 手动档不被自动覆盖")
	app.save_game()
	await frames(2)
	check(FileAccess.file_exists(SAVE),"手动保存落盘")
	check(probe(SAVE).get("probe")==4.0,"手动档保存的是当前进度",str(probe(SAVE).get("probe")))
	check(not app.save_guard.needs_confirmation(SAVE),"手动保存后 save_guard 记录当前档")
	var manual_text:=text(SAVE)
	progress_to(5.0)
	check(probe(AUTO_A).get("probe")==5.0 or probe(AUTO_B).get("probe")==5.0,"自动槽继续写新进度 5")
	check(text(SAVE)==manual_text,"自动保存不覆盖手动档内容")
	notify(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(2)
	check(text(SAVE)==manual_text,"切后台自动保存也不覆盖手动档")
	check(probe(SAVE).get("probe")==4.0,"手动档仍保留进度 4",str(probe(SAVE).get("probe")))

	section("E · 坏档回退（真实读档，先试最近一次）")
	# 弄坏最新自动槽（auto_a，进度 5）。坏档自带 saved_ms，确定排在最前，读档必先失败再回退。
	var bad_slot:=AUTO_A
	var bad_text:=corrupt_body()
	write_file(bad_slot,bad_text)
	backup_notices()
	app.load_game()	# 无返回值：先调用，再按状态判断
	await frames(2)
	check(app.autosave.loaded==SAVE,"坏自动槽被跳过，回退到手动档",app.autosave.loaded)
	check(app.autosave.recovered,"报告坏档回退 recovered=true")
	check(app.autosave._bad.has(bad_slot),"坏档记入 _bad",str(app.autosave._bad.keys()))
	check(text(bad_slot)==bad_text,"坏档原件未被删除或改写")
	check(app.ui.notice_text.contains("最近的存档打不开，已接上前一次的进度"),"回退给出明确通知",app.ui.notice_text)
	check(app.sim.done.get("guard_probe",-1.)==4.0,"回退后生活进度来自手动档",str(app.sim.done.get("guard_probe",-1.)))
	progress_to(6.0)
	check(probe(AUTO_B).get("probe")==6.0,"后续自动保存写到健康槽 auto_b",str(probe(AUTO_B).get("probe")))
	check(text(bad_slot)==bad_text,"坏槽不再被写入")
	check(app.autosave._next==AUTO_B and app.autosave._bad.has(bad_slot),"坏槽被排除在轮写外",app.autosave._next)
	# 手动档损坏：最近的好自动档（auto_b，进度 6）接管。
	var manual_keep:=text(SAVE)
	var broken_manual:=corrupt_body()
	write_file(SAVE,broken_manual)
	backup_notices()
	app.load_game()
	await frames(2)
	check(app.autosave.loaded==AUTO_B,"手动档损坏时回退到健康自动档",app.autosave.loaded)
	check(app.autosave.recovered,"手动档损坏同样报告 recovered=true")
	check(text(SAVE)==broken_manual,"损坏的手动档未被覆盖")
	check(app.ui.notice_text.contains("最近的存档打不开，已接上前一次的进度"),"回退通知可见",app.ui.notice_text)
	check(app.sim.done.get("guard_probe",-1.)==6.0,"接上的是自动档进度 6",str(app.sim.done.get("guard_probe",-1.)))
	write_file(SAVE,manual_keep)
	check(not app.autosave.manual_saved(SAVE),"人工放回文件不能冒充手动写入回执")
	app.load_game()

	section("F · 外部并行修改后拒绝写")
	var target2:String=app.autosave._next
	var healthy_before_conflict:=text(target2)
	check(not app.autosave._bad.has(target2),"自动保存目标槽不在坏档名单",target2)
	var ext:="[life]\nversion=2\nshop_plan=2\nsaved_ms=9999999999999\n"
	write_file(target2,ext)
	var other_slot:=AUTO_B if target2==AUTO_A else AUTO_A
	var other_keep:=text(other_slot)
	var manual_snapshot:=text(SAVE)
	backup_notices()
	progress_to(7.0)
	check(text(target2)==ext,"外部并行修改后自动保存拒绝写（目标文件原样）")
	check(app.autosave.error.contains("另一份进度有变动，自动保存已暂停"),"给出并行修改拒绝提示",app.autosave.error)
	check(app.ui.notice_text.contains("另一份进度有变动，自动保存已暂停"),"提示通过场景内通知可见",app.ui.notice_text)
	check(no_parts(),"拒绝写后无临时档残留")
	check(text(other_slot)==other_keep and text(SAVE)==manual_snapshot,"拒绝写不影响其他槽与手动档")
	# 手动档被外部改动：先弹确认，确认前指纹再变则拒绝覆盖。
	var ext_manual:="[life]\nversion=2\nshop_plan=2\nsaved_ms=9999999999998\n"
	write_file(SAVE,ext_manual)
	backup_notices()
	app.save_game()
	await frames(2)
	check(app.confirming_save(),"手动档被外部改动后保存弹出确认")
	check(text(SAVE)==ext_manual,"未确认前手动档不被覆盖")
	var ext_twice:="[life]\nversion=2\nshop_plan=2\nsaved_ms=9999999999997\n"
	write_file(SAVE,ext_twice)
	app._confirm_save()
	await frames(2)
	check(text(SAVE)==ext_twice,"确认时指纹再次变化则拒绝覆盖",text(SAVE))
	check(app.ui.notice_text.contains("存档已变化，这次没有覆盖"),"拒绝覆盖有明确提示",app.ui.notice_text)
	write_file(SAVE,manual_snapshot)
	check(not app.autosave.manual_saved(SAVE),"无回执时不确认外来自动档")

	section("F2 · 重开不能用双坏槽轮写")
	await shutdown()
	await boot()
	await start_story()
	check(not app.title.active and app.tale.prior_save,"有旧档仍能确认重开故事")
	app.sim.pace=1.
	app.tale.choose()
	await frames(1)
	check(not app.tale.prior_save and not app.autosave.flush(app),"翻页后没有健康槽时保留原件")
	check(app.autosave.error.contains("保存") and text(target2)==ext and text(other_slot)==other_keep and text(SAVE)==manual_snapshot,"双坏槽明确请手动保存且三份原件不变")
	await shutdown()
	# F 破坏了仅剩的健康槽。把同一份夹具还原，再单验重开确认与首张纸条的保护期。
	write_file(target2,healthy_before_conflict)
	section("G · 重开误点未行动不覆盖")
	var g_manual:=text(SAVE)
	var g_a:=text(AUTO_A)
	var g_b:=text(AUTO_B)
	await boot()
	check(app.title.active and app.autosave.available(SAVE),"有档重开先进标题层且识别已有进度")
	check(title_button("resume").is_visible_in_tree(),"有档时显示继续上次")
	check(title_button("manual").is_visible_in_tree(),"手动档与自动档齐备时显示读手动存档")
	app.title._choose(true)
	var blocker:=Store.new()
	check(blocker.acquire(SAVE),"选回故事家庭前由另一窗口持锁")
	app.title._choose(false)
	check(app.autosave._known.is_empty() and app.autosave._next.is_empty(),"选家庭占用时不沿用日常基准")
	title_button("start").pressed.emit()
	check(app.title.active and not app.autosave.active and app.title.panel.warning.text.contains("重试"),"重试仍被占用时留在封面")
	check(text(SAVE)==g_manual and text(AUTO_A)==g_a and text(AUTO_B)==g_b,"占用不改三份原件")
	blocker.release()
	await start_story()
	check(not app.title.active,"确认后真正重新开始")
	check(app.autosave._known.size()==3 and app.autosave._next in [AUTO_A,AUTO_B],"解锁重试重建三档基准和轮换目标")
	check(app.tale.prior_save,"已有存档时新故事标记 prior_save=true")
	check(app.sim.days.tale.key=="paper" and app.autosave.active,"误点重新开始进入纸条款且自动存档激活")
	check(app.autosave._fresh,"重开标记为 fresh")
	backup_notices()
	drive(30.0)
	notify(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(2)
	check(text(AUTO_A)==g_a and text(AUTO_B)==g_b,"重开后未翻第一张纸条，计时与切后台都不覆盖自动档")
	check(text(SAVE)==g_manual,"重开后未行动不覆盖手动档")
	check(app.autosave.flush(app)==false,"显式 flush 在 fresh+prior_save+paper 下被拒")
	check(text(AUTO_A)==g_a and text(AUTO_B)==g_b,"显式 flush 也不覆盖自动档")
	check(app.tale.prior_save,"未行动期间 prior_save 保持为真")
	app.sim.pace=1.	# choose 要求 pace>0：真实翻过第一张纸条
	app.tale.choose()	# 纸条款第一动作「抬头答应一声」
	await frames(1)
	check(not app.tale.prior_save,"翻过第一张纸条后 prior_save 清除")
	check(flush_once(),"行动后自动保存恢复写盘")
	check(text(target2)!=healthy_before_conflict and text(other_slot)==other_keep,"行动后仅轮写恢复的健康格")
	check(text(SAVE)==g_manual,"行动后自动保存仍不覆盖手动档")

	section("H · 0.4.0 缺 saved_ms 与同秒坏档")
	await shutdown()
	wipe()
	await boot()
	app.sim.pace=0.
	var old_manual:ConfigFile=app.sim.snapshot()
	old_manual.set_value("life","done",{"guard_probe":41.0})
	var bad_old:=corrupt_no_ms_body()
	check(write_old_and_bad(SAVE,old_manual,AUTO_A,bad_old),"构造同秒 0.4.0 手动旧档与缺 saved_ms 坏自动档")
	check(app.autosave._date(SAVE)>app.autosave._date(AUTO_A),"同秒合法 0.4.0 手动旧档排序高于损坏档",
		"old=%d bad=%d"%[app.autosave._date(SAVE),app.autosave._date(AUTO_A)])
	backup_notices()
	app.title.panel.resume.pressed.emit()
	await frames(2)
	if app.welcome.active:
		await register()
	check(not app.title.active and app.autosave.loaded==SAVE,"旧手动档经真实继续入口恢复",app.autosave.loaded)
	check(app.sim.done.get("guard_probe",-1.)==41.0,"恢复旧手动档的数据",str(app.sim.done.get("guard_probe")))
	check(text(AUTO_A)==bad_old,"同秒坏自动档原件未被改写")

	# 只有旧自动档 B 与同秒坏 A：先选 B，再让下一次自动写修复 A，保留 B 作备份。
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var old_auto:ConfigFile=app.sim.snapshot()
	old_auto.set_value("life","done",{"guard_probe":42.0})
	check(write_old_and_bad(AUTO_B,old_auto,AUTO_A,bad_old),"构造同秒 0.4.0 自动 B 与缺 saved_ms 坏 A")
	var old_b_bytes:=text(AUTO_B)
	backup_notices()
	app.autosave._watch()
	app.load_game()
	await frames(2)
	check(app.autosave.loaded==AUTO_B and app.sim.done.get("guard_probe",-1.)==42.0,
		"同秒自动槽坏 A 不挡旧 B 恢复",app.autosave.loaded)
	check(app.autosave._next==AUTO_A,"坏 A 的原位为下一次自动写目标，健康 B 留作备份",app.autosave._next)
	progress_to(43.0)
	check(probe(AUTO_A).get("probe")==43.0 and probe(AUTO_B).get("probe")==42.0,
		"下一次自动写修复坏 A 且不覆盖旧 B 备份",str([probe(AUTO_A).get("probe"),probe(AUTO_B).get("probe")]))
	check(text(AUTO_B)==old_b_bytes,"旧 0.4.0 自动备份字节保持不变")

	# 带 saved_ms 的最新坏档仍先尝试再回退，随后不再向坏槽写。
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var old_auto2:ConfigFile=app.sim.snapshot()
	old_auto2.set_value("life","done",{"guard_probe":44.0})
	check(old_auto2.save(AUTO_B)==OK,"写入旧自动备份 44")
	var newest_bad:=corrupt_body()
	write_file(AUTO_A,newest_bad)
	backup_notices()
	app.autosave._watch()
	app.load_game()
	await frames(2)
	check(app.autosave.loaded==AUTO_B and app.autosave.recovered,"带毫秒坏 A 回退到旧自动 B")
	check(app.autosave._bad.has(AUTO_A),"回退后坏 A 被记入 _bad")
	progress_to(45.0)
	check(probe(AUTO_B).get("probe")==45.0 and text(AUTO_A)==newest_bad,
		"回退后写入健康 B，坏 A 原样留作排查")

	section("I · 同槽读写与恢复基准")
	wipe()
	locked_reads()
	locked_writes()
	section("Z · 收尾")
	check(no_parts(),"无临时档残留")
	await shutdown()
	summary()
	quit(1 if bad else 0)
