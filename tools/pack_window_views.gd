extends SceneTree
## 仅在隔离桌面离线取景。--upper 单独重拍二楼特写，不重写普通窗景。
const Views=preload("res://snow_street/window_views.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
func _initialize():
	if DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" or not "--isolated" in OS.get_cmdline_user_args():
		quit(2)
		return
	bake.call_deferred()

func bake():
	var app=preload("res://snow_street/stage.gd").new()
	app.add_child(preload("res://snow_street/district.scn").instantiate())
	var target:Viewport=root
	if "--upper" in OS.get_cmdline_user_args():
		# 窗口会被桌面工作区限宽。实际拍摄尺寸由离屏视口决定。
		var capture:=SubViewport.new()
		capture.size=Vector2i(2048,1280) if "--upper-2x" in OS.get_cmdline_user_args() else Vector2i(3072,1920)
		capture.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(capture)
		target=capture
	target.add_child(app)
	var lighting:=preload("res://snow_street/winter_sun.gd").new()
	lighting.install_street(app)
	var cam:=Camera3D.new()
	cam.fov=Views.FOV
	cam.far=320.
	app.add_child(cam)
	app.snow.hide()
	for child in app.district.get_children():
		if child.name.begins_with("Friend") or child.name.begins_with("Car"):child.hide()
	if "--upper" in OS.get_cmdline_user_args():
		await bake_upper(app,lighting,cam)
		return
	if "--stores" in OS.get_cmdline_user_args():
		await bake_shops(app,lighting,cam)
		return
	if "--tailor" in OS.get_cmdline_user_args():
		# 门口朝东。室内正面为 +Z，外景在街上转过了九十度。
		var pair:=Image.create(1024,1280,false,Image.FORMAT_RGB8)
		cam.position=Vector3(-61.68,1.54,42.92)
		cam.look_at(cam.position+Vector3.RIGHT)
		for j in 2:
			lighting.photo(app,float(j))
			for step in 3:await RenderingServer.frame_post_draw
			var shot:=root.get_texture().get_image()
			if not is_equal_approx(float(shot.get_width())/shot.get_height(),1.6):
				quit(3)
				return
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(1024,640,Image.INTERPOLATE_LANCZOS)
			pair.blit_rect(shot,Rect2i(0,0,1024,640),Vector2i(0,j*640))
		var glass:=PortableCompressedTexture2D.new()
		glass.keep_compressed_buffer=true
		glass.create_from_image(pair,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,.94)
		var rc:=ResourceSaver.save(glass,"res://snow_street/tailor_view.res")
		print("Tailor window pair ",rc)
		quit(rc)
		return
	# 四列五行将两套窗景装入一张最长边 4096 的图集，保持原有视角和宽高比。
	var atlas:=Image.create(4096,3200,false,Image.FORMAT_RGB8)
	for i in 20:
		var pose:Array=Views.VIEWS[i%10]
		lighting.photo(app,1. if i>=10 else 0.)
		cam.position=pose[0]
		cam.look_at(cam.position+pose[1])
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame:=root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGB8)
		frame.resize(1024,640,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(frame,Rect2i(0,0,1024,640),Vector2i(1024*(i%4),640*floori(i/4.)))
	atlas.save_jpg("res://builds/verify/north-window/window-views.jpg",.9)
	var tex:=PortableCompressedTexture2D.new()
	tex.keep_compressed_buffer=true
	tex.create_from_image(atlas,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,.952)
	var status:=ResourceSaver.save(tex,Views.ATLAS)
	print("Window views saved ",status)
	quit(status)

func upper_lights(app)->void:
	# 只改本次离线取景的街灯图副本。红、蓝通道分别控制灯下直射和雪地反射。
	var lights:Texture2D=app.surface.get_shader_parameter("lights")
	var field:=lights.get_image()
	if field.is_compressed():field.decompress()
	field.convert(Image.FORMAT_RGB8)
	var scale:=Vector2(field.get_size())/192.
	for lamp:Vector3 in [Vector3(-39.4,-37.8,2.9),Vector3(-58.7,-37.8,2.9),
			Vector3(-44.1,-35.7,2.55),Vector3(-53.9,-35.7,2.55),
			Vector3(-46.6,-32.,2.35),Vector3(-51.4,-32.,2.35)]:
		var center:=(Vector2(lamp.x,lamp.y)+Vector2(96.,96.))*scale
		var radius:=scale*lamp.z*2.
		for y in range(floori(center.y-radius.y),ceili(center.y+radius.y)):
			for x in range(floori(center.x-radius.x),ceili(center.x+radius.x)):
				var delta:=(Vector2(x+.5,y+.5)-center)/scale/lamp.z
				var fall:=exp(-delta.length_squared()*1.5)
				var c:=field.get_pixel(x,y)
				c.r=lerpf(c.r,1.,.65*fall)
				c.b=lerpf(c.b,1.,.84*fall)
				field.set_pixel(x,y,c)
	field.generate_mipmaps()
	app.surface.set_shader_parameter("lights",ImageTexture.create_from_image(field))

func bake_upper(app,lighting,cam:Camera3D)->void:
	# 与第 9 格共用锚点和广角投影。只保留特写能看到的一段，避免整张广角图常驻。
	var pose:Array=Views.VIEWS[9]
	cam.position=pose[0]
	cam.look_at(cam.position+pose[1])
	var capture:=cam.get_viewport() as SubViewport
	var size:=capture.size
	var region:=Rect2i(Vector2i(Views.UPPER_CROP.position*Vector2(size)),Vector2i(Views.UPPER_CROP.size*Vector2(size)))
	var pair:=Image.create(region.size.x,region.size.y*2,false,Image.FORMAT_RGB8)
	upper_lights(app)
	# 店内的原店员在深檐下。从同一批现成街坊借两位照看外摆，
	# 跟货架一起做深度测试。昼夜两张站位一致，避免黄昏交叠出半透明人影。
	for side in [-1.,1.]:
		var clerk:Node3D=app.keepers[2 if side<0. else 5].duplicate(0)
		app.add_child(clerk)
		clerk.position=Vector3(-49.+side*3.79,.025,-31.53 if side<0. else -32.08)
		clerk.rotation.y=-side*1.94
		clerk.get_node("Head").rotation.x=.11
		clerk.show()
	for hour in 2:
		# 沿用街区实际灯火、天空和雪面材质。斜阳照到屋檐，远山退入晚霞。
		var dusk:=.42 if hour==0 else .96
		lighting.photo(app,dusk)
		app.set_twilight(dusk)
		app.sky_shader.set_shader_parameter("night",.51 if hour==0 else .89)
		var ray:Vector4=lighting.orient(0,dusk,.88,false)
		lighting.grove.light(ray)
		app.surface.set_shader_parameter("sun_ray",ray)
		for step in 3:await RenderingServer.frame_post_draw
		var frame:=capture.get_texture().get_image()
		if frame.get_size()!=size:
			push_error("Upper window render size mismatch")
			quit(3)
			return
		frame.convert(Image.FORMAT_RGB8)
		pair.blit_rect(frame,region,Vector2i(0,hour*region.size.y))
	var tex:=PortableCompressedTexture2D.new()
	tex.keep_compressed_buffer=true
	tex.create_from_image(pair,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,.975)
	var status:=ResourceSaver.save(tex,Views.UPPER_LIGHT if size.x==2048 else Views.UPPER_PATH)
	print("Upper window saved ",status," full=",size," crop=",region," pair=",tex.get_size())
	quit(status)

func bake_shops(app,lighting,cam:Camera3D)->void:
	# 一个门口的三向视野，两侧沿街，正中朝外。每排先左、再正、最后右。
	# 各张来自同一相机位置，窗口转角处能连续重投影。变更朝向要同步 shop_glass.gdshaderinc。
	# 不把走到玻璃外的路人或临时摊主固化到白天和关门后的街景。
	for body in app.strollers+app.keepers+app.north_cars:body.hide()
	var out:=ProjectSettings.globalize_path("res://snow_street/shop_views")
	if DirAccess.make_dir_recursive_absolute(out)!=OK:quit(4);return
	var contact:=Image.create(1368,11*142,false,Image.FORMAT_RGB8)
	var w:=832
	var h:=520
	cam.fov=87.
	var count:=0
	for zone in range(Shops.FIRST,Shops.UPSTAIRS):
		if not Shops.interior(zone):continue
		var p:=Shops.street(zone)
		var normal:Vector3=Vector3.RIGHT if zone<18 and zone%2==0 or zone==22 else Vector3.LEFT if zone<18 or zone==23 else Vector3.BACK if zone<24 else Vector3.FORWARD
		cam.position=Vector3(p.x,1.44,p.y)
		var pair:=Image.create(w*3,h*2,false,Image.FORMAT_RGB8)
		for hour in 2:
			lighting.photo(app,float(hour))
			for view in 3:
				cam.look_at(cam.position+normal.rotated(Vector3.UP,(1-view)*PI*.5))
				for tick in 2:await RenderingServer.frame_post_draw
				var shot:=root.get_texture().get_image()
				if not is_equal_approx(float(shot.get_width())/shot.get_height(),1.6):
					quit(3);return
				shot.convert(Image.FORMAT_RGB8)
				shot.resize(w,h,Image.INTERPOLATE_LANCZOS)
				pair.blit_rect(shot,Rect2i(0,0,w,h),Vector2i(w*view,h*hour))
				shot.resize(228,142,Image.INTERPOLATE_LANCZOS)
				contact.blit_rect(shot,Rect2i(0,0,228,142),Vector2i(684*hour+228*view,142*(count%11)))
		var tex:=PortableCompressedTexture2D.new()
		tex.keep_compressed_buffer=true
		tex.create_from_image(pair,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,.91)
		var rc:=ResourceSaver.save(tex,"res://snow_street/shop_views/%02d.res"%zone)
		if rc!=OK:
			print("Store ",zone," save error ",rc)
			quit(rc);return
		count+=1
		if count%11==0:contact.save_jpg("res://builds/verify/north-window/shop-views-%d.jpg"%(count/11),.93)
		print("Store ",zone," ",p," ",normal)
	print("Shop window sets ",count)
	quit(0 if count==22 else 5)
