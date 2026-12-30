extends SceneTree
## 正式场景回归 · snow_save_guard（GLM 独立单）· 雪灯生活误覆盖保护
## 经 app.save_game()/app.load_game()、root.push_input 和场景通知驱动，不直调写盘实现。
##   S1 无档一步保存，不弹框            S6 模态不穿透：按键不入 held、点街不下令不招呼
##   S2 已存未外改再存一步到位          S7 Esc 与「取消」收框且文件不变
##   S3 已读恢复内存再存一步到位        S8 确认时文件被外部改动 → 拒绝、关框、提示、可再询问
##   S4 未读经 Ctrl+S 必弹确认不落盘    S9 明确点「覆盖保存」才写入本会话状态
##   S5 框显示时 Ctrl+S / Enter 不确认  S10 覆盖后一步保存与 load_game 回读
##   S11 已读档留影期间延后手存、阻止读档和挂起写盘，恢复后查轮换与去重
##   S12 新会话未读档留影期间不能借读档绕过确认，恢复后仍可取消或明确覆盖
## 槽位为唯一临时名（时间戳+进程号），不写玩家档 winter_life_1.cfg；结果只写隔离 user://，不写 res://。
## 隔离门禁（同 snow_contact_flow.gd）：实际 user:// 必须落在工程根 game/builds/verify/ 之下。
## 运行示例（仓库根 PowerShell）：
##   $work="$PWD\game\builds\verify\evening23\keep-test"
##   New-Item -ItemType Directory -Force "$work\userdata" | Out-Null
##   $env:APPDATA="$work\userdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_save_guard.log" --script res://tests/snow_save_guard.gd

var slot:=""
var app
var s
var checks:=0
var bad:=0
var untested:=["真实 GPU 留影跨帧、PNG 成败及回调续存，真机挂起和恢复时序（仅人工切换 snapping、模拟通知）","真实窗口焦点、DPI 缩放与系统级键盘（本单为 push_input 合成事件）"]

func verify_dir()->String:
	var user_dir:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()
	if base.ends_with("/"):base=base.substr(0,base.length()-1)
	if not user_dir.begins_with(base+"/"):return ""
	return user_dir

func _initialize():
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2);return
	if verify_dir()=="":
		printerr("ABORT: user:// 未落在工程 game/builds/verify/ 隔离目录，拒绝运行：",OS.get_user_data_dir())
		quit(2);return
	slot="user://snow_save_guard_%d_%d.cfg"%[int(Time.get_unix_time_from_system()),OS.get_process_id()]
	print("隔离 user:// = ",verify_dir());print("测试槽位 = ",slot)
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",label)
	return ok

func section(title:String)->void:
	print("── ",title)

func frames(n:int)->void:
	for i in n:await process_frame

func key(code:Key,down:bool,ctrl:=false)->void:
	var e:=InputEventKey.new()
	e.keycode=code;e.pressed=down;e.ctrl_pressed=ctrl
	root.push_input(e,true)

func tap_key(code:Key,ctrl:=false)->void:
	key(code,true,ctrl);key(code,false,ctrl)

func mbutton(down:bool,pos:Vector2)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.position=pos;e.global_position=pos
	if down:e.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(e,true)

func mclick(pos:Vector2)->void:
	mbutton(true,pos);mbutton(false,pos)

func boot()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save=slot;s=app.sim
	app.ui.motion_off=true;app.art.moments.delay=9999.
	app.tick(0.);app._update_view();app.ui.render()
	await frames(3)

func shutdown()->void:
	app.queue_free();await frames(2);app=null

## 契约：app.save_prompt 为按需创建的独立 CanvasLayer，可见性看 .visible。
func shown()->bool:
	if app==null or not("save_prompt" in app):return false
	var p=app.save_prompt
	return is_instance_valid(p) and p.visible

func btn(title:String)->Button:
	if app==null or not("save_prompt" in app):return null
	var p=app.save_prompt
	if not is_instance_valid(p):return null
	for b in p.find_children("*","Button",true,false):
		if b is Button and b.text==title:return b
	return null

func center(c:Control)->Vector2:
	return c.get_global_transform_with_canvas()*(c.size*.5)

