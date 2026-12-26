extends SceneTree
# 隔离启动，参数 -- --touch-preview。用触屏事件穿过 Viewport 的控件命中逻辑。
# 两种互斥模式：
# - 无头回归（默认）：--headless --audio-driver Dummy，只验证点击流程；root.size 恒为
#   64x64（--resolution 在无头下不生效），不能证明控件在实际窗口内，尺寸结论以图形路径为准。
# - 图形路径（--touch-window）：真实引擎视口，窗口大小由命令行 --resolution 指定，
#   --expect=WxH 传入期望尺寸；只能由 build_snow_street.ps1 -Phone 在 verify_render.ps1
#   的 Nobi.RenderTest 不可见桌面启动；实际 root.size 与物理窗口尺寸逐档核对，
#   每个控件中心经拉伸换算到物理窗口后仍须在画面内，错尺寸不得通过。
# 2026-12-23 新契约回归（独立QA GLM）：
# - 鹿角奶茶（28，有桌店）：触控进店 → 点单加减 → 确认下单扣款 → 触控入座 →
#   「一起享用」五只举杯分享一杯 → 起身 → 「堂食」保留购物车，结账后自动入座；
# - 无座店（田野集 16，仅原料）：触控进店后不得出现入座入口，强按也不落座（键鼠触控一致）；
# - 灯下大排档（19）：街上触控「外带」开本店点单；触控「进店」不得进店（露天席严格反例）。
# - 相册（snow-swipe23）：两张合成小 PNG（数字 id）；照片中心按下连续上滑 12×9px 松手后
#   能卷页且不开大图；轻点开大图、下一张翻页、返回保持页码与卷动位置。全程 root.push_input。
# 只允许静音后台运行（音频必须 Dummy）；APPDATA 必须指向隔离目录（禁真实存档，本工具不写存档）。
var app
var ui
var sim
var checks:=0
var failed:=0
var windowed:=false
var expect:=Vector2i.ZERO

func _initialize():
	var appdata:=OS.get_environment("APPDATA")
	if not appdata.to_lower().contains("verify"):
		printerr("ABORT: APPDATA 未指向隔离目录，拒绝运行以保护真实存档: ",appdata)
		quit(1)
		return
	run.call_deferred()

func expected()->Vector2i:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--expect="):
			var p:=a.substr(9).to_lower().split("x")
			if p.size()==2 and p[0].is_valid_int() and p[1].is_valid_int():
				return Vector2i(int(p[0]),int(p[1]))
	return Vector2i.ZERO

func summary():
	if windowed:
		print("Phone window size=%dx%d checks=%d errors=%d"%[expect.x,expect.y,checks,failed])
	else:
		print("Phone headless size=%dx%d checks=%d errors=%d size-proof=no"%[root.size.x,root.size.y,checks,failed])

func check(value:bool,msg:String):
	checks+=1
	if not value:
		failed+=1
		push_error(msg)

func wait_ui():
	app._update_view(.05)
	ui.render()
	for k in 4:await process_frame

func tap(b:Button):
	if not is_instance_valid(b) or not b.is_visible_in_tree():
		check(false,"触控目标未显示")
		return
	var xy:=b.get_global_transform_with_canvas()*(b.size/2.)
	check(root.get_visible_rect().has_point(xy),"超出画面 "+b.text)
	if windowed:
		# 控件中心经拉伸换算为窗口内物理像素（含 keep 黑边偏移），出界即失败。
		var phys:Vector2=root.get_final_transform()*xy
		check(Rect2(Vector2.ZERO,Vector2(DisplayServer.window_get_size())).has_point(phys),"物理窗口出界 "+b.text)
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=xy
		e.pressed=down
		root.push_input(e,true)
		await process_frame
	await wait_ui()

func find(title:String)->Button:
	for b in ui.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and (b.text.begins_with(title) or b.get_meta("product","")==title):return b
	return null

func thumb()->Button:
	for b in ui.find_children("PhotoThumbButton","Button",true,false):
		if b.is_visible_in_tree():return b
	return null

func view_btn(n:String)->Button:
	if not is_instance_valid(ui.album_viewer):return null
	for b in ui.album_viewer.find_children(n,"Button",true,false):
		if b.is_visible_in_tree():return b
	return null

# 13 位数字相片 id（与实拍同长度）：绝对系统微秒后 8 位 + 进程号后 3 位 + 序号 2 位。
# -Phone 的 headless 与各档 window 共用同一隔离 user://，靠进程号加微秒保证每次运行不重号；
# 生成结果仍要过唯一断言，遇重复宁可失败也不写覆盖。
func photo_id(n:int)->String:
	var us:int=int(Time.get_unix_time_from_system()*1000000.)%100000000
	return "%08d%03d%02d"%[us,OS.get_process_id()%1000,n]

func settle():
	for step in 500:
		sim.update(.05,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty()):break
	app._update_view(.05)
	for step in 12:sim.update(.05,Vector2.ZERO,true)
	await wait_ui()

