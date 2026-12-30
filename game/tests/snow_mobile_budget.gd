extends SceneTree
## 手机画面档、启动峰值与菜单图集。隔离渲染只记本机耗时，不把它当作手机帧率。
const Art=preload("res://snow_street/menu_art.gd")
const Paper=preload("res://snow_street/winter_paper.gd")
const Budget=preload("res://snow_street/mobile_budget.gd")
const BOOK:="res://snow_street/lookbook.res"
var g
var total:=0
var failed:=0
var output:=""
var render:=false

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	output=OS.get_environment("APPDATA").replace("\\","/").simplify_path()+"/"
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	if not ["--isolated","--touch-preview","--mobile-budget","--free-life"].all(func(s):return s in flags) or not output.to_lower().begins_with(base) or not user.begins_with(output.to_lower()) or AudioServer.get_driver_name()!="Dummy":
		printerr("请在独立 builds/verify 目录用 Dummy 运行")
		quit(2)
		return
	render=DisplayServer.get_name()!="headless"
	run.call_deferred()

func check(ok:bool,label:String)->void:
	total+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)

func settle(count:=5)->void:
	for i in count:await process_frame
	if render:await RenderingServer.frame_post_draw

func check_throttle()->void:
	var b:Budget=g.mobile_budget
	var cap:=b.ceiling
	var area:=root.get_visible_rect()
	check(b.active and not b.light and Engine.max_fps==30,"标准画面与 30 帧目标")
	check(root.msaa_3d==Viewport.MSAA_4X and root.mesh_lod_threshold==2.5,"标准档四倍边缘采样")
	check(is_equal_approx(root.scaling_3d_scale,cap) and cap<=1. and cap>=.24,"分辨率上限")
	check(root.size.y*cap<=721. and root.size.x*root.size.y*cap*cap<=1100001.,"标准档像素预算")
	for i in 65:b.frame(g,1./30.)
	b.frame(g,3.)
	for i in 125:b.frame(g,1./30.)
	check(is_equal_approx(root.scaling_3d_scale,cap),"一次切后台不触发持续降档")
	b._resize(g)
	for i in 43:b.frame(g,.05)
	check(is_equal_approx(root.scaling_3d_scale,cap),"慢一段先观察")
	for i in 42:b.frame(g,.05)
	check(is_equal_approx(root.scaling_3d_scale,.9*cap),"持续两段低帧降一档")
	for i in 180:b.frame(g,.25)
	check(is_equal_approx(root.scaling_3d_scale,.7*cap),"极慢时仍有清晰度下限")
	# 结束最后一个混有慢帧的窗口后再从整段开始计时。
	for i in 12:
		if b.frames==0:break
		b.frame(g,.25)
	for i in 300:b.frame(g,1./30.)
	check(is_equal_approx(root.scaling_3d_scale,.7*cap),"短暂恢复不来回抖动")
	for i in 70:b.frame(g,1./30.)
	check(is_equal_approx(root.scaling_3d_scale,.75*cap),"流畅十二秒逐步恢复")
	for i in 2500:b.frame(g,1./30.)
	check(is_equal_approx(root.scaling_3d_scale,cap),"上调不超过预算")
	for i in 100:b.frame(g,.05)
	var before:=root.scaling_3d_scale
	b.memory_warning(g)
	var reduced:=root.scaling_3d_scale
	b.memory_warning(g)
	check(b.light and reduced<=before and is_equal_approx(reduced,root.scaling_3d_scale),"重复内存警报不反向增加分辨率")
	check(root.size.y*reduced<=541. and root.size.x*root.size.y*reduced*reduced<=610001.,"轻量档像素预算")
	check(area==root.get_visible_rect() and b.display==root.size,"不缩小 UI 或触屏坐标")
	b.toggle(g)