## 槽位档里 done.guard_probe 当前值（-1=无档或被外部改动后非合法档）。
func probe()->float:
	var cfg:=ConfigFile.new()
	return -1. if cfg.load(slot)!=OK else float(cfg.get_value("life","done",{}).get("guard_probe",-1.))

func write_raw(txt:String)->bool:
	var f:=FileAccess.open(slot,FileAccess.WRITE)
	if f==null:return false
	f.store_string(txt);f.close()
	return true

# 三槽次序固定为手动、自动 A、自动 B。独立解析每份档，不用保存器的内存基准代替磁盘。
func disk()->Array:
	var result:=[]
	for suffix in [".cfg",".auto_a.cfg",".auto_b.cfg"]:
		var path:String=slot.get_basename()+suffix
		if not FileAccess.file_exists(path):
			result.append({})
			continue
		var cfg:=ConfigFile.new()
		var digest:=FileAccess.get_sha256(path)
		if cfg.load(path)!=OK or digest.is_empty():
			check(false,"隔离档无法读取 "+path)
			result.append({})
			continue
		var fields:=[cfg.get_value("life","done",{}).get("guard_probe",-1.),
			cfg.get_value("life","selected",-1),cfg.get_value("life","minutes",-1.),
			cfg.get_value("life","days",{}).get("photos",null)]
		result.append({"sha":digest,"rev":cfg.get_value("life","save_rev",0),"fields":fields})
	return result

func live_fields()->Array:
	return [s.done.get("guard_probe",-1.),s.selected,s.minutes,s.days.photos.duplicate(true)]

func unchanged(before:Array,label:String)->void:
	var after:=disk()
	for i in 3:
		check(after[i]==before[i],"%s · %s 摘要、代次和字段不变"%[label,["手动","自动 A","自动 B"][i]])

func one_write(before:Array,index:int,label:String)->Array:
	var after:=disk()
	var rev:=0
	for i in 3:
		rev=maxi(rev,before[i].get("rev",0))
		if i!=index:check(after[i]==before[i],"%s · 旁槽 %d 不变"%[label,i])
	var saved:Dictionary=after[index]
	check(saved.get("sha","")!=before[index].get("sha","") and saved.get("rev",0)==rev+1,
		label+" · 目标摘要变化且最高代次只加一")
	check(saved.get("fields",[])==live_fields(),label+" · 探针、角色、时钟和相册与当前现场一致")
	print(label," · 槽 ",index," ",saved)
	return after

func blocked_load(before:Array,manual:bool)->void:
	var live:=live_fields()
	var loaded:String=app.autosave.loaded
	var pending:bool=app.save_after_photo
	var label:="留影中读手动档" if manual else "留影中继续上次"
	app.load_game(manual)
	check(app.ui.notice_text.contains("正在留影") and live_fields()==live and app.autosave.loaded==loaded,
		label+" · 明确拒绝且未换档")
	check(app.snapping and app.save_after_photo==pending and not shown(),label+" · 不改变待保存请求")
	unchanged(before,label)

# 无头入口不会进入 frame_post_draw。仅模拟拍摄结束时取走一个布尔请求，再走公开保存入口。
func finish_mock_photo()->void:
	app.snapping=false
	var pending:bool=app.save_after_photo
	app.save_after_photo=false
	if pending:app.save_game()

