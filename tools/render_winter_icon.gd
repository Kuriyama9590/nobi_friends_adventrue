extends SceneTree
## 从同一张美术图生成窗口、安卓启动器和 Windows 图标。只在独立暂存目录中工作。
func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if (DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or
			args.size()!=2 or args[0]!="--winter-icon" or
			ProjectSettings.get_setting("application/config/name")!="五小只过圣诞"):
		quit(2)
		return
	var src:=Image.new()
	var art:=FileAccess.get_file_as_string(args[1])
	if src.load_svg_from_string(art,2.)!=OK:
		quit(3)
		return
	var icon:=Image.create_from_data(src.get_width(),src.get_height(),false,src.get_format(),src.get_data())
	icon.resize(512,512,Image.INTERPOLATE_LANCZOS)
	if icon.save_png("res://winter_icon.png")!=OK:
		quit(4)
		return
	# 安卓自适应图标允许裁成圆形或圆角方形。向外延展夜空，避免帽子与围巾被裁掉。
	var side:=320
	var rim:=(432-side)>>1
	var adaptive:=Image.create(432,432,false,Image.FORMAT_RGBA8)
	icon.resize(side,side,Image.INTERPOLATE_LANCZOS)
	for y in 432:
		for x in 432:
			adaptive.set_pixel(x,y,icon.get_pixel(clampi(x-rim,0,side-1),clampi(y-rim,0,side-1)))
	if adaptive.save_png("res://winter_adaptive.png")!=OK:
		quit(5)
		return
	# 支持系统主题色的启动器只读取透明度。保留帽檐、眼睛与围巾的负形。
	var sky:=art.find("</defs>")
	var figure:=art.find("<g id=\"snow_friend\">")
	var mark:=Image.new()
	if sky<0 or figure<=sky or mark.load_svg_from_string(art.left(sky+7)+art.substr(figure),2.)!=OK:
		quit(5)
		return
	mark.resize(side,side,Image.INTERPOLATE_LANCZOS)
	adaptive.fill(Color.TRANSPARENT)
	for y in side:
		for x in side:
			var c:=mark.get_pixel(x,y)
			var alpha:=smoothstep(.41,.69,c.g)
			if y<80:alpha=maxf(alpha,.74*smoothstep(.3,.6,c.r))
			if absi(x-160)>70 and y>158 and y<202:alpha=1.
			adaptive.set_pixel(x+rim,y+rim,Color(1.,1.,1.,alpha*c.a))
	if adaptive.save_png("res://winter_monochrome.png")!=OK:
		quit(5)
		return
	var ico:=FileAccess.open("res://../WinterDemo.ico",FileAccess.WRITE)
	if ico==null:
		quit(6)
		return
	var sizes:=[256,128,64,48,32,24,16]
	var entries:Array[PackedByteArray]=[]
	ico.store_16(0)
	ico.store_16(1)
	ico.store_16(sizes.size())
	var offset:=6+16*sizes.size()
	for side_px:int in sizes:
		var thumb:=Image.create_from_data(src.get_width(),src.get_height(),false,src.get_format(),src.get_data())
		thumb.resize(side_px,side_px,Image.INTERPOLATE_LANCZOS)
		var png:=thumb.save_png_to_buffer()
		entries.append(png)
		ico.store_8(side_px%256)
		ico.store_8(side_px%256)
		ico.store_16(0)
		ico.store_16(1)
		ico.store_16(32)
		ico.store_32(png.size())
		ico.store_32(offset)
		offset+=png.size()
	for png in entries:ico.store_buffer(png)
	ico.close()
	if not arrival(args[1].get_base_dir()) or not write_notices():
		quit(7)
		return
	print("WINTER_ICON 512 432 ",sizes)
	quit()

# 使用手帐原字体在构建时排字。启动器只读静态图，手机无需额外加载字库。
func arrival(directory:String)->bool:
	var picture:=Image.new()
	if picture.load_svg_from_string(FileAccess.get_file_as_string(directory.path_join("winter_arrival.svg")))!=OK:return false
	var font:=load("res://snow_street/diary/MaokenAssortedSans-Lite.res") as FontFile
	if not font or picture.get_size()!=Vector2i(1600,900):return false
	var size:=Vector2i(42,0)
	var words:="来啦，马上给你开门……"
	var ids:=PackedInt32Array()
	var width:=0
	for n in words.length():
		var cp:=words.unicode_at(n)
		var gid:=font.get_glyph_index(size.x,cp,0)
		if not gid:return false
		font.render_range(0,size,cp,cp)
		ids.append(gid)
		width+=roundi(font.get_glyph_advance(0,size.x,gid).x)+2
	var pen:=Vector2i((picture.get_width()-width)>>1,797)
	for gid in ids:
		var page:=font.get_glyph_texture_idx(0,size,gid)
		if page<0:return false
		var src:=font.get_texture_image(0,size,page)
		var crop:=Rect2i(font.get_glyph_uv_rect(0,size,gid))
		var top:=pen+Vector2i(font.get_glyph_offset(0,size,gid))
		for y in crop.size.y:
			for x in crop.size.x:
				var d:=Vector2i(x,y)
				var coverage:=src.get_pixelv(crop.position+d).a
				picture.set_pixelv(top+d,picture.get_pixelv(top+d).lerp(Color("ffeac0"),coverage))
		pen.x+=roundi(font.get_glyph_advance(0,size.x,gid).x)+2
	return picture.save_png("res://winter_arrival.png")==OK

func write_notices()->bool:
	var dest:=FileAccess.open("res://../Godot-NOTICES.txt",FileAccess.WRITE)
	if not dest:return false
	dest.store_line("Godot Engine %s\n"%Engine.get_version_info().string)
	dest.store_line(Engine.get_license_text())
	for dep in Engine.get_copyright_info():
		dest.store_line("\n"+str(dep.name))
		for piece in dep.parts:
			for entry in piece.copyright:dest.store_line(str(entry))
			dest.store_line("License: "+str(piece.license))
	var terms:=Engine.get_license_info()
	for name in terms:
		dest.store_line("\n%s\n%s"%[name,terms[name]])
	dest.flush()
	return dest.get_error()==OK
