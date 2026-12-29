extends SceneTree
## 独立合成档。用正式菜单、按键和鼠标/触摸事件复核导入、冲突及备份撤回。
const Life=preload("res://snow_street/life.tscn")
const Transfer=preload("res://snow_street/save_transfer.gd")
var game
var checks:=0
var failures:=0
var output:=""
var touch:=false
var rendered:=false

func _initialize()->void:
	output=OS.get_environment("APPDATA").replace("\\","/").simplify_path()+"/"
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	touch="--touch-preview" in OS.get_cmdline_user_args()
	rendered=DisplayServer.get_name()!="headless"
	if not "--isolated" in OS.get_cmdline_user_args() or not "/builds/verify/" in user \
			or not user.begins_with(output.to_lower()) or AudioServer.get_driver_name()!="Dummy":
		printerr("只允许独立用户目录、隔离验证和 Dummy 声音驱动")
		quit(2)
		return
	run.call_deferred()

func check(value:bool,what:String)->bool:
	checks+=1
	if not value:
		failures+=1
		printerr("FAIL ",what)
	return value

func frames(n:=3)->void:
	for i in n:await process_frame

func shot(name:String)->void:
	if not rendered:return
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(not image.is_empty() and image.save_png(output+name+".png")==OK,"截图 "+name)

func press(parent:Node,text:String)->bool:
	if text in ["确认恢复这份进度","确认上传","确认撤回","确认保存现场"]:await create_timer(.5).timeout
	for b:Button in parent.find_children("*","Button",true,false):
		if b.text!=text or b.disabled or not b.is_visible_in_tree():continue
		var area:=b.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,b.size)
		check(root.get_visible_rect().encloses(area),"完整可见 "+text)
		for on in [true,false]:
			if touch:
				var e:=InputEventScreenTouch.new()
				e.index=1
				e.position=area.get_center()
				e.pressed=on
				root.push_input(e,true)
			else:
				var m:=InputEventMouseButton.new()
				m.position=area.get_center()
				m.global_position=m.position
				m.button_index=MOUSE_BUTTON_LEFT
				m.pressed=on
				m.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0
				root.push_input(m,true)
		await frames()
		return true
	return check(false,"没有可用按钮 "+text)

func desk_from_menu()->bool:
	if not game.ui.expanded:game.ui.toggle_menu()
	await frames()
	var drawer=game.ui.drawer
	if not drawer.options.visible:await press(drawer.drawer,"存档与设置")
	if not check(drawer.options.visible,"存档与设置可见"):return false
	await shot("settings")
	await press(drawer.drawer,"备份与同步")
	return check(game.managing_saves(),"从正式菜单进入")

