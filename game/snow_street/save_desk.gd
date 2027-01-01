extends CanvasLayer
## 备份与同步只操作当前家庭。玩家查看云端之前不会发起请求，预览与替换分开。
const Transfer=preload("res://snow_street/save_transfer.gd")
const Cloud=preload("res://snow_street/cloud_save.gd")
const View=preload("res://snow_street/save_desk_view.gd")
const SERVER:="http://127.0.0.1:8787"
const SOURCES:={"manual":"手动存档","auto_a":"自动存档 A","auto_b":"自动存档 B"}
const NOTE:="备份包含家庭进度、剧情记录和照片目录。照片原图、登记资料和同步码不在备份里。"
const CHANGED:="本机进度刚刚发生变化，请重新核对。"
const STORAGE_BUSY:="正在等浏览器保存进度，请先别关闭页面。"
var game
var view:=View.new()
var transfer:=Transfer.new()
var cloud:=Cloud.new()
var slot:=""
var manual:=""
var family:=""
var mode:=""
var current:Dictionary={}
var local:Dictionary={}
var expected:Dictionary={}
var incoming:Dictionary={}
var remote:Dictionary={}
var history:Array=[]
var history_digest:=""
var dialog:FileDialog
var _picker:JavaScriptObject
var _receipt:JavaScriptObject
var _serial:=0
var _usable:=false
var _auto_saved:=false
var _cancelled:=false
var _installed:Dictionary={}
var _undone:=false
var _spare:Dictionary={}
var _saved_file:Dictionary={}
const LOCKED:=["persist","retry","leave","repair","undo"]

func _init()->void:
	layer=21
	visible=false

func _ready()->void:
	game=get_parent()
	transfer.world_paths=game.district.get_meta("paths")
	cloud.world_paths=transfer.world_paths
	add_child(cloud)
	cloud.cloud_finished.connect(_completed)
	view.build(self,back)

func open()->void:
	if visible or game.closing or game.snapping or game.confirming_save():return
	manual=game.user_save
	slot=Transfer.path_slot(manual)
	family="日常小家" if slot=="daily" else "圣诞故事"
	game.clear_gesture()
	game.interrupt_moment()
	game.held.clear()
	game.navigating=false
	game.touch_walk.cancel(game)
	visible=true
	if game.title.active or transfer.journal_exists(manual):
		game.autosave.active=false
		_repair(game.recovery_errors.get(manual,"需要先核对上次的恢复记录。"))
		return
	# 进入面板前用原自动档的冲突保护留住现场，不替玩家覆盖手动档。
	_auto_saved=game.autosave.active and game.autosave.flush(game)
	_home()

func close()->void:
	if not visible or mode in LOCKED:return
	visible=false
	_serial+=1
	if OS.has_feature("web") and game.browser.page!=null:
		game.browser.page.cancelConfirmation()
		game.browser.page.cancelPicker()
	_picker=null
	_receipt=null
	if is_instance_valid(dialog):dialog.queue_free()
	cloud.cancel()
	cloud.clear_auth()
	view.caution=""
	view.reset("")
	_installed={}
	_saved_file={}
	_spare={}
	_undone=false
	local={}
	current={}
	incoming={}
	remote={}
	expected={}
	history=[]
	transfer.last_metadata={}
	mode=""
	game.clear_gesture()
	game.held.clear()

func back()->void:
	if not visible or mode=="persist":return
	if is_instance_valid(dialog) and dialog.visible:
		dialog.hide()
		return
	if mode in LOCKED:
		if mode=="repair":_return_title()
		elif mode=="leave" or mode=="undo":_retry_page()
		else:_ask_leave()
		return
	if mode=="home":
		close()
		return
	if cloud.busy:
		_cancelled=true
		cloud.cancel()
		_cancelled=false
		_home("已停止等待。再同步前请重新查看云端进度。")
	elif mode in ["compare","versions","local_list","preview","picker","upload","save_scene"]:
		_home()
	else:close()

func _input(event:InputEvent)->void:
	if not visible or not event is InputEventKey:return
	if event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_BACK]:
		if is_instance_valid(dialog) and dialog.visible:return
		get_viewport().set_input_as_handled()
		back()

