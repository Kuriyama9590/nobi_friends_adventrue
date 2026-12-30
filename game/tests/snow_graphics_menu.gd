extends SceneTree
## 用生活场景和视口输入走两个设置入口。可分别带 --mobile-budget、--touch-preview 或都不带。
var game
var ui
var checks:=0
var failures:=0
var touch:=false
var output:=""

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	output=OS.get_environment("APPDATA").replace("\\","/").simplify_path()+"/"
	var data:=output.to_lower()
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	if "--isolated" not in flags or "--free-life" not in flags or not "/builds/verify/" in data \
			or not user.begins_with(data) or AudioServer.get_driver_name()!="Dummy":
		printerr("请在独立验证目录用 --isolated --free-life 和 Dummy 运行")
		quit(2)
		return
	touch="--touch-preview" in flags
	run.call_deferred()

func check(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)
	return ok

func settle()->void:
	for i in 4:await process_frame

func shot(tag:String)->void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(not frame.is_empty() and frame.save_png(output+tag+".png")==OK,"实拍 "+tag)

func rect(c:Control)->Rect2:
	return c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)

func find_button(parent:Node,word:String)->Button:
	for b:Button in parent.find_children("*","Button",true,false):
		if b.text==word and b.is_visible_in_tree() and not b.disabled:return b
	return null

func press(parent:Node,word:String)->void:
	var b:=find_button(parent,word)
	if not check(b!=null,"找到可用按钮 "+word):return
	var at:=rect(b).get_center()
	var budget=game.mobile_budget
	var before:=[budget.quality,budget.fps_limit]
	var option:=b.toggle_mode
	for down in [true,false]:
		if touch:
			var event:=InputEventScreenTouch.new()
			event.index=1
			event.position=at
			event.pressed=down
			root.push_input(event,true)
		else:
			var event:=InputEventMouseButton.new()
			event.position=at
			event.global_position=at
			event.button_index=MOUSE_BUTTON_LEFT
			event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
			event.pressed=down
			root.push_input(event,true)
		if down and option:
			await process_frame
			check(before==[budget.quality,budget.fps_limit],"按住尚未改档 "+word)
		elif not down and option:
			check(b.button_pressed,"抬起即选中 "+word)
			check_selected(parent)
	await settle()

func check_layout(host:Control,area:Rect2)->void:
	var others:Array[Button]=[]
	for b:Button in host.find_children("*","Button",true,false):
		if not b.is_visible_in_tree():continue
		var bounds:=rect(b)
		check(area.encloses(bounds) and root.get_visible_rect().encloses(bounds),"完整显示 "+b.text)
		for other in others:
			check(not bounds.intersects(rect(other)),"按钮不相交 "+b.text+" / "+other.text)
		others.append(b)

func check_selected(box:Control)->void:
	var fps:String="%d 帧"%game.mobile_budget.fps_limit
	var quality:String=["轻量","标准","高清"][game.mobile_budget.quality]
	var labels:=[]
	for label:Label in box.find_children("*","Label",true,false):labels.append(label.text)
	check("帧率上限" in labels and "画面质量" in labels,"两项标题")
	check("当前  "+fps in labels and "当前  "+quality in labels,"当前生效值 "+fps+" "+quality)
	check(Engine.max_fps==game.mobile_budget.fps_limit,"引擎帧率上限同步")
	check(is_equal_approx(root.mesh_lod_threshold,game.mobile_budget.LOD[game.mobile_budget.quality]),"视口画质同步")
	for word in ["30 帧","45 帧","60 帧","轻量","标准","高清"]:
		var b:=find_button(box,word)
		check(b!=null and b.button_pressed==(word in [fps,quality]),"选中态 "+word)

func exercise(box:Control,tag:String)->void:
	check_selected(box)
	await shot(tag)
	for label:Label in box.find_children("*","Label",true,false):
		check(rect(box).encloses(rect(label)) and label.size.x>=label.get_minimum_size().x,"标题和提示完整 "+label.text)
	var revision:int=ui.album_layout
	# 上一个入口可能刚刚被内存警报降到轻量。确保下列每次点击都要真正换档。
	if game.mobile_budget.fps_limit==30:await press(box,"60 帧")
	if game.mobile_budget.quality==0:await press(box,"标准")
	for word in ["30 帧","轻量","45 帧","标准","60 帧","高清"]:
		var b:=find_button(box,word)
		if not check(b!=null and b.size.x>=90 and b.size.y>=70,"横屏热区 "+word):return
		check(not b.button_pressed,"切档前未选中 "+word)
		await press(box,word)
		if not check(is_instance_valid(box) and ui.album_layout==revision,"切档不重建页面"):return
		check(b.button_pressed,"点中 "+word)
		check_selected(box)
		if word in ["轻量","标准","高清"]:
			print("GRAPHICS_INPUT ",tag," ",("touch" if touch else "mouse")," ",word," ",game.mobile_budget.fps_limit)
	await shot(tag+"-high")
	game._notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
	await settle()
	check(game.mobile_budget.quality==0,"内存警报降至轻量")
	check_selected(box)
	await shot(tag+"-warning")
	await press(box,"45 帧")
	check_selected(box)
	var prefs:=ConfigFile.new()
	check(prefs.load(game.PREFS)==OK and prefs.get_value("graphics","quality")==2 and prefs.get_value("graphics","fps_limit")==45,"警报后改帧率保留高清偏好")

