extends "res://tests/family_touch_driver.gd"
## A20、38。日常快门真正落下前保存、挂起、读档。仅由隔离桌面的 verify_render.ps1 启动。
const SLOT:="user://shutter-pause.daily.cfg"
const SPAWN:=Vector2(10.,22.75)
var saved:={}
var completed:=0

func _store()->Dictionary:
	var status:={}
	for path in [SLOT]+game.autosave.auto_paths:
		status[path]=FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	return status

func _arrange()->void:
	var marks:=[Vector2(0.,.5),Vector2(-1.6,1.4),Vector2(.6,.2),Vector2(-.4,.1),Vector2(1.7,1.2)]
	sim.teams=[[0,1,2,3,4]]
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=0
		a.p=SPAWN+marks[i]
		a.face=0.
		a.auto=false
		check(sim.nav.allows(0,a.p),"街边落脚点可通行 "+str(i))
	game.set_hero(0)
	game.art.moments.reset()
	game.art.moments.delay=9999.
	for i in 5:game._process(.05)
	await stage_view()

func _shutter(pause:bool)->bool:
	var d=sim.days
	var moments=game.art.moments
	var baseline:=_store()
	var photos:Array=d.photos.duplicate(true)
	var book:Dictionary=d.diary.save()
	var bags:Dictionary=sim.bag.dump()
	var teams:Array=sim.teams.duplicate(true)
	var count:=photos.size()
	if not await click_control(ui.compact,"菜单"):return false
	var button:Button=ui.drawer.photo_button
	var point:=point_of(button)
	if not check(ui.expanded and button.is_visible_in_tree() and not button.disabled and root.get_visible_rect().has_point(point),
			"正式快门可点"):return false
	send_pointer(point,true,4)
	await settle(1)
	send_pointer(point,false,4)
	# 必须在同一帧介入。这里不直接赋值 snapping，也不直调回应。
	if not check(game.snapping and not ui.visible and not game.save_after_photo and not ui.expanded,"触点已到正式留影窗口"):return false
	game.take_photo()
	game.save_game()
	game.save_game()
	check(game.save_after_photo and not game.confirming_save(),"重复手动保存等待同一帧")
	game.load_game(true)
	game.open_save_desk()
	check(game.snapping and not game.managing_saves() and game.save_after_photo,"留影时不允许载入或打开备份")
	if pause:
		game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(_store()==baseline and sim.days==d and d.photos==photos and d.diary.save()==book,"成片前无手动档、自动档或相册半写")
	check(moments.pending.is_empty() and moments.current.is_empty(),"快门未落下不预演回应")
	for i in 3:await RenderingServer.frame_post_draw
	if not check(not game.snapping and not game.save_after_photo and not game.confirming_save() and ui.visible
			and _store()[SLOT]!="" and _store()[SLOT]!=baseline[SLOT] and d.photos.size()==count+1,"成片与一份手动档一起写回"):return false
	var id:String=d.photos[0].id
	var path:String=game.photo_path(id)
	var image:=Image.load_from_file(ProjectSettings.globalize_path(path))
	if not check(not saved.has(id) and image!=null and image.get_size()==root.size,"新原片可完整解码"):return false
	saved[id]=FileAccess.get_sha256(path)
	var proof:=output.path_join("shutter-%d.png"%(count+1))
	check(DirAccess.copy_absolute(ProjectSettings.globalize_path(path),proof)==OK and FileAccess.get_sha256(proof)==saved[id],"取证原件逐字节一致")
	var linked:=0
	for page in d.diary.pages.values():linked+=page.photos.count(id)
	check(linked==1 and DirAccess.get_files_at("user://winter_album").size()==count+1,"原片、相册与日记一一对应")
	check(moments.pending.get("kind")=="portrait" and moments.pending.get("lead")==3 and moments.pending.get("friend")==2,
			"快门真正落下后才通知 Banban 和 Bibi",moments.pending)
	var stable:Dictionary=d.diary.save()
	var originals:Array=d.photos.duplicate(true)
	if not pause:
		var waited:=0.
		while waited<5.5 and moments.current.is_empty():
			game._process(.05)
			waited+=.05
		check(waited>=3. and waited<=5. and moments.current.get("kind")=="portrait"
				and moments.current.get("item")=="胶卷","真实快门静置后举起相机",waited)
		print("SHUTTER_REPLY seconds=",waited)
		var duration:=0.
		while not moments.current.is_empty() and duration<6.5:
			game._process(.05)
			duration+=.05
		check(absf(duration-5.82)<.051,"原定 5.82 秒回应完整播完",duration)
		for i in 20:game._process(.05)
		check(moments.current.is_empty() and moments.pending.is_empty(),"收场一秒内没有第二次回应")
	check(sim.bag.dump()==bags and sim.teams==teams and d.photos==originals and d.diary.save()==stable,"回应不扣物品或重写照片日记")
	# 用手动档回读前移走内存索引，避免只比较原地未变的数组。
	d.photos.clear()
	game.load_game(true)
	await settle(3)
	if not check(game.autosave.loaded==SLOT and sim.days.photos==originals and sim.days.diary.save()==stable,"手动档恢复本次照片和所有旧索引"):return false
	check(moments.pending.is_empty() and moments.current.is_empty(),"读档不补播上一次回应")
	for key in saved:check(FileAccess.get_sha256(game.photo_path(key))==saved[key],"重读未覆盖原片 "+key)
	completed+=1
	return true

func _exercise()->bool:
	if not await start_home():return false
	game.user_save=SLOT
	game.autosave.bind(SLOT,true)
	game.autosave.begin(game,true)
	sim.bag._add(3,"胶卷",1)
	await _arrange()
	if not check(game.autosave.active and game.autosave.flush(game) and game.autosave.has_auto(),"先有可用自动档"):return false
	if not await _shutter(false):return false
	await _arrange()
	return await _shutter(true)

func run()->void:
	if not rendered or not touch or "--mobile-budget" not in OS.get_cmdline_user_args() or not output.replace("\\","/").get_base_dir().get_file().begins_with("lounge-"):
		quit(2)
		return
	check(await _exercise() and completed==2,"日常快门、后台恢复与两次存读")
	await end_home()
	print("SHUTTER_PAUSE ",checks," checks, ",failed," failures, ",saved.size()," PNG, ",completed," reloads")
	quit(int(failed>0))