func family(daily:bool)->void:
	game=Life.instantiate()
	game.set_process(false)
	game.music.enabled=false
	game.eve.audio=false
	game.chatter.enabled=false
	root.add_child(game)
	game.set_process(false)
	var id:="daily" if daily else "story"
	var path:="user://desk.daily.cfg" if daily else "user://desk.cfg"
	game.user_save=path
	game.autosave.bind(path,daily)
	if daily:game.tale.begin_daily()
	else:game.tale.begin()
	game.autosave.begin(game,true)
	game._update_view()
	game.ui.render()
	await frames()
	var sim=game.sim
	check(sim.bag.money==150 and sim.days.purse.coins==150,"开局 150 枚")
	game.save_game()
	check(FileAccess.file_exists(path),"已手动保存")
	var old:=FileAccess.get_file_as_bytes(path)
	check(sim.bag.buy(0,"苹果","红果篮"),"交易进入自动档")
	var balance:int=sim.bag.money
	check(game.autosave.flush(game),"写自动档")
	if not await desk_from_menu():return
	var desk=game.save_desk
	var transfer=desk.transfer
	check(desk.slot==id and desk.mode=="home" and not desk.cloud.busy and desk.cloud.sync_code=="","不开启同步")
	if not check(not desk.local.is_empty(),"正式场景完整验档 "+transfer.last_error):return
	check(desk.local.coins==balance and desk.current.source!="manual","最新进度来自自动档")
	check(desk.view.code.secret and desk.view.code.text=="","口令初始空白且遮蔽")
	var initial:Dictionary=transfer.fingerprints(path)
	await shot("desk-"+id)
	desk.view.code.text="bad"
	await press(desk,"查看云端进度")
	check(not desk.cloud.busy and desk.cloud.sync_code=="" and desk.mode=="home","错误格式不联网")
	var e:=InputEventKey.new()
	e.keycode=KEY_W
	e.pressed=true
	root.push_input(e,true)
	check(game.held.is_empty(),"输入框不把移动键传给场景")
	game._process(.08)
	check(transfer.fingerprints(path)==initial,"查看时不改进度")
	var name:="user://export-"+id+".cfg"
	desk._file_selected(name,true)
	check(FileAccess.get_file_as_bytes(name)==desk.current.bytes,"导出最新档原字节")
	desk._preview("not a save".to_utf8_buffer(),"","坏档")
	check(transfer.fingerprints(path)==initial and desk.mode=="home","损坏输入不写盘")
	if daily:
		desk._preview(FileAccess.get_file_as_bytes("user://desk.cfg"),"","另一家庭")
		check(transfer.fingerprints(path)==initial and desk.mode=="home","跨家庭拒绝")
	desk._preview(old,"","已选备份")
	check(desk.mode=="preview" and desk.incoming.coins==150,"先预览，未安装")
	for b:Button in desk.find_children("*","Button",true,false):
		if b.text=="确认恢复这份进度":check(b.disabled,"先核对，连续点按不能直接恢复")
	await frames()
	await shot("preview-"+id)
	await press(desk,"保留现在的进度")
	check(transfer.fingerprints(path)==initial and sim.bag.money==balance,"取消保留进度")
	desk._preview(old,"","已选备份")
	var auto_path:String=game.autosave.auto_paths[1]
	check(sim.save_at(auto_path),"另一设备更新一份自动档")
	var latest:Dictionary=transfer.fingerprints(path)
	desk._restore()
	check(transfer.fingerprints(path)==latest and desk.mode=="home" and desk.view.foot.text.contains("变化"),"预览后发生变化则拒绝")
	desk._preview(old,"","已选备份")
	await frames()
	await press(desk,"确认恢复这份进度")
	check(not game.managing_saves() and sim.bag.money==150 and sim.days.purse.coins==150 and game.autosave.active,"恢复立即接回游戏")
	check(game.autosave.loaded==path and FileAccess.get_file_as_bytes(path)==old,"从恢复的手动档回读")
	for auto in game.autosave.auto_paths:check(not FileAccess.file_exists(auto),"被替换的自动档不抢读")
	var backups:Array=transfer.local_history(id,path)
	check(backups.size()==3,"完整三档备份")
	if not await desk_from_menu():return
	await press(desk,"找回本机备份")
	check(desk.mode=="local_list","显示本机历史")
	await shot("backups-"+id)
	var choice:Dictionary={}
	for item in backups:
		if item.source=="auto_a":choice=item
	if check(not choice.is_empty(),"可以选自动档"):
		desk._select(choice,true)
		await frames()
		check(desk.mode=="preview" and desk.incoming.coins==balance,"备份可正常预览")
		await press(desk,"确认恢复这份进度")
		check(sim.bag.money==balance and sim.bag.quantity(0,"苹果")==1 and not game.managing_saves(),"撤回找回交易与余额")
		check(game.autosave.flush(game) and game.autosave.read(game),"恢复后可继续自动存读")
	check(desk.cloud.sync_code=="" and not desk.cloud.busy,"离开后无授权信息")
	await double_damage(desk,old,path,id)
	await safeguards(desk,old,path)

func put_bytes(path:String,bytes:PackedByteArray)->void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if not check(file!=null,"写入隔离夹具"):return
	file.store_buffer(bytes)
	file.close()