func run()->void:
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.tale.begin_daily()
	game._update_view()
	ui=game.ui
	ui.motion_off=true
	ui.render()
	ui.toggle_menu()
	await settle()
	var drawer=ui.drawer
	var panel:Control=drawer.drawer
	var mobile:bool=game.mobile_budget.active
	var shutter:=rect(drawer.photo_button)
	await press(panel,"存档与设置")
	check(drawer.options.is_visible_in_tree() and not drawer.main.visible,"进入设置")
	check(drawer.photo_button.is_visible_in_tree() and rect(drawer.photo_button)==shutter,"拍照位置不变")
	for word in ["保存","继续上次","备份与同步","复位","切换俯视","隐藏界面","全员集合","停止本队"]:
		check(find_button(panel,word)!=null,"保留 "+word)
	check(ui.pause_button.is_visible_in_tree() and ui.slider.is_visible_in_tree(),"暂停和镜头高度")
	check_layout(panel,rect(panel))
	var pace:float=game.sim.pace
	await press(panel,ui.pause_button.text)
	ui.render()
	check((game.sim.pace==0.)!=(pace==0.) and drawer.options.visible,"切换暂停不离开设置")
	await press(panel,ui.pause_button.text)
	ui.render()
	check(game.sim.pace==pace and drawer.options.visible,"恢复时间")
	check(drawer.life_card.is_visible_in_tree()!=mobile,"仅手机设置替换生活入口")
	for b:Button in ui.roster:check(b.is_visible_in_tree()!=mobile,"人像显隐")
	if mobile:
		if check(drawer.graphics!=null and drawer.graphics.is_visible_in_tree(),"设置首屏分档"):
			await exercise(drawer.graphics,"graphics-menu")
	else:check(drawer.graphics==null,"桌面没有手机分档")
	await press(panel,"返回菜单")
	check(drawer.main.visible and drawer.life_card.is_visible_in_tree() and drawer.choose_title.visible and drawer.person.visible,"返回还原生活卡和人像说明")
	for b:Button in ui.roster:check(b.is_visible_in_tree(),"人像恢复")
	await shot("graphics-return")
	await press(panel,"时光")
	await press(ui.content,"声音与操作")
	check(ui.page=="时光" and ui.daily.clock_tab=="声音与操作","打开声音与操作")
	var controls:=ui.content.get_node_or_null("MobileGraphics") as Control
	if mobile:
		if check(controls!=null,"时光页分档"):
			check_layout(controls,rect(ui.content.get_parent()))
			await exercise(controls,"graphics-clock")
		check(find_button(ui.content,"复制诊断记录")!=null,"诊断入口")
	else:check(controls==null,"普通模式保留时光原布局")
	var notes:=""
	for l:Label in ui.content.find_children("*","Label",true,false):notes+=l.text
	if ui.phone:
		check("摇杆移动" in notes and "单指滑动旋转" in notes and "双指捏合缩放" in notes,"手机手势提示")
		check(not "画路线" in notes and not "轻点空地" in notes and find_button(ui.content,"点地走动")==null,"无旧手机提示")
		var scroll:ScrollContainer=ui.content.get_parent()
		scroll.scroll_vertical=roundi(scroll.get_v_scroll_bar().max_value)
		await settle()
		await shot("graphics-gestures")
	else:check(find_button(ui.content,"点地走动")!=null and "画路线" in notes,"保留桌面操作")
	ui.toggle_menu()
	await settle()
	await press(panel,"存档与设置")
	if mobile and drawer.graphics:check_selected(drawer.graphics)
	ui.toggle_menu()
	ui.toggle_menu()
	await settle()
	check(drawer.life_card.is_visible_in_tree() and not drawer.options.visible,"直接收起再打开恢复主菜单")
	game.free()
	await settle()
	print("GRAPHICS_MENU ",checks," checks, ",failures," failures")
	quit(int(failures>0))