func known_photo()->void:
	section("S11 · 已读手动档、双自动槽与留影保护窗口")
	app.autosave.bind(slot)
	app.load_game(true)
	var before:=disk()
	check(app.autosave.active and app.autosave.loaded==slot and probe()==6.0 and
		before[0].get("fields",[])==live_fields() and before[1].is_empty() and before[2].is_empty(),
		"从 S10 手动档启用独立自动槽，实际读回且两槽均空")
	var writes:=[]
	app.autosave.written.connect(func(ok:bool,_usec:int,changed:bool):writes.append([ok,changed]))
	for i in 2:
		s.done["guard_probe"]=11.0+i
		app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		before=one_write(before,i+1,"挂起预置自动档 %d"%i)
	check(writes==[[true,true],[true,true]],"同一通知在留影前确实能轮写 A、B")
	writes.clear()
	s.done["guard_probe"]=13.0
	s.minutes+=3.
	app.snapping=true
	app.save_game()
	check(app.save_after_photo and not shown(),"已读档手存只登记待保存")
	unchanged(before,"首个手存同步返回")
	tap_key(KEY_S,true)
	blocked_load(before,false)
	for event in [Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_FOCUS_OUT]:
		app.notification(event)
		unchanged(before,"留影中通知 %d"%event)
	await frames(2)
	check(writes.is_empty() and app.snapping and app.save_after_photo and not shown(),
		"留影中无自动写入回执，连续手存请求仍待处理")
	unchanged(before,"留影跨帧")
	s.done["guard_probe"]=14.0
	finish_mock_photo()
	before=one_write(before,0,"人工续存取结束时的现场")
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await frames(2)
	check(not shown() and not app.save_after_photo,"已读档恢复后无确认框、无残留请求")
	unchanged(before,"恢复通知不补写第二次")
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	before=one_write(before,1,"恢复后挂起轮写 A")
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(writes==[[true,true],[true,false]],"恢复后先写一次，同现场再次通知命中去重")
	unchanged(before,"同现场重复通知")
	await shutdown()
	unchanged(before,"同现场退场")

func unread_photo()->void:
	section("S12 · 新会话未读档不能借留影绕过覆盖确认")
	await boot()
	app.autosave.bind(slot)
	var before:=disk()
	check(probe()==14.0 and app.autosave.loaded.is_empty() and not app.save_after_photo,
		"新会话未读 S11 手动档，未继承待保存请求")
	s.done["guard_probe"]=15.0
	s.minutes+=7.
	app.snapping=true
	blocked_load(before,true)
	tap_key(KEY_S,true)
	check(app.save_after_photo and not shown(),"未读档 Ctrl+S 延后询问，不立即弹框")
	unchanged(before,"未读档 Ctrl+S 同步返回")
	app.save_game()
	await frames(2)
	unchanged(before,"未读档重复请求跨帧")
	finish_mock_photo()
	await frames(1)
	check(shown() and not app.save_after_photo,"人工续存仍须确认覆盖")
	unchanged(before,"人工续存等确认")
	tap_key(KEY_ESCAPE)
	await frames(2)
	check(not shown() and not app.save_after_photo,"取消后无残留覆盖请求")
	unchanged(before,"未读档取消后")
	app.save_game()
	await frames(1)
	var b:=btn("覆盖保存")
	if check(shown() and b!=null,"取消后重试仍须明确点覆盖"):
		mclick(center(b))
		before=one_write(before,0,"未读档明确确认")
		await frames(2)
		check(not shown() and not app.save_after_photo,"明确确认后收框")
		unchanged(before,"确认后无重复落盘")