func _home(info:=NOTE,warning:=false)->void:
	_serial+=1
	if mode=="picker" and game.browser.page!=null:game.browser.page.cancelPicker()
	_picker=null
	cloud.clear_auth()
	history=[]
	history_digest=""
	incoming={}
	remote={}
	mode="home"
	_refresh()
	var scene:=_scene_text()
	if not scene.is_empty():view.caution="两份自动档无法读取，已保留原件。请先在这里保存现场，再上传或恢复。"
	view.reset("备份与同步　·　"+family,info,warning)
	view.close_button.text="收起"
	var sides:=view.pair("这台设备" if _usable else "上次保存的进度","云存档")
	var left:Panel=sides[0]
	var right:Panel=sides[1]
	view.label(left,_summary(local),28,76,421,114,22)
	view.button(left,"导出备份",Vector2(26,211),201,_export,true).disabled=local.is_empty()
	view.button(left,"导入备份",Vector2(245,211),201,_import)
	view.button(left,"找回本机备份",Vector2(26,298),420 if scene.is_empty() else 201,_local_list)
	if not scene.is_empty():view.button(left,"保存现场",Vector2(245,298),201,_ask_save_scene.bind(scene),true)
	view.label(right,"当前仅支持本机同步服务。\n输入同步码后可以查看进度，再决定是否上传。关闭面板后清除同步码。",28,68,418,132,20)
	view.input(right)
	view.button(right,"查看云端进度",Vector2(26,298),420,_connect_cloud,true)
	if expected.is_empty():view.note("本机档案暂时读不出，无法替换。请关闭其他游戏窗口后重试。",true)

func _refresh()->void:
	expected=transfer.fingerprints(manual)
	current=transfer.latest_local_progress(slot,manual)
	local=transfer.decode_and_validate(current.bytes,slot,current.sha256) if not current.is_empty() else {}
	if not local.is_empty():local["source"]=current.source
	_usable=_protected()
	view.caution=""
	if not _usable:view.caution="现场未能保存。这里只能查看和导出已保存的进度，请返回菜单保存后再上传或恢复。"
	elif game.autosave.has_held_auto():view.caution="有自动档在游玩期间被替换，已保留原件并跳过。确认恢复时仍会备份原件。"
	elif not _auto_saved:view.caution="两份自动档无法读取，已保留原件。已核对手动存档与当前进度一致。"
	elif current.get("skipped",false):view.caution="有存档无法读取，已跳过。请核对所选存档的来源、时间和余额。"

func _protected()->bool:
	if manual!=game.user_save or expected.is_empty() or transfer.has_pending(manual):return false
	if local.is_empty() or expected.get(local.source,"")!=local.sha256:return false
	if not _auto_saved and local.source!="manual":return false
	if not game.autosave.protects_scene(game,expected,"" if _auto_saved else local.sha256):return false
	return not _auto_saved or game.autosave.matches_auto_preview(local)

func _scene_text()->String:
	if _usable or _auto_saved or game.closing or manual!=game.user_save or transfer.has_pending(manual):return ""
	if local.get("source","")!="manual" or local.sha256!=expected.get("manual",""):return ""
	if not game.autosave.can_save_scene(game,expected):return ""
	var cfg:ConfigFile=game.sim.snapshot()
	if game.tale.before_cut():cfg.set_value("life","arriving",true)
	var text:=cfg.encode_to_text()
	return "" if transfer.decode_and_validate(text.to_utf8_buffer(),slot).is_empty() else text

func _ask_save_scene(scene:String)->void:
	if mode!="home" or scene.is_empty():return
	if scene!=_scene_text():
		_home(CHANGED,true)
		return
	mode="save_scene"
	view.caution=""
	view.reset("保存现场　·　"+family,"会用当前现场覆盖这份手动存档。两份损坏的自动档将保留原样。",true)
	view.label(view.body,"即将覆盖的手动存档",36,12,866,48,24,View.PINE,true)
	view.label(view.body,_summary(local),36,72,866,154,24,View.PINE,true)
	view.button(view.body,"取消",Vector2(34,305),355,_home)
	view.confirm(view.body,"确认保存现场",Vector2(546,305),385,_save_scene.bind(scene))

