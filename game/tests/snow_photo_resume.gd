extends "res://tests/snow_resume_process.gd"
## 同一个隔离目录启动两次。首轮在合影落下前按保存，次轮从正式封面打开这份手动档。
## 必须由 verify_render.ps1 在隐藏桌面运行。此用例验证真实 PNG、相册索引与合影重入。
const MARK:="user://photo_resume_expected.cfg"

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var dir:=OS.get_user_data_dir().replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify/lounge-").replace("\\","/").to_lower()
	if DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" or not dir.begins_with(base) or "--isolated" not in flags or "--photo-resume" not in flags or "--free-life" in flags:
		quit(2)
		return
	phase="restart" if FileAccess.file_exists(MARK) else "capture"
	verify_photo.call_deferred()

func photo_key(k:Key,ctrl:=false)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k
		e.ctrl_pressed=ctrl
		e.pressed=down
		root.push_input(e,true)

func verify_photo()->void:
	if change_scene_to_file("res://snow_street/life.tscn")!=OK:
		quit(3)
		return
	await scene_changed
	game=current_scene
	game.set_process(false)
	for i in 4:await process_frame
	expect(game.title.active and not game.title.daily,"圣诞故事入口")
	var title=game.title.panel
	if phase=="capture":
		expect(not title.resume.visible,"全新档")
		title.start.pressed.emit()
		if game.welcome.active:
			game.welcome.panel.edit.text="合影接续"
			game.welcome.panel.opt.button_pressed=false
			game.welcome.submit()
		expect(play("photo"),"从开场抵达合影选择")
		if game.eve.active:await save_at_shutter()
	else:
		expect(note.load(MARK)==OK,"读取独立对照")
		expect(title.manual.visible,"手动档在封面可用")
		title.manual.pressed.emit()
		await process_frame
		await replay_photo()
	print("PHOTO_RESUME ",phase," ",checks," checks ",failures," failures")
	quit(int(failures>0))

func save_at_shutter()->void:
	var eve=game.eve
	expect(eve.story.phase=="pick" and game.sim.days.photos.is_empty(),"提问时还没有照片")
	photo_key(KEY_1)
	expect(eve.story.result=="center","把中间让出来")
	for i in 130:
		game._process(.05)
		if eve.story.phase=="snap" and eve.story.u()>=.55:break
	expect(eve.story.phase=="snap" and not eve.photo_done,"快门还没落下")
	photo_key(KEY_S,true)
	expect(eve.pending_save and not FileAccess.file_exists(game.user_save),"存档等相片写完")
	for i in 8:
		game._process(.05)
		if eve.capturing:break
	expect(eve.capturing and not game.story_log.entry.visible,"快门已触发，总览已隐藏")
	for i in 3:await RenderingServer.frame_post_draw
	expect(not eve.capturing and not eve.pending_save and FileAccess.file_exists(game.user_save),"相片与手动档都已写完")
	var photo:String=game.keepsake.photo_id()
	expect(not photo.is_empty() and game.sim.days.photos.size()==1 and game.sim.days.photos[0].id==photo,"相册里这张就是主线合影")
	if photo.is_empty():return
	var path:String=game.photo_path(photo)
	var picture:=Image.load_from_file(ProjectSettings.globalize_path(path))
	expect(picture!=null and picture.get_size()==root.size,"合影原图可打开且尺寸正确")
	expect(game.sim.days.eve.last("photo")=="","快门后尚未播完，不提前收结尾")
	note.set_value("photo","id",photo)
	note.set_value("photo","digest",FileAccess.get_sha256(path))
	note.set_value("photo","slot",FileAccess.get_sha256(game.user_save))
	note.set_value("photo","story_log",game.sim.story_log.duplicate(true))
	expect(note.save(MARK)==OK,"记录首轮进度")
	game.autosave.active=false

func replay_photo()->void:
	var photo:String=note.get_value("photo","id","")
	var log:Array=note.get_value("photo","story_log",[])
	var eve=game.eve
	expect(game.autosave.loaded==game.user_save and game.tale.st.key=="photo" and game.tale.action=="scene","读手动档回到合影邀请")
	expect(game.sim.story_log.slice(0,log.size())==log and not log.is_empty(),"保留退出前实际看到的对白")
	expect(game.sim.days.eve.last("photo")=="" and game.keepsake.photo_id()==photo and not photo.is_empty(),"保留这张照片，未替玩家定结尾")
	game.tale.choose()
	expect(eve.active and eve.photo_done and eve.story.phase=="invite","重入时保留冲印标记")
	if not eve.active:return
	expect(play("photo"),"再次走到选项")
	photo_key(KEY_1)
	for i in 200:
		if not eve.active:break
		game._process(.05)
		if eve.capturing:await RenderingServer.frame_post_draw
	expect(not eve.active and game.sim.days.eve.last("photo")=="center","播完才登记结尾")
	expect(game.sim.days.photos.size()==1 and game.keepsake.photo_id()==photo,"重入合影不重复冲印")
	expect(DirAccess.get_files_at("user://winter_album").size()==1 and FileAccess.get_sha256(game.photo_path(photo))==note.get_value("photo","digest"),"相册只有一张且文件内容相同")
	expect(FileAccess.get_sha256(game.user_save)==note.get_value("photo","slot"),"没有改写手动档")