func run()->void:
	section("S0 · 预检")
	await boot()
	check(s.people.size()==5 and not FileAccess.file_exists(slot),"五只就位且独立槽位初始无档")

	section("S1 · 无档一步保存")
	s.done["guard_probe"]=1.0
	app.save_game()
	await frames(2)
	check(not shown() and probe()==1.0,"无档一步保存：不弹框且写入 probe=1")

	section("S2 · 已存未外改再存一步到位")
	s.done["guard_probe"]=2.0
	app.save_game()
	await frames(2)
	check(not shown() and probe()==2.0,"已存未外改：不弹框且覆盖为 probe=2")

	section("S3 · 已读恢复内存再存一步到位")
	s.done["guard_probe"]=9.0
	app.load_game()
	await frames(2)
	check(s.done.get("guard_probe",0.)==2.0 and probe()==2.0,"load_game 真恢复：内存被改 9 后回到磁盘 probe=2，读档不落盘")
	s.done["guard_probe"]=3.0
	app.save_game()
	await frames(2)
	check(not shown() and probe()==3.0,"已读未外改：不弹框且一步写入 probe=3")
	await shutdown()

	section("S4 · 新会话未读 + 已有档：Ctrl+S 投递必弹确认且不落盘")
	await boot()
	s.done["guard_probe"]=5.0
	check(probe()==3.0,"新会话开盘时槽位仍是 S3 档（probe=3）")
	tap_key(KEY_S,true)
	await frames(2)
	check(shown(),"未读已有档：Ctrl+S 触发确认框显示")
	check(app.save_prompt is CanvasLayer,"确认框为独立 CanvasLayer")
	check(btn("取消")!=null and btn("覆盖保存")!=null,"确认框含「取消」与「覆盖保存」两钮")
	check(probe()==3.0,"弹框期间不立即覆盖（probe 仍 3）")

	section("S5 · 框显示时 Ctrl+S / Enter 连点不确认")
	tap_key(KEY_S,true)
	await frames(1)
	check(shown() and probe()==3.0,"Ctrl+S 不确认不落盘")
	tap_key(KEY_ENTER)
	await frames(1)
	check(shown() and probe()==3.0,"Enter 不确认不落盘")

	section("S6 · 确认框模态不穿透")
	if check(shown(),"S6 前提：确认框仍在显示"):
		key(KEY_W,true)
		check(app.held.is_empty(),"模态期按键不入 held")
		key(KEY_W,false)
		var tasks0:int=s.actor().tasks.size()
		mclick(Vector2(640,400))
		await frames(1)
		check(not app.pointing and s.actor().tasks.size()==tasks0,"模态期点击不指向不下令")
		check(app.art.moments.current.is_empty(),"模态期点击不招呼")

	section("S7 · Esc 与「取消」收框且文件不变")
	tap_key(KEY_ESCAPE)
	await frames(1)
	check(not shown() and probe()==3.0,"Esc 取消：框收起文件不变")
	app.save_game()
	await frames(1)
	if check(shown(),"S7 前提：重新弹框"):
		var c:=btn("取消")
		if check(c!=null,"「取消」按钮在框内"):
			mclick(center(c))
			await frames(1)
			check(not shown() and probe()==3.0,"点「取消」收框且文件不变")

	section("S8 · 确认时文件被外部改动 → 拒绝、关框、提示、可再询问")
	app.save_game()
	await frames(1)
	if check(shown(),"S8 前提：弹框"):
		if check(write_raw("external edit keep-me"),"写入外部改动内容"):
			var b:=btn("覆盖保存")
			if check(b!=null,"「覆盖保存」按钮在框内"):
				mclick(center(b))
				await frames(1)
				check(FileAccess.get_file_as_string(slot)=="external edit keep-me","文件已变化时确认被拒绝，外部内容保留")
				check(not shown(),"拒绝覆盖后框已收起")
				check(app.ui.notice_text.contains("存档已变化"),"给出文件变化提示（实际：%s）"%app.ui.notice_text)
	app.save_game()
	await frames(1)
	check(shown(),"拒绝后再次保存可再次询问")
	tap_key(KEY_ESCAPE)
	await frames(1)
	check(not shown() and probe()==-1.,"清理：Esc 收框，盘上仍是外部内容未覆盖")

	section("S9 · 明确点「覆盖保存」才写")
	app.save_game()
	await frames(1)
	if check(shown(),"S9 前提：弹框"):
		var b:=btn("覆盖保存")
		if check(b!=null,"「覆盖保存」按钮在框内"):
			mclick(center(b))
			await frames(1)
			check(probe()==5.0 and not shown(),"明确点覆盖才写入本会话状态（probe=5）并收框")

	section("S10 · 覆盖后一步保存与回读")
	s.done["guard_probe"]=6.0
	app.save_game()
	await frames(2)
	check(not shown() and probe()==6.0,"覆盖后已存未外改再存一步到位（probe=6）")
	s.done["guard_probe"]=7.0
	app.load_game()
	await frames(2)
	check(s.done.get("guard_probe",0.)==6.0,"load_game 真恢复：内存被改 7 后回到磁盘 probe=6")

	await known_photo()
	await unread_photo()
	summary()
	await shutdown()
	quit(1 if bad else 0)

func summary()->void:
	var line:="Save guard: %d checks, %d failures"%[checks,bad]
	print(line)
	print("槽位 = ",slot)
	for item in untested:print("未测项: ",item)
	if bad>0:print("存在疑似真缺陷：失败用例保留，未放宽。")
	var f:=FileAccess.open("user://snow_save_guard_result.txt",FileAccess.WRITE)
	if f:
		f.store_line("%s · %s"%[Time.get_datetime_string_from_system(),line])
		f.store_line("user:// = %s"%OS.get_user_data_dir());f.store_line("槽位 = %s"%slot)
		for item in untested:f.store_line("未测项: "+item)
		f.close()