func _save_scene(scene:String)->void:
	if mode!="save_scene" or scene.is_empty():return
	if scene!=_scene_text() or not game.autosave.save_scene(game,expected,scene):
		_home("未能确认现场保存，请核对存档和其他游戏窗口后重试。",true)
		return
	_home()
	if not _usable:view.note("手动存档写入后未能核对现场，请重新检查。",true)

func _unchanged()->bool:
	return manual==game.user_save and not expected.is_empty() and transfer.fingerprints(manual)==expected

func _summary(data:Dictionary)->String:
	if data.is_empty():return "还没有可用的存档"
	var minutes:=floori(float(data.minutes))
	var town:="街上" if data.zone==0 else ("店里" if data.zone>=game.Shops.FIRST else "小屋和街坊")
	var where:String=game.sim.HEROES[data.hero]+"　·　"+town
	return "%d月%d日　%02d:%02d　%s\n萝卜币 %d 枚\n%s"%[
		data.month,data.day,floori(minutes/60.),minutes%60,where,data.coins,
		SOURCES.get(data.get("source",""),"保存时间")+"　"+_time(int(data.saved_ms))]

func _time(stamp:int)->String:
	if stamp<=0:return "时间未记录"
	var local_sec:=floori(stamp/1000.)+int(Time.get_time_zone_from_system().bias)*60
	return Time.get_datetime_string_from_unix_time(local_sec,true).left(16)

func _export()->void:
	if current.is_empty() or not _unchanged():
		_home(CHANGED,true)
		return
	var filename:="winter-%s-%d.cfg"%[slot,int(Time.get_unix_time_from_system())]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(current.bytes,filename,"application/octet-stream")
		view.note("已交给浏览器下载，请在下载列表中核对文件。")
		return
	_file_dialog(true,filename)

func _file_dialog(saving:bool,filename:="")->void:
	if is_instance_valid(dialog):dialog.queue_free()
	dialog=FileDialog.new()
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.filters=PackedStringArray(["*.cfg ; 小屋存档"])
	dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	dialog.title="导出备份" if saving else "选择小屋备份"
	dialog.use_native_dialog=OS.has_feature("mobile") and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG)
	dialog.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if saving:dialog.current_file=filename
	add_child(dialog)
	dialog.file_selected.connect(_file_selected.bind(saving),CONNECT_ONE_SHOT)
	dialog.popup_centered_ratio(.85)

func _file_selected(path:String,saving:bool)->void:
	if not visible or mode not in ["home","repair"]:return
	if saving:
		var source:Dictionary=current if mode=="home" else _saved_file
		if source.is_empty():return
		if mode=="home" and not _unchanged():
			_home(CHANGED,true)
			return
		if FileAccess.get_sha256(source.path)!=source.sha256:
			view.note(CHANGED,true)
			return
		if path.get_extension().to_lower()!="cfg":path+=".cfg"
		# 只新建文件，避免把手动档、自动档或其他备份当作导出目标。
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
			view.note("这个名字已经用过，请换个文件名。",true)
			return
		if transfer.export_preview(source,path,slot):view.note("备份已导出。请把文件放在容易找到的位置。")
		else:view.note(transfer.last_error,true)
		return
	if mode=="home":_read_backup(path,"")

func _read_backup(path:String,digest:String)->void:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:
		_home("备份暂时打不开。请确认文件还在原来的位置。",true)
		return
	var size:=file.get_length()
	var bytes:=file.get_buffer(size) if size>0 and size<=Transfer.MAX_CFG_BYTES else PackedByteArray()
	file.close()
	if bytes.is_empty() or bytes.size()!=size:
		_home("备份为空、未读完或超过 2 MiB。原存档未改动。",true)
		return
	_preview(bytes,digest,"本机备份")