func double_damage(desk,old:PackedByteArray,path:String,id:String)->void:
	var cp=game.autosave
	var a:String=cp.auto_paths[0]
	var b:String=cp.auto_paths[1]
	var bad_a:="[life]\nversion=2\nshop_plan=2\n".to_utf8_buffer()
	var bad_b:="[life]\nversion=99\n".to_utf8_buffer()
	var previous:=FileAccess.get_file_as_bytes(path)
	put_bytes(a,bad_a)
	put_bytes(b,bad_b)
	game.load_game()
	check(cp.loaded==path and cp._bad.has(a) and cp._bad.has(b),"两份残件均保留，继续健康手动档")
	game.sim.minutes+=1.
	check(not cp.flush(game),"双坏槽不虚报自动保存成功")
	desk.open()
	check(not desk._usable and desk.current.source=="manual","只差一分钟也不能用旧手动档保护现场")
	desk._preview(old,"","旧手动档")
	desk._restore()
	check(desk.mode=="preview" and FileAccess.get_file_as_bytes(path)==previous,"旧手动档不能授权恢复")
	desk.close()
	game.save_game()
	var fresh:=FileAccess.get_file_as_bytes(path)
	check(fresh!=previous and not cp.flush(game),"重存手动档仍不写两个坏槽")
	var before:Dictionary=desk.transfer.fingerprints(path)
	var holder:=Transfer.SaveStore.new()
	check(holder.acquire(path),"占用双坏槽的共用锁")
	desk.open()
	check(not desk._usable and desk._scene_text().is_empty(),"占用期间不认可手动档保护或面板覆盖")
	desk.close()
	holder.release()
	desk.open()
	check(desk._usable and not desk._auto_saved and desk.local.source=="manual","仅手动档完整匹配可恢复")
	desk.close()
	# 菜单手动保存与重新打开面板之间时钟正常前进。整个确认过程留在面板中。
	game.sim.minutes+=.25
	desk.open()
	check(not desk._usable and not desk._scene_text().is_empty(),"时钟前进后提供单独的保存现场动作")
	await press(desk,"保存现场")
	check(desk.mode=="save_scene" and desk.transfer.fingerprints(path)==before,"第一击不覆盖")
	await press(desk,"取消")
	check(desk.mode=="home" and desk.transfer.fingerprints(path)==before,"取消现场保存原件不变")
	var scene:String=desk._scene_text()
	desk._ask_save_scene(scene)
	put_bytes(a,bad_b)
	desk._save_scene(scene)
	check(desk.mode=="home" and desk._scene_text().is_empty() and FileAccess.get_file_as_bytes(path)==fresh,"确认期间坏槽换档拒绝覆盖")
	put_bytes(a,bad_a)
	desk._home()
	desk._ask_save_scene(scene)
	put_bytes(path,old)
	desk._save_scene(scene)
	check(desk._scene_text().is_empty() and FileAccess.get_file_as_bytes(path)==old,"确认期间手动档被换掉保留原件")
	put_bytes(path,fresh)
	desk._home()
	await press(desk,"保存现场")
	await press(desk,"确认保存现场")
	var updated:=FileAccess.get_file_as_bytes(path)
	check(updated!=fresh and desk.mode=="home" and desk._usable and not desk._auto_saved,"面板手动保存后立即核对现场")
	check(FileAccess.get_file_as_bytes(a)==bad_a and FileAccess.get_file_as_bytes(b)==bad_b and not cp.flush(game),"面板保存不触碰两份坏槽")
	fresh=updated
	before=desk.transfer.fingerprints(path)
	var pos:Vector2=game.sim.people[0].p
	game.sim.people[0].p=pos+Vector2(.25,0)
	check(not desk._protected(),"站位不同拒绝")
	game.sim.people[0].p=pos
	game.outing.active=true
	check(not desk._protected(),"出游书签不同拒绝")
	game.outing.active=false
	game.tale.cutting=true
	game.tale.cut_left=.3
	check(not desk._protected(),"到达标记不同拒绝")
	game.tale.cutting=false
	game.tale.cut_left=0.
	desk._preview(old,"","旧手动档")
	check(desk.mode=="preview","同一现场重新预览")
	var original_time:float=game.sim.time
	game.sim.time+=1.
	desk._restore()
	check(desk.mode=="home" and not desk._usable and desk.transfer.fingerprints(path)==before,"确认前现场变化拒绝")
	game.sim.time=original_time
	desk._home()
	desk._preview(old,"","旧手动档")
	put_bytes(b,bad_a)
	desk._restore()
	check(desk.mode=="home" and not desk._usable and FileAccess.get_file_as_bytes(b)==bad_a,"坏档指纹改变也要拒绝")
	put_bytes(b,bad_b)
	desk._home()
	desk._preview(old,"","旧手动档")
	put_bytes(path,old)
	desk._restore()
	check(desk.mode=="home" and not desk._usable and FileAccess.get_file_as_bytes(path)==old,"手动档被换掉拒绝")
	put_bytes(path,fresh)
	desk._home()
	desk._preview(old,"","旧手动档")
	check(desk._usable and desk.transfer.fingerprints(path)==before,"确认前全部原件仍在")
	desk._restore()
	check(not desk.visible and cp.active and cp.loaded==path and FileAccess.get_file_as_bytes(path)==old,"双坏槽改用手动档保护后恢复")
	var copies:={}
	for row:Dictionary in desk.transfer.local_history(id,path):
		if row.sha256==before[row.source]:copies[row.source]=FileAccess.get_file_as_bytes(row.path)
	check(copies.get("auto_a")==bad_a and copies.get("auto_b")==bad_b and copies.get("manual")==fresh,"三个原件逐字节备份")

