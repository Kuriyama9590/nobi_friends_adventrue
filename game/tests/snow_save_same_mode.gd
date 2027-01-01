extends SceneTree
## 第 38 项。仅在空白副本中用两份独立合成的同模式进度测试，会话指纹不代表户号。
const Life=preload("res://snow_street/life.tscn")
const State=preload("res://snow_street/life_state.gd")
const Transfer=preload("res://snow_street/save_transfer.gd")
var checks:=0
var failures:=0

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()+"/"
	var home:=OS.get_environment("APPDATA").replace("\\","/").to_lower()
	var user:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or "--isolated" not in OS.get_cmdline_user_args() or not home.begins_with(base) \
			or not home.ends_with("/appdata") or not user.begins_with(home+"/") \
			or home!=OS.get_environment("LOCALAPPDATA").replace("\\","/").to_lower() \
			or not DirAccess.get_files_at("user://").is_empty():
		printerr("需要空白隔离用户目录与无头静音环境")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)
	return ok

func family(g,daily:bool)->void:
	var mode:="daily" if daily else "story"
	print("MODE ",mode)
	g.title.story_path="user://fixture.cfg"
	g.title.daily_path="user://fixture.daily.cfg"
	var path:String=g.title.daily_path if daily else g.title.story_path
	g.user_save=path
	var cp=g.autosave
	cp.bind(path,daily)
	if daily:g.tale.begin_daily()
	else:g.tale.begin()
	cp.begin(g,true)
	g.save_game()
	var original:=FileAccess.get_file_as_bytes(path)
	if not check(cp._enforce_family and not original.is_empty(),"正式槽收据生效"):return
	var tx:=Transfer.new()
	tx.world_paths=g.district.get_meta("paths")
	var peer:=State.new(g.district.get_meta("paths"))
	if daily:
		peer.days.tale.key=State.Days.Tale.DAILY
		peer.days.first_christmas=false
		peer.days.purse.unlock()
	peer.minutes=785.
	peer.bag.money=73
	var external:=peer.snapshot()
	var other:=external.encode_to_text().to_utf8_buffer()
	if not check(not tx.decode_and_validate(other,mode).is_empty(),"同模式完整夹具可导入，无代次和毫秒字段"):return
	for i in 2:
		g.sim.minutes+=1.
		if not check(cp.flush(g),"正常轮写 "+str(i)):return
	var replaced:String=cp._next
	var healthy:String=cp._other(replaced)
	if not check(external.save(replaced)==OK,"进行中替换下一自动格"):return
	var keep:=FileAccess.get_file_as_bytes(replaced)
	g.sim.minutes+=1.
	check(not cp.flush(g) and "变动" in cp.error,"首次写入发现冲突")
	g.save_game()
	check(cp.error.is_empty() and cp._next==healthy and FileAccess.get_file_as_bytes(path)!=original,"手动保存仍可写，改走健康格")
	for i in 3:
		var before:=FileAccess.get_sha256(healthy)
		g.sim.minutes+=1.
		check(cp.flush(g) and FileAccess.get_sha256(healthy)!=before,"第 %d 轮推进健康格"%(i+1))
		check(FileAccess.get_file_as_bytes(replaced)==keep,"第 %d 轮逐字节保留外来格"%(i+1))

	# 重新预览时最新候选与现场收据可能分属两格。撤回会使用 current.bytes。
	g.open_save_desk()
	var desk=g.save_desk
	if not check(desk._usable and desk.current.sha256==cp._last_file,"进入备份页时现场已核实"):return
	var scene:PackedByteArray=desk.current.bytes
	var alternate:String=cp._other(cp._last_path)
	external.set_value("life","save_rev",cp._revision_floor+10)
	external.set_value("life","saved_ms",cp._stamp)
	if not check(external.save(alternate)==OK,"同毫秒、更高代次的另一份完整进度替换非现场格"):return
	var changed:Dictionary=tx.fingerprints(path)
	desk._home()
	print("REFRESH usable=",desk._usable," candidate=",desk.current.source," coins=",desk.local.coins," scene_match=",desk.current.bytes==scene)
	check(not desk._usable or desk.current.bytes==scene,"刷新不能凭另一格收据授权外来撤回目标")
	desk._preview(original,"","手动备份")
	desk._restore()
	check(tx.fingerprints(path)==changed and desk.visible,"撤回目标与现场不符时拒绝替换三格")
	if desk.visible:desk.close()

	# 有明确预览指纹的导入、撤回仍须可用，外部写入不能挟带进事务。
	var prior:Dictionary=tx.fingerprints(path)
	check(tx.safe_write_bytes(mode,path,other,"",prior),"明确选中的同模式换机档允许安装")
	var backup:String=tx.last_metadata.backup_dir
	for key in ["manual","auto_a","auto_b"]:
		check(Transfer.SaveStore.fingerprint(backup+"/"+key+".cfg")==prior[key],"换机前备份保留 "+key)
	var installed:Dictionary=tx.fingerprints(path)
	check(installed.manual==Transfer.sha256_hex(other) and cp.read(g,true,installed) and g.sim.bag.money==73,"原字节安装并回读")
	check(not tx.safe_write_bytes(mode,path,scene,"",prior) and tx.fingerprints(path)==installed,"旧预览不能撤回已变化的本机进度")
	check(tx.safe_write_bytes(mode,path,scene,"",installed) and FileAccess.get_file_as_bytes(path)==scene,"核对安装后指纹，撤回回到现场原字节")
	check(cp.read(g,true,tx.fingerprints(path)),"撤回后手动读档")
	cp.begin(g,false)
	for i in 2:
		g.sim.minutes+=1.
		check(cp.flush(g) and FileAccess.file_exists(cp.auto_paths[i]),"明确恢复后正常轮写 "+str(i))

func run()->void:
	for daily in [false,true]:
		var g=Life.instantiate()
		g.music.enabled=false
		g.eve.audio=false
		g.chatter.enabled=false
		root.add_child(g)
		g.set_process(false)
		family(g,daily)
		g.autosave.active=false
		g.queue_free()
		await process_frame
	check(checks==54,"两模式用例均执行完毕")
	print("SAME_MODE ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