func _import()->void:
	if mode!="home":return
	if not OS.has_feature("web"):
		_file_dialog(false)
		return
	if game.browser.page==null:
		view.note("这个页面不支持选取文件，请使用完整的网页试玩包。",true)
		return
	mode="picker"
	_serial+=1
	var serial:=_serial
	view.reset("选择小屋备份","若选取窗口没有弹出，点「取消」再试一次。")
	view.close_button.text="取消"
	view.label(view.body,"请选择不超过 2 MiB 的 .cfg 家庭存档。",40,112,880,126,25,View.PINE,true)
	_picker=JavaScriptBridge.create_callback(func(args:Array):
		if not visible or _serial!=serial or mode!="picker":return
		var bytes:=PackedByteArray()
		if args.size()>0 and args[0]!=null and JavaScriptBridge.is_js_buffer(args[0]):
			bytes=JavaScriptBridge.js_buffer_to_packed_byte_array(args[0])
		_picked.call_deferred(serial,bytes,str(args[1]) if args.size()>1 else "error"))
	game.browser.page.pickSave(_picker)

func _picked(serial:int,bytes:PackedByteArray,reason:String)->void:
	if not visible or _serial!=serial or mode!="picker":return
	_picker=null
	if bytes.is_empty():
		var messages:={"cancel":"已取消选择，进度未改动。","empty":"备份是空文件。","large":"备份超过 2 MiB。"}
		_home(messages.get(reason,"无法读取文件，请重新选择。"),reason!="cancel")
		return
	_preview(bytes,"","导入的备份")

func _local_list()->void:
	history=transfer.local_history(slot,manual)
	if history.is_empty():
		view.note("还没有恢复前的备份。每次替换进度前都会保留原档。")
		return
	mode="local_list"
	_list(0)

func _list(offset:int)->void:
	var offline:=mode=="local_list"
	view.reset("本机备份" if offline else "云端历史","选中后先核对进度。只有再次确认，才会替换本机存档。")
	for i in range(offset,mini(history.size(),offset+4)):
		var row:Dictionary=history[i]
		var name:String=SOURCES.get(row.source,"存档") if offline else ("版本 %d"%row.revision)
		var stamp:=int(row.created_ms) if offline else int(row.updated)*1000
		var y:=(i-offset)*81
		view.label(view.body,name,24,y,248,68,24,View.PINE,true)
		view.label(view.body,_time(stamp),300,y,370,68,22)
		view.button(view.body,"核对进度",Vector2(756,y),210,_select.bind(row,offline))
	view.page_buttons(offset,history.size(),_list)

func _select(row:Dictionary,offline:bool)->void:
	if offline:
		_read_backup(row.path,row.sha256)
		return
	history_digest=row.sha256
	_waiting("正在读取所选的云端进度…")
	cloud.download(slot,row.revision)

func _preview(bytes:PackedByteArray,digest:String,title:String)->void:
	incoming=transfer.decode_and_validate(bytes,slot,digest)
	if incoming.is_empty():
		_home(transfer.last_error+"。本机进度未改动。",true)
		return
	if not _unchanged() or (_usable and not _protected()):
		_home(CHANGED,true)
		return
	mode="preview"
	view.reset("核对进度　·　"+family,"确认后先备份本机手动档和两份自动档，再恢复所选进度。可以从「找回本机备份」撤回。")
	var panes:=view.pair("现在的本机进度" if _usable else "上次保存的进度",title)
	view.label(panes[0],_summary(local),28,86,416,150)
	view.label(panes[1],_summary(incoming),28,86,416,150)
	if _usable:view.confirm(panes[0],"确认恢复这份进度",Vector2(26,301),420,_restore)
	view.button(panes[1],"保留现在的进度",Vector2(26,301),420,_home)

func _restore()->void:
	if mode!="preview" or incoming.is_empty() or not _usable:return
	if transfer.journal_exists(manual):
		_repair("需要先核对上次的恢复记录。")
		return
	if not _protected():
		_home(CHANGED,true)
		return
	if not transfer.safe_write_bytes(slot,manual,incoming.bytes,"",expected):
		if transfer.journal_exists(manual):
			game.autosave.active=false
			_repair(transfer.last_error)
			return
		_home(transfer.last_error,true)
		return
	# 从这里开始，旧场景绝不能再把自动档写回去。网页先等 IndexedDB 的实际回执。
	game.autosave.active=false
	cloud.clear_auth()
	_spare=current
	_wait_for_receipt()