func safeguards(desk,old:PackedByteArray,path:String)->void:
	# 模拟另一窗口已接手或现场没有可靠保存点。已保存的档案仍可查看。
	game.autosave.active=false
	desk.open()
	check(not desk._usable and desk.view.foot.text.contains("现场未能保存"),"提示未保存的现场")
	var before:Dictionary=desk.transfer.fingerprints(path)
	desk._preview(old,"","核对旧档")
	check(desk.mode=="preview" and desk.view.foot.text.contains("现场未能保存"),"预览保留警告")
	desk._restore()
	check(desk.mode=="preview" and desk.transfer.fingerprints(path)==before,"保护未保存现场")
	desk._home()
	desk._compare()
	desk._confirm_upload()
	check(desk.mode=="compare" and not desk.cloud.busy,"保护未保存进度不被上传")
	desk.close()
	game.autosave.begin(game,false)
	desk.open()
	# 面板入口会先轮换一次自动档，之后才是本次恢复的核对基准。
	before=desk.transfer.fingerprints(path)
	desk._preview(old,"","核对旧档")
	var pending:=ProjectSettings.globalize_path(path+Transfer.PENDING_SUFFIX)
	check(DirAccess.make_dir_absolute(pending)==OK,"模拟中断恢复目录")
	desk._restore()
	check(desk.mode=="repair" and not game.autosave.active,"未决恢复立即冻结写入")
	desk.close()
	game.save_game()
	check(game.managing_saves(),"未决时不能回到旧世界")
	check(desk.transfer.fingerprints(path)==before,"未决时不能写盘")
	desk._retry_repair()
	check(desk.mode=="repair" and DirAccess.dir_exists_absolute(pending),"不删除损坏的事务")
	var store:=Transfer.SaveStore.new()
	check(store.write_config(path,game.sim.snapshot())==Transfer.SaveStore.Result.CONFLICT,"并行旧窗口也不可覆盖")
	check(DirAccess.remove_absolute(pending)==OK,"移除本次测试创建的空目录")
	desk._installed=before
	desk.mode="persist"
	desk._finish_restore(desk._serial-1,true)
	check(desk.mode=="persist","忽略旧的浏览器回执")
	desk._finish_restore(desk._serial,false)
	check(desk.mode=="retry" and game.managing_saves(),"写入失败有重试和导出")
	desk.back()
	check(desk.mode=="leave","离开失败页先确认")
	desk.back()
	check(desk.mode=="retry","取消离开仍可重试")
	desk._finish_restore(desk._serial,true)
	check(desk.mode=="repair" and not game.autosave.active,"摘要不匹配暂停读写")
	# 模拟安装已完成、浏览器稍后才确认。期间另一窗口占锁或新增自动档都不能接管。
	check(desk.transfer.safe_write_bytes(desk.slot,path,old,"",before),"准备已安装的回执夹具")
	desk._installed=desk.transfer.fingerprints(path)
	desk.incoming=desk.transfer.decode_and_validate(old,desk.slot)
	var known:Dictionary=game.autosave._known.duplicate()
	game.sim.time+=2.
	var scene_time:float=game.sim.time
	check(store.acquire(path),"回执前占用槽锁")
	desk.mode="persist"
	desk._finish_restore(desk._serial,true)
	check(desk.mode=="repair" and not game.autosave.active and game.sim.time==scene_time and game.autosave._known==known,
		"恢复回读占用不改现场或基准")
	store.release()
	put_bytes(game.autosave.auto_paths[1],old)
	desk.mode="persist"
	desk._finish_restore(desk._serial,true)
	check(desk.mode=="repair" and not game.autosave.active and game.sim.time==scene_time and game.autosave._known==known,
		"回执前新增自动档拒绝回读且不重新绑定")

func run()->void:
	if not rendered:root.size=Vector2i(1440,648) if touch else Vector2i(1280,800)
	await frames()
	for daily in [false,true]:
		await family(daily)
		game.autosave.active=false
		game.queue_free()
		await frames()
	print("SAVE_DESK ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