func check_options()->void:
	var b:Budget=g.mobile_budget
	var area:=root.get_visible_rect()
	var prefs:=ConfigFile.new()
	prefs.load(g.PREFS)
	prefs.set_value("sound","music",false)
	prefs.set_value("camera","view",[1.,2.,3.,.5])
	check(prefs.save(g.PREFS)==OK,"预置独立的声音和镜头偏好")
	for level:int in [2,0,1]:
		b.set_quality(g,level)
		var scale:float=root.scaling_3d_scale
		var height:float=[540.,720.,1080.][level]
		var pixels:float=[610000.,1100000.,2400000.][level]
		check(b.quality==level and root.mesh_lod_threshold==[4.,2.5,1.5][level],"切换画质和网格细节 %d"%level)
		check(root.size.y*scale<=height+1. and root.size.x*root.size.y*scale*scale<=pixels+1.,"像素预算 %d"%level)
		check(is_equal_approx(root.texture_mipmap_bias,-log(scale)/log(2.)),"缩放同步纹理采样 %d"%level)
		check(root.msaa_3d==(Viewport.MSAA_DISABLED if level==0 else Viewport.MSAA_4X),"几何边缘采样 %d"%level)
		check(root.screen_space_aa==(Viewport.SCREEN_SPACE_AA_FXAA if level==0 else Viewport.SCREEN_SPACE_AA_DISABLED),"轻量边缘处理 %d"%level)
		for limit:int in [30,45,60]:
			b.set_fps(g,limit)
			check(Engine.max_fps==limit and b.fps_limit==limit and root.get_visible_rect()==area and is_equal_approx(scale,root.scaling_3d_scale),"画质 %d 帧率 %d 不改界面"%[level,limit])
			check(prefs.load(g.PREFS)==OK and prefs.get_value("graphics","fps_limit")==limit and prefs.get_value("graphics","quality")==level,"分档持久化 %d/%d"%[level,limit])
	check(not prefs.get_value("sound","music") and prefs.get_value("camera","view")==[1.,2.,3.,.5],"保留声音与镜头设置")
	b.set_quality(g,99)
	b.set_fps(g,0)
	check(b.quality==1 and b.fps_limit==60 and Engine.max_fps==60,"不接受未列出的画质或帧率")
	for i in 165:b.frame(g,1./40.)
	check(is_equal_approx(root.scaling_3d_scale,.9*b.ceiling),"60 帧目标下连续 40 帧会降分辨率")
	b.set_fps(g,45)
	check(b.slow==0 and b.fast==0 and b.frames==0 and is_equal_approx(root.scaling_3d_scale,.9*b.ceiling),"切换帧率只重置采样窗口")
	for i in 580:b.frame(g,1./45.)
	check(is_equal_approx(root.scaling_3d_scale,.95*b.ceiling),"45 帧目标第一个稳定窗口只回升五个百分点")
	for i in 580:b.frame(g,1./45.)
	check(is_equal_approx(root.scaling_3d_scale,b.ceiling),"45 帧目标稳定后恢复")
	b.set_quality(g,2)
	b.memory_warning(g)
	b.set_fps(g,60)
	prefs.load(g.PREFS)
	check(b.quality==0 and prefs.get_value("graphics","quality")==2 and prefs.get_value("graphics","fps_limit")==60,"内存警报后调整帧率不写回临时画质")

func restart_options()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	await settle()
	check(g.mobile_budget.quality==2 and Engine.max_fps==60 and root.msaa_3d==Viewport.MSAA_4X,"重开后恢复玩家的高清和 60 帧")
	g.free()
	await settle()
	var prefs:=ConfigFile.new()
	prefs.set_value("graphics","light",true)
	prefs.set_value("graphics","fps_limit","60")
	prefs.set_value("graphics","quality",-1)
	check(prefs.save("user://winter_camera.cfg")==OK,"写入旧档和无效值")
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	await settle()
	check(g.mobile_budget.light and Engine.max_fps==30 and root.msaa_3d==Viewport.MSAA_DISABLED,"无效值回退到旧档偏好与默认帧率")
	g.free()
	await settle()

func live_sheets()->Array:
	return (Art.SHEETS+[Art.SCENES,BOOK]).filter(func(path):return ResourceLoader.has_cached(path))