func _wait_for_receipt()->void:
	# 安装和撤回的预期都来自已验证的输入，不能把放锁后冒出的文件当成本次安装结果。
	_installed={"manual":incoming.sha256,"auto_a":Transfer.SaveStore.ABSENT,"auto_b":Transfer.SaveStore.ABSENT}
	if transfer.fingerprints(manual)!=_installed:
		_repair(CHANGED)
		return
	_persist()

func _installed_clean()->bool:
	return not _installed.is_empty() and _installed.manual==incoming.sha256 \
		and _installed.auto_a==Transfer.SaveStore.ABSENT and _installed.auto_b==Transfer.SaveStore.ABSENT

func _persist()->void:
	_serial+=1
	var serial:=_serial
	mode="persist"
	if not OS.has_feature("web"):
		_finish_restore(serial,true)
		return
	view.reset("正在恢复",STORAGE_BUSY)
	view.close_button.disabled=true
	view.label(view.body,"正在保存新进度和本机备份…",48,130,850,92,26,View.PINE,true)
	var page=game.browser.page
	if page==null:
		_finish_restore(serial,false)
		return
	_receipt=JavaScriptBridge.create_callback(func(args:Array):
		_finish_restore.call_deferred(serial,args.size()==1 and args[0]==true))
	page.confirmSave(_receipt)

func _finish_restore(serial:int,ok:bool)->void:
	if not visible or serial!=_serial or mode not in ["persist","retry","undo","leave"]:return
	if not ok:
		_retry_page()
		return
	_receipt=null
	if game.user_save!=manual or game.autosave.slot!=manual or not _installed_clean() or transfer.has_pending(manual):
		_repair(CHANGED)
		return
	if not game.autosave.read(game,true,_installed):
		_repair("恢复后未能重新读取进度。请检查本机备份，或返回封面重新选择。")
		return
	mode="done"
	var message:="已撤回恢复，接回原进度。" if _undone else "已恢复进度，原档已留在本机备份里。"
	close()
	game.resume_loaded()
	game.ui.notice(message)

func _retry_page()->void:
	mode="retry"
	view.reset("浏览器还没确认保存","请检查可用空间。关闭或刷新网页可能丢失最近的进度，请先下载备份。",true)
	view.close_button.text="返回封面"
	view.label(view.body,_summary(incoming),28,4,912,154,24,View.PINE,true)
	view.button(view.body,"下载原进度",Vector2(26,186),420,_download.bind(current,"before")).disabled=current.is_empty()
	view.button(view.body,"下载恢复档",Vector2(520,186),420,_download.bind(_spare if _undone else incoming,"restore"))
	view.button(view.body,"撤回本次恢复",Vector2(26,301),420,_ask_undo).disabled=_undone or current.is_empty()
	view.button(view.body,"重试保存",Vector2(520,301),420,_persist,true)

func _download(data:Dictionary,kind:String)->void:
	if data.is_empty():return
	var filename:="winter-%s-%s-%d.cfg"%[slot,kind,int(Time.get_unix_time_from_system())]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(data.bytes,filename,"application/octet-stream")
		view.note("已交给浏览器下载，请核对下载列表。页面里的存档仍需确认。",true)
	elif data.has("path"):
		_saved_file=data
		_file_dialog(true,filename)

func _ask_undo()->void:
	if mode!="retry" or current.is_empty() or _undone:return
	mode="undo"
	view.reset("撤回这次恢复","将重新安装原进度并等待浏览器保存。刚才导入的进度也会留一份本机备份。")
	view.label(view.body,_summary(local),36,25,882,158,24,View.PINE,true)
	view.button(view.body,"取消",Vector2(26,301),420,_retry_page)
	view.confirm(view.body,"确认撤回",Vector2(520,301),420,_undo)

