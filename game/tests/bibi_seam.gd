extends SceneTree
## Bibi 转向对照图离线像素检查（不渲染）：读取 res://builds/verify/nobi/bibi_turn.png 右半幅（-90° 侧视），
## 在白色轮廓顶部 12% 高度带内，统计距青色背景 >R 像素的深色描边像素（尽量排除紧贴背景的外轮廓），
## 输出面积与范围，供不同样角版本复测比对。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/bibi_seam.gd
const PNG:="res://builds/verify/nobi/bibi_turn.png"
const REF:=Vector2i(1920,1200)
const BAND:=0.12
const R:=12
const LUM_LIMIT:=115.0
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var path:=ProjectSettings.globalize_path(PNG)
	if not FileAccess.file_exists(path):
		push_error("缺少参考图 "+PNG); quit(1); return
	var img:=Image.load_from_file(path)
	if img==null or img.is_empty():
		push_error("无法读取 "+PNG); quit(1); return
	if img.is_compressed(): img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var size:=img.get_size()
	if size.x<2 or size.y<2:
		push_error("图片尺寸无效 %s"%size); quit(1); return
	if size!=REF: print("提示：参考尺寸为 %s，当前 %s，按当前尺寸取右半幅与相对高度带" % [REF,size])
	var hw:=int(size.x/2.0)
	var w:=size.x-hw
	var h:=size.y
	var bg:=PackedByteArray(); bg.resize(w*h)
	var ink:=PackedByteArray(); ink.resize(w*h)
	var white_count:=0; var top:=h; var bottom:=-1
	for y in h:
		for lx in w:
			var c:=img.get_pixel(lx+hw,y)
			var rr:=c.r8; var gg:=c.g8; var bb:=c.b8
			var idx:=y*w+lx
			var is_bg:=gg>rr+10 and bb>rr+2 and gg>=bb-18
			if is_bg: bg[idx]=1
			var lum:=0.299*rr+0.587*gg+0.114*bb
			if not is_bg and lum<LUM_LIMIT and rr>=gg-10 and rr>=bb-10: ink[idx]=1
			if rr>200 and gg>200 and bb>200:
				white_count+=1
				if y<top: top=y
				if y>bottom: bottom=y
	if white_count==0 or bottom<top:
		push_error("右半幅未找到白色头耳区域"); quit(1); return
	var height:=bottom-top+1
	var zone_end:=top+int(BAND*height)
	# 背景掩码积分图，用于排除距背景不超过 R 像素的外轮廓
	var iw:=w+1
	var sat:=PackedInt32Array(); sat.resize(iw*(h+1))
	for y in h:
		var row_sum:=0
		for lx in w:
			row_sum+=bg[y*w+lx]
			sat[(y+1)*iw+lx+1]=sat[y*iw+lx+1]+row_sum
	var area:=0; var min_x:=size.x; var max_x:=-1; var min_y:=h; var max_y:=-1
	for y in range(top,mini(zone_end,h)):
		for lx in w:
			if not ink[y*w+lx]: continue
			var x0:=maxi(lx-R,0); var x1:=mini(lx+R+1,w)
			var y0:=maxi(y-R,0); var y1:=mini(y+R+1,h)
			var n:=sat[y1*iw+x1]-sat[y0*iw+x1]-sat[y1*iw+x0]+sat[y0*iw+x0]
			if n>0: continue
			area+=1
			var x:=lx+hw
			min_x=mini(min_x,x); max_x=maxi(max_x,x)
			min_y=mini(min_y,y); max_y=maxi(max_y,y)
	if area>0:
		print("Bibi 右半幅顶部深色内伸描边：面积 %d px²，范围 x=%d..%d（横向 %d px），y=%d..%d（纵向 %d px）" % [area,min_x,max_x,max_x-min_x+1,min_y,max_y,max_y-min_y+1])
	else:
		print("Bibi 右半幅顶部深色内伸描边：面积 0 px²，未检出")
	print("右半幅白色顶/底 y=%d..%d（高 %d），检查带 y<%d（顶部 %d%%），背景排除半径 %d px，图 %s" % [top,bottom,height,zone_end,int(BAND*100),R,size])
	print("仅像素统计，未做图形渲染；不检查左半幅(-52°)，也不判断该描边在造型上是否可接受。")
	# 允许轮廓交点附近少量抗锯齿噪声，13 版旧图在同机位检出 1047 像素。
	if size==REF and area>50:
		push_error("Bibi 侧面耳冠出现内部黑线")
		quit(1)
		return
	quit(0)