func report(tag:String)->void:
	print("SHEETS ",tag," ",live_sheets()," gfx_MiB=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.)

func market()->void:
	var ui=g.ui
	ui.motion_off=true
	ui.show_page("生活")
	await settle()
	check(ui.page=="生活" and not ui.letterhead.visible and ui.letterhead.texture==null,"生活页不持有隐藏的店招")
	ui.show_page("")
	await settle()
	g.sim.actor().zone=16
	g.sim.actor().p=Vector2(9.58,2.78)
	g._update_view(.01)
	await settle()
	report("柜台")
	for i in 2:
		var start:=Time.get_ticks_usec()
		ui.show_page("采买")
		print("MARKET_OPEN ",i," us=",Time.get_ticks_usec()-start)
		await settle()
		report("采买")
		check(ui.page=="采买" and ui.letterhead.is_visible_in_tree() and ui.letterhead.texture!=null,"柜台与店招 %d"%i)
		var pictures:=0
		for art in ui.content.find_children("*","TextureRect",true,false):
			if art.texture is AtlasTexture and art.texture.atlas.resource_path in Art.SHEETS:pictures+=1
		check(pictures>0,"商品图已显示 %d"%pictures)
		if render and i==0:
			check(root.get_texture().get_image().save_png(output+"market.png")==OK,"采买图集实拍")
		ui.show_page("")
		if i==1:ui.show_page("衣橱")
		await settle()
		if i==1:
			check(ui.page=="衣橱" and ui.panel.visible and ui.content.get_child_count()>0,"连续收起和切页不清空新内容")
			ui.show_page("")
			await settle()
		report("关页")
		check(not ui.panel.visible and ui.letterhead.texture==null and live_sheets().is_empty(),"关页退场后释放不再使用的图集 %d"%i)

func gallery()->void:
	var cards:Array=[]
	var missing:=[]
	for i in Art.ITEMS.size():
		var picture:=Art.image(Art.ITEMS[i])
		var atlas:=picture.atlas
		if not atlas or atlas.resource_path!=Art.SHEETS[i/25] or not Rect2(Vector2.ZERO,atlas.get_size()).encloses(picture.region):missing.append(i)
		cards.append(picture)
	check(missing.is_empty() and cards.size()==100,"四张图集全部商品对应正确 "+str(missing))
	var plate=Paper.new()
	var parent:=Control.new()
	root.add_child(parent)
	plate.mount(parent,"look",g.ui.regular,g.ui.bold,2)
	plate.refresh(true,"冬装","2")
	check(plate.costumes!=null and plate.costumes.resource_path==BOOK,"服装缩略图沿用原图集")
	parent.free()
	cards.clear()

func run()->void:
	var previous:=[root.scaling_3d_scale,root.msaa_2d,root.msaa_3d,root.mesh_lod_threshold,Engine.max_fps,root.screen_space_aa,root.texture_mipmap_bias]
	var early:=Budget.new()
	early.restore(null)
	check(not early.active,"首帧装配前退出")
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	await process_frame
	g.tale.begin_daily()
	g._update_view()
	g.ui.render()
	await settle()
	report("小家")
	check(live_sheets().is_empty(),"小家开场没有预读商品和衣橱大图")
	check_throttle()
	await market()
	gallery()
	await settle()
	check(live_sheets().is_empty(),"所有手绘小图关闭后都能回收")
	check_options()
	print("VIEW_SAVED initial=",previous," local=",g.mobile_budget.prior)
	g.free()
	await settle()
	await restart_options()
	var restored:=[root.scaling_3d_scale,root.msaa_2d,root.msaa_3d,root.mesh_lod_threshold,Engine.max_fps,root.screen_space_aa,root.texture_mipmap_bias]
	print("VIEW_RESTORED ",restored)
	check(previous==restored,"离开生活场景还原窗口设置")
	print("MOBILE_BUDGET ",total," checks, ",failed," failures")
	quit(int(failed>0))