func _undo()->void:
	if mode!="undo" or _undone or current.is_empty():return
	if game.user_save!=manual or _installed.is_empty() or not transfer.safe_write_bytes(slot,manual,current.bytes,"",_installed):
		if transfer.has_pending(manual):_repair(transfer.last_error)
		else:
			_retry_page()
			view.note("本机进度有变动或空间不足，尚未撤回。请先下载备份。",true)
		return
	_undone=true
	_spare=incoming
	incoming=local
	_wait_for_receipt()

func _ask_leave()->void:
	mode="leave"
	view.reset("暂时返回封面","返回后可以重新选择家庭，当前页面会保留待写入的内容。",true)
	view.label(view.body,"浏览器还没有确认保存。\n建议先下载原进度和恢复档，关闭网页可能丢失最近的进度。",34,30,884,170,24,View.RUST,true)
	view.button(view.body,"继续处理",Vector2(26,301),420,_retry_page)
	view.confirm(view.body,"返回封面",Vector2(520,301),420,_return_title)

func _repair(reason:String)->void:
	# 一旦替换结果未决，不能把玩家送回仍持有旧进度的场景。
	_serial+=1
	game.autosave.active=false
	_usable=false
	mode="repair"
	cloud.clear_auth()
	if game.browser.page!=null:game.browser.page.cancelConfirmation()
	_receipt=null
	view.caution=""
	view.reset("检查恢复记录　·　"+family,"这个家庭已暂停写入。请关闭其他正在使用此存档的窗口，保留原件后重试。",true)
	view.close_button.text="返回封面"
	view.label(view.body,reason,26,6,916,88,22,View.RUST,true)
	var saved:=transfer.recovery_copy(slot,manual)
	if saved.is_empty():saved=transfer.latest_local_progress(slot,manual)
	if saved.is_empty():
		for item:Dictionary in transfer.local_history(slot,manual):
			var copy:=Transfer._read_file_bounded(item.path,Transfer.MAX_CFG_BYTES)
			if not copy.get("ok",false):continue
			saved=transfer.decode_and_validate(copy.bytes,slot,item.sha256)
			if not saved.is_empty():
				saved.path=item.path
				saved.source=item.source
				break
	view.label(view.body,_summary(saved),26,99,920,138,22)
	view.button(view.body,"导出可读进度",Vector2(26,301),420,_download.bind(saved,"recovery")).disabled=saved.is_empty()
	view.button(view.body,"重新检查",Vector2(520,301),420,_retry_repair,true)

func _retry_repair()->void:
	if mode!="repair" or manual!=game.user_save:return
	if not transfer.recover_pending(slot,manual) or transfer.has_pending(manual):
		_repair(transfer.last_error if not transfer.last_error.is_empty() else "存档暂时不可读，原件已保留。")
		return
	if not transfer.last_metadata.is_empty():game.browser.sync(false)
	game.recovery_errors.erase(manual)
	_return_title()

func _return_title()->void:
	if mode not in ["leave","repair"]:return
	game.autosave.active=false
	if game.title.active:
		mode="done"
		close()
		game.title._choose(slot=="daily")
		return
	# 重新创建封面，杜绝以旧场景继续游玩或覆盖恢复结果。网页的内存文件系统仍在。
	if game.browser.page!=null:game.browser.page.cancelConfirmation()
	_serial+=1
	if get_tree().reload_current_scene()!=OK:
		_repair("暂时无法返回封面。请先导出可读的进度。")

func _waiting(text:String)->void:
	mode="waiting"
	view.reset("云存档　·　"+family,"取消等待不会删除任何存档。")
	view.close_button.text="取消"
	view.label(view.body,text,42,125,866,105,26,View.PINE,true)

func _connect_cloud()->void:
	if mode!="home" or not is_instance_valid(view.code):return
	if not _unchanged():
		_home(CHANGED,true)
		return
	var code:=view.code.text.strip_edges()
	if code.length()!=64:
		view.note("请填写完整的 64 位个人同步码。",true)
		return
	if not cloud.configure(SERVER,code):
		view.note("同步码只包含数字和字母 A 到 F，请检查是否多复制了字符。",true)
		return
	view.code.clear()
	_waiting("正在查看云端进度，本机存档还没有上传。")
	cloud.download(slot)