func run():
	var user_args:=OS.get_cmdline_user_args()
	windowed="--touch-window" in user_args
	if not "--touch-preview" in user_args or not "builds/verify" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	if windowed==(DisplayServer.get_name()=="headless"):
		# 图形路径不得无头跑；无头回归也不得携带图形标记
		printerr("ABORT: --touch-window 只能由 -Phone 在隔离不可见桌面的真实视口运行，无头回归不得携带该标记")
		quit(2)
		return
	if AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 触控回归只允许静音 --audio-driver Dummy")
		quit(2)
		return
	if windowed:
		expect=expected()
		if expect.x<=0:
			printerr("ABORT: 图形路径必须同传 --expect=WxH（与 --resolution 一致）")
			quit(2)
			return
		for step in 12:await process_frame  # 等命令行 --resolution 的窗口尺寸生效
		check(Vector2i(root.size)==expect,"实际视口 root.size=%s ≠ 期望 %dx%d"%[root.size,expect.x,expect.y])
		var wsize:=Vector2i(DisplayServer.window_get_size())
		check(wsize==expect,"物理窗口 %s ≠ 期望 %dx%d"%[wsize,expect.x,expect.y])
		if failed:
			summary()
			quit(1)
			return
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	ui=app.ui
	sim=app.sim
	ui.motion_off=true
	app.tick(0.)
	await wait_ui()
	await tap(ui.compact)
	check(ui.touch.drawer.visible,"菜单")
	if not ui.touch.drawer.visible:
		quit(1)
		return
	await tap(find("冬日手帐"))
	check(ui.page=="手帐","手帐")
	check(ui.content.get_parent().get_v_scroll_bar().visible==false,"首屏应完整显示晚饭计划")
	await tap(find("收起"))
	var shop:=28
	for j in 5:
		sim.clear(j)
		sim.people[j].zone=0
		sim.people[j].p=sim.position_for(0,sim.Plan.Shops.street(shop),j)
	sim.minutes=840.
	await wait_ui()
	await tap(ui.touch.door)
	await settle()
	check(sim.people.all(func(a):return a.zone==shop),"进店")
	await tap(ui.touch.first)
	check(ui.page=="采买","点单")
	var before:int=sim.bag.money
	await tap(find("鹿角奶茶"))
	await tap(find("鹿角奶茶"))
	check(ui.orders.count()==2 and before==sim.bag.money,"加两份")
	await tap(find("−"))
	check(ui.orders.count()==1,"减一份")
	await tap(ui.orders.checkout)
	await settle()
	check(sim.bag.money==before-9,"扣款一次")
	await tap(ui.touch.sit)
	await settle()
	check(app.art.diners.size()==5,"五人落座")
	await tap(ui.touch.first)
	await tap(find("一起享用"))
	check(ui.page=="" and app.art.meal.cups.size()==5,"五只举杯")
	check(sim.bag.money==before-9 and not sim.bag.items(sim.selected).has("鹿角奶茶"),"分享一杯")
	if ui.page!="":  # 分享失败时页面仍开着，先收起再起身
		await tap(find("收起"))
	await tap(ui.touch.sit)
	await settle()
	await tap(ui.touch.first)
	await tap(find("鹿角奶茶"))
	await tap(find("堂食"))
	check(ui.orders.dine_after_order and ui.orders.count()==1 and sim.bag.money==before-9,"选堂食保留购物车")
	await tap(ui.orders.checkout)
	await settle()
	check(sim.bag.money==before-18 and app.art.diners.size()==5,"结账后五只自动入座")
	# ---- 无座店（田野集 16，只卖原料）：触控进店后不得入座 ----
	shop=16
	for j in 5:
		sim.clear(j)
		app.art.leave_table()
		sim.people[j].zone=0
		sim.people[j].p=sim.position_for(0,sim.Plan.Shops.street(shop),j)
	sim.selected=0
	await wait_ui()
	await tap(ui.touch.door)
	await settle()
	check(sim.people.all(func(a):return a.zone==shop),"进无座店")
	var sit_shown:bool=is_instance_valid(ui.touch.sit) and ui.touch.sit.is_visible_in_tree()
	check(not sit_shown,"无座店不应显示入座按钮")
	if sit_shown:
		await tap(ui.touch.sit)
		await settle()
	check(app.art.table_zone==-1 and app.art.diners.is_empty(),"无座店触控不得落座")
	# ---- 大排档（19）：街上触控外带可点单；触控进店不得进店 ----
	shop=19
	for j in 5:
		sim.clear(j)
		sim.people[j].zone=0
		sim.people[j].p=sim.position_for(0,sim.Plan.Shops.street(shop),j)
	await wait_ui()
	var first_btn:Button=ui.touch.first
	check(is_instance_valid(first_btn) and first_btn.is_visible_in_tree() and first_btn.text in ["外带","点单"],"街上触控应显示外带/点单")
	await tap(first_btn)
	check(ui.page=="采买" and ui.shop=="灯下大排档","大排档街上点单")
	await tap(find("收起"))
	var door_btn:Button=ui.touch.door
	if is_instance_valid(door_btn) and door_btn.is_visible_in_tree():
		await tap(door_btn)
		await settle()
	check(sim.people.all(func(a):return a.zone==0),"大排档触控不得进店")
	check(sim.actor().tasks.is_empty(),"大排档触控进店不得排队")
	# ---- 相册触屏回归（snow-swipe23）：合成相片；照片起手上滑能卷页不开大图；轻点开大图、翻页、返回保位 ----
	var ID_A:String=photo_id(1)
	var ID_B:String=photo_id(2)
	if not ui.touch.drawer.visible:
		await tap(ui.compact)
	await tap(find("冬日手帐"))
	check(ui.page=="手帐","手帐二进")
	await tap(find("相册"))
	check(ui.section_name=="留影","留影")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://winter_album"))
	for pic in [{"id":ID_A,"c":Color("2e6f4e")},{"id":ID_B,"c":Color("8c5032")}]:
		var img:=Image.create(96,64,false,Image.FORMAT_RGB8)
		img.fill(pic.c)
		img.fill_rect(Rect2i(0,0,24,16),Color("f7e6c4"))
		var pth:String=app.photo_path(pic.id)
		var fresh:bool=not FileAccess.file_exists(pth)
		check(fresh,"合成相片路径唯一 "+pic.id)  # 遇重复绝不写覆盖
		if fresh:
			check(img.save_png(pth)==OK,"合成相片写入 "+pic.id)
	sim.days.photos=[{"id":ID_A,"label":"合成·晨光"},{"id":ID_B,"label":"合成·黄昏"}]
	ui.photo_ix=0
	ui.rebuild()
	await wait_ui()
	var sc:ScrollContainer=ui.content.get_parent()
	sc.scroll_vertical=0
	await wait_ui()
	var thumb:Button=thumb()
	check(thumb!=null,"相册缩略图")
	if thumb!=null:
		# 从照片中心按下、连续 12 个 InputEventScreenDrag 每次上移 9、松手：能卷页且不开大图。
		var start:int=sc.scroll_vertical
		var pt:Vector2=thumb.get_global_transform_with_canvas()*(thumb.size/2.)
		check(root.get_visible_rect().has_point(pt),"缩略图在画面内")
		var down:=InputEventScreenTouch.new()
		down.index=0
		down.pressed=true
		down.position=pt
		root.push_input(down,true)
		for k in 2:await process_frame
		for i in 12:
			var drag:=InputEventScreenDrag.new()
			drag.index=0
			drag.relative=Vector2(0,-9)
			pt+=drag.relative
			drag.position=pt
			root.push_input(drag,true)
			for k in 2:await process_frame
		var up:=InputEventScreenTouch.new()
		up.index=0
		up.pressed=false
		up.position=pt
		root.push_input(up,true)
		for k in 2:await wait_ui()
		print("SWIPE ",start,"->",sc.scroll_vertical," open=",ui.album_view_open()," max=",sc.get_v_scroll_bar().max_value)
		# 无头视口不能证明实际窗口内的触控拖动与渲染路径，滚动手感只在真实视口核对。
		if windowed:
			check(not ui.album_view_open(),"照片上滑不开大图")
			check(sc.scroll_vertical>start,"照片上滑能卷页 %d→%d"%[start,sc.scroll_vertical])
		if ui.album_view_open():  # 修复前上滑可能误开大图，恢复已知状态再做轻点分支
			await tap(view_btn("AlbumBack"))
			await wait_ui()
		var sb:VScrollBar=sc.get_v_scroll_bar()
		# ScrollContainer 的可滚动上限是 max_value-page，不是 max_value；旧断言把内容高度误当成上限。
		var limit:int=maxi(0,int(floor(sb.max_value-sb.page)))
		check(limit>0,"留影应保留可卷动范围（max %.1f - page %.1f）"%[sb.max_value,sb.page])
		var keep:int=mini(60,limit)
		sc.scroll_vertical=keep
		await wait_ui()
		check(sc.scroll_vertical==keep,"预设卷动 %d/%d（max %.1f - page %.1f）"%[keep,limit,sb.max_value,sb.page])
		await tap(thumb)
		check(ui.album_view_open(),"轻点开大图")
		if ui.album_view_open():
			check(ui.album_viewer.current_index()==0,"大图起手第一张")
			var nxt:Button=view_btn("AlbumNext")
			check(nxt!=null and not nxt.disabled,"下一张可点")
			await tap(nxt)
			check(ui.album_viewer.current_index()==1 and ui.photo_ix==1,"翻到第二张")
			var back:Button=view_btn("AlbumBack")
			check(back!=null,"返回入口")
			await tap(back)
			for k in 4:await wait_ui()
		check(not ui.album_view_open(),"返回已关大图")
		check(ui.photo_ix==1,"返回保持页码")
		check(sc.scroll_vertical==keep,"返回保持卷动 %d vs %d"%[sc.scroll_vertical,keep])
	summary()
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
