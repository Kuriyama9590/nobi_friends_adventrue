extends SceneTree
## 开发时限定 user:// 在 game/builds/verify/，出包时限定在本次 project 的同级 appdata。
## --headless --audio-driver Dummy --script <绝对路径> -- --isolated [--window-close|--android-back]
## 检查真正的封面入口与退出，退出前留出时间让混音线程处理 stop。
const LIFE := "res://snow_street/life.tscn"

func _initialize() -> void:
	run.call_deferred()

func fail(message:String) -> void:
	printerr("PACK_TITLE_FAIL ",message)
	quit(1)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var folder:=OS.get_environment("APPDATA").replace("\\","/").simplify_path().to_lower().trim_suffix("/")
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").to_lower().trim_suffix("/")
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower().trim_suffix("/")
	var dev:=folder.begins_with(project+"/builds/verify/")
	var staged:=project.ends_with("/project") and folder==project.get_base_dir()+"/appdata"
	if not (dev or staged) or not user.begins_with(folder+"/") or "--isolated" not in args or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		fail("需要后台静音隔离环境")
		return
	if staged and (ProjectSettings.get_setting("application/config/name")!="五小只过圣诞" or ProjectSettings.get_setting("application/run/main_scene")!=LIFE):
		fail("打包主场景或工程名不符")
		return
	if change_scene_to_file(LIFE)!=OK:
		fail("无法进入小屋")
		return
	await scene_changed
	var g=current_scene
	for i in 120:await process_frame
	if not g.title.active or not g.handles_close or g.welcome.active or not g.title.panel.visible or not g.title.panel.start.is_visible_in_tree():
		fail("封面没有单独接管首次启动")
		return
	if not g.music.lead.playing or g.music.lead.stream_paused or g.music.theme!="bedtime" or g.music.amount<=.05:
		fail("封面旋律未播放")
		return
	if "--window-close" in args:g.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	elif "--android-back" in args:g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	else:g.title.panel.quit_button.pressed.emit()
	if not g.closing or g.music.lead.playing:
		fail("退出没有关停音乐")
		return
	print("PACK_TITLE_OK")
	await create_timer(2.).timeout
	fail("退出超时")