func _completed(ok:bool,action:String,status:int,result:Dictionary)->void:
	if not visible or _cancelled or action=="cancel":return
	if not ok:
		if status==404 and action=="download" and history_digest.is_empty():
			remote={}
			_compare()
			return
		var reason:=cloud.last_error
		if status==0 and result.has("transport_result"):
			reason="暂时连不上本机同步服务。请确认已启动服务，本机进度仍然保留。"
		elif status==409:reason="云端刚有新进度，这次没有覆盖。请重新查看云端再决定。"
		_home(reason,true)
		return
	if result.get("slot")!=slot:
		_home("收到的进度与这个家庭不符，未替换。",true)
		return
	match action:
		"download":
			remote=result
			if not history_digest.is_empty():
				if remote.sha256!=history_digest:
					_home("历史进度已变化，请重新查看。",true)
					return
				_preview(remote.bytes,history_digest,"云端版本 %d"%remote.revision)
			else:_compare()
		"history":
			history=result.versions
			if history.is_empty():
				_home("云端还没有可恢复的进度。")
				return
			mode="versions"
			_list(0)
		"upload":
			_home("已上传核对过的进度，云端版本 %d。"%result.revision if _unchanged() else
				"已上传刚才核对的进度。本机后来有了变化，请重新核对。")

func _compare()->void:
	if not _unchanged():
		_home(CHANGED,true)
		return
	var same:bool=not remote.is_empty() and remote.sha256==current.get("sha256","")
	incoming=transfer.decode_and_validate(remote.bytes,slot,remote.sha256) if not remote.is_empty() else {}
	if not remote.is_empty() and incoming.is_empty():
		_home(transfer.last_error,true)
		return
	mode="compare"
	var info:="进度不同。两边都不会自动替换，请核对日期和萝卜币，再决定使用哪份。"
	if same:info="两边的存档内容相同，无需再次上传。"
	if remote.is_empty():info="这个家庭还没有云端进度。上传前会再次请你确认。"
	view.reset("核对进度　·　"+family,info)
	var panes:=view.pair("这台设备" if _usable else "上次保存的进度","云端版本 %d"%remote.revision if not remote.is_empty() else "云端")
	view.label(panes[0],_summary(local),28,76,418,137)
	view.label(panes[1],_summary(incoming),28,76,418,137)
	if not remote.is_empty():
		view.label(panes[1],"上传于 "+_time(int(remote.updated)*1000),28,212,415,48,19,View.MUTED)
	view.button(panes[0],"上传本机进度",Vector2(26,301),420,_confirm_upload,true).disabled=not _usable or local.is_empty() or same
	view.button(panes[1],"历史版本",Vector2(26,301),195,_cloud_history).disabled=remote.is_empty()
	view.button(panes[1],"恢复到本机",Vector2(237,301),209,_choose_remote,true).disabled=remote.is_empty() or same

func _cloud_history()->void:
	_waiting("正在查看历史版本…")
	cloud.list_history(slot)

func _choose_remote()->void:
	if not remote.is_empty():_preview(remote.bytes,remote.sha256,"云端版本 %d"%remote.revision)

func _confirm_upload()->void:
	if mode!="compare" or current.is_empty() or not _usable:return
	if not _protected():
		_home(CHANGED,true)
		return
	mode="upload"
	view.reset("确认上传　·　"+family,"只发送这一份生活存档。云端保留最近 20 个版本，照片原图和个人同步码不会写入存档。")
	view.label(view.body,_summary(local),36,25,866,154,24,View.PINE,true)
	var text:="上传后，这份进度将成为云端的第一个版本。"
	if not remote.is_empty():text="上传后，云端版本 %d 将转到历史记录。"%remote.revision
	view.label(view.body,text,36,190,880,74)
	view.button(view.body,"再想想",Vector2(34,305),355,_compare)
	view.confirm(view.body,"确认上传",Vector2(546,305),385,_upload)

func _upload()->void:
	if mode!="upload" or current.is_empty() or not _usable:return
	if not _protected():
		_home(CHANGED,true)
		return
	_waiting("正在上传刚刚确认的进度…")
	cloud.upload(slot,current.bytes,int(remote.get("revision",0)))
