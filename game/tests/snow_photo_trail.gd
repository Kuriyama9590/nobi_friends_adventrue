extends "res://tests/family_touch_driver.gd"
## 由手帐发出 40 趟邀请。无头只核对可达与拒拍，真实冲印仅在隔离桌面完成。
const Album=preload("res://snow_street/album_view.gd")
const SLOT:="user://trail-proof.cfg"
var walks:=0
var shots:=0
var attempts:=0
var archive:={}
var pairs:={}
var witnesses:=0
var window_desc_checked:=0

# 仅验证副本隐藏目标。用快门 PNG、隐藏后和还原后的相同像素交叉排除飞雪和亮度变化。
# 取头部中心的小圆盘，远景同样检查，不能靠耳尖、光圈或衣角通过。
func _visible_in_print(original:Image,tag:String)->void:
	var who:int=sim.selected
	var model:Node3D=game.art.models[who]
	var joint:Node3D=model.root_joint if who==4 else model.parts.head
	var face:=joint.to_global(Vector3.UP*(10. if who==4 else -6.))
	var point:Vector2=root.get_final_transform()*game.camera.unproject_position(face)
	var up:Vector2=root.get_final_transform()*game.camera.unproject_position(face+game.camera.global_basis.y*joint.global_basis.y.length()*28.)
	var radius:=maxi(2,floori(point.distance_to(up)))
	var hud:bool=ui.visible
	var machine:bool=game.arcade.visible
	ui.hide()
	game.arcade.hide()
	model.hide()
	await RenderingServer.frame_post_draw
	var empty:=root.get_texture().get_image()
	model.show()
	await RenderingServer.frame_post_draw
	var restored:=root.get_texture().get_image()
	ui.visible=hud
	game.arcade.visible=machine
	if _sample_disc(original,empty,restored,point,radius,tag,"头部"):witnesses+=1
	# 头部能入镜，亭台或半墙仍有可能把半个身子挡住。额外取样身前衣摆，顶视照只查头部。
	if sim.days.TRAIL[(sim.days.stamps-1)%8] in ["听雪亭","游戏室"] and absf(game.camera.global_basis.z.y)<.75:
		var chest:Vector3=model.global_position+Vector3.UP*.24*game.art.RATIO[who]
		var hem:Vector2=root.get_final_transform()*game.camera.unproject_position(chest)
		_sample_disc(original,empty,restored,hem,maxi(2,radius/2),tag,"衣摆")

func _sample_disc(original:Image,empty:Image,restored:Image,point:Vector2,radius:int,tag:String,part:String)->bool:
	var samples:=0
	var changed:=0
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			if x*x+y*y>radius*radius:continue
			var at:=Vector2i(point)+Vector2i(x,y)
			if not Rect2i(Vector2i.ZERO,original.get_size()).has_point(at):continue
			var pixel:=original.get_pixelv(at)
			var other:=empty.get_pixelv(at)
			var copy:=restored.get_pixelv(at)
			var delta:=absf(pixel.r-other.r)+absf(pixel.g-other.g)+absf(pixel.b-other.b)
			var noise:=absf(pixel.r-copy.r)+absf(pixel.g-copy.g)+absf(pixel.b-copy.b)
			samples+=1
			if delta>.075 and delta>noise*1.6:changed+=1
	print("WITNESS ",tag," ",part," ",point," r=",radius," actor=",changed,"/",samples)
	return check(samples>=9 and changed*2>=samples,"原片"+part+"可见 "+tag,[changed,samples])

func _press(c:Control,label:String)->bool:
	if not check(is_instance_valid(c) and c.is_visible_in_tree(),"看见 "+label,[ui.page,ui.section_name,ui.expanded]):return false
	var p:=point_of(c)
	if not check(root.get_visible_rect().has_point(p),label+" 在视口内",p):return false
	if rendered:
		var pixel:Vector2=root.get_final_transform()*p
		if not check(Rect2(Vector2.ZERO,Vector2(DisplayServer.window_get_size())).has_point(pixel),label+" 物理像素命中",pixel):return false
	send_pointer(p,true)
	await settle(1)
	send_pointer(p,false)
	await settle(3)
	if ui.page_motion and ui.page_motion.is_valid():await ui.page_motion.finished
	taps+=1
	return true

func _album()->bool:
	if not await _press(ui.compact,"菜单"):return false
	if not await _press(locate("冬日手帐"),"冬日手帐"):return false
	if not check(ui.page=="手帐","手帐入口"):return false
	if ui.section_name!="留影" and not await _press(locate("相册"),"相册"):return false
	return check(ui.section_name=="留影","相册标签")

func _rotate()->void:
	# 用场景空白区拖动镜头。行走与任务位置均不更换。
	var start:=root.get_visible_rect().size*Vector2(.68,.36)
	var before:float=game.yaw
	var origin:Vector2=sim.actor().p
	send_pointer(start,true,5)
	await settle(1)
	for j in 6:
		var move:=InputEventScreenDrag.new()
		move.index=5
		move.relative=Vector2(-23.8,0)
		move.position=start+move.relative*(j+1)
		root.push_input(move,true)
	send_pointer(start+Vector2(-142.8,0),false,5)
	await stage_view()
	check(absf(game.yaw-before)>.6 and sim.actor().p==origin,"拖镜不移动演员",[before,game.yaw,origin,sim.actor().p])

func _shutter(name:String,before:int,framed:int,star:bool)->bool:
	attempts+=1
	for j in 8:
		if not game.snapping:break
		await settle(1)
	var album=sim.days
	if not rendered:
		return check(album.photos.is_empty() and not game.snapping and album.stamps==before,"无头不写照片和星标 "+name)
	if not check(not game.snapping and album.photos.size()==shots+1,"一次快门只冲印一张 "+name,[shots,album.photos.size()]):return false
	var pic:Dictionary=album.photos[0]
	var id:String=pic.id
	var path:String=game.photo_path(id)
	if not check(not archive.has(id) and FileAccess.file_exists(path),"独立原片 "+name,id):return false
	var img:=Image.load_from_file(path)
	if not check(img!=null and not img.is_empty() and img.get_size()==DisplayServer.window_get_size(),"完整解码 "+name,[img.get_size() if img!=null else Vector2i.ZERO,DisplayServer.window_get_size()]):return false
	var copy:=output.path_join(name+".png")
	check(DirAccess.copy_absolute(ProjectSettings.globalize_path(path),copy)==OK and FileAccess.get_sha256(path)==FileAccess.get_sha256(copy),"归档原片未转码 "+name)
	if star:await _visible_in_print(img,name)
	var page:Dictionary=album.diary.pages[Diary.day(sim)]
	check(page.photos.count(id)==1 and page.framed.get(id,-1)==framed,"日记记录快门时入镜者 "+name,[framed,page.framed.get(id,-1)])
	check(pic.label.begins_with("★")==star and album.stamps==before+int(star),"只在实际命中时集星 "+name,pic.label)
	archive[id]=FileAccess.get_sha256(path)
	shots+=1
	print("PRINT ",name," id=",id," mask=",framed," label=",pic.label)
	return true

func _ordinary(name:String,star:bool)->bool:
	var n:int=sim.days.stamps
	var mask:int=game.photo_subjects()
	if not await _press(ui.compact,"菜单"):return false
	if not await _press(ui.drawer.photo_button,"拍照"):return false
	if not check(not ui.expanded and ui.page=="","快门自行收起菜单"):return false
	return await _shutter(name,n,mask,star)

func _machine_key(key:int)->bool:
	var m=game.arcade
	for rect:Rect2 in m.buttons:
		if m.buttons[rect]!=key:continue
		var p:Vector2=m.get_global_transform_with_canvas()*rect.get_center()
		if not check(root.get_visible_rect().has_point(p),"机台触点在屏内",p):return false
		send_pointer(p,true,3)
		await settle(2)
		send_pointer(p,false,3)
		taps+=1
		await settle(4)
		return true
	check(false,"机台缺少触点",[m.station,key,m.buttons])
	return false

func _station(place:String,tag:String,star:bool)->bool:
	var m=game.arcade
	if not check(game.near_name==place,"走到正确机台 "+place,game.near_name):return false
	if not await _press(ui.touch.first,place):return false
	if not check(m.active and m.station==place,place+" 实际入场",[m.active,m.station,ui.page]):return false
	var n:int=sim.days.stamps
	var mask:int=game.photo_subjects()
	if place=="观景窗":
		check(mask==0,"风景照没有演员",mask)
		window_desc_checked+=1
		var prompt:String=m._scenic_desc()
		check(not prompt.is_empty() and not ("伙伴" in prompt or "合影" in prompt),"观景窗纯风景提示不宣称合影",prompt)
	else:
		check((mask&(1<<sim.selected))!=0,place+" 有指定演员",mask)
	if tag=="window" or tag=="booth" or tag=="star-07":await shot("screen-"+tag)
	if not await _machine_key(KEY_P if place=="街角歇脚处" else KEY_SPACE):return false
	if not await _shutter(tag,n,mask,star):return false
	if not await _machine_key(KEY_ESCAPE):return false
	await stage_view()
	return check(not m.active and ui.visible,"退出 "+place)

func _full_queue()->bool:
	game.set_hero(1)
	for i in sim.TASK_LIMIT:
		if not check(sim.queue(0,1,Vector2(7.6,8.15),"保留"+str(i)),"准备满载"):return false
	var jobs:Array=sim.people[0].tasks.duplicate(true)
	if not await _album():return false
	var was:int=sim.days.wave
	if not await _press(locate("去拍这张"),"满载仍能点提示"):return false
	check(ui.page=="手帐" and ui.section_name=="留影" and sim.selected==1,"失败保留当前页和当前人")
	check(sim.people[0].tasks==jobs and sim.days.wave==was and not sim.days.tracking and "待办已满" in sim.message,"拒绝假出发",sim.message)
	check(not sim.days.start_photo(sim,true) and sim.actor().tasks.is_empty(),"不占用其他人队列")
	if not await _press(locate("收起"),"满载收起"):return false
	check(ui.page=="" and sim.people[0].tasks==jobs,"退场保留满载队列")
	game.set_hero(0)
	check(not sim.days.start_photo(sim,true) and sim.people[0].tasks==jobs and not sim.days.tracking,"底层满载同样拒绝")
	sim.clear(0)
	return true

func _face()->Vector2:
	var f:Vector3=game.art.models[sim.selected].global_basis.z
	return Vector2(f.x,f.z).normalized()

func _eye()->Vector2:
	var d:Vector3=game.camera.global_position-sim.at(sim.selected)
	return Vector2(d.x,d.z).normalized()

func _directions()->bool:
	# 撤单后普通到访同一地点，再用同一脚点模拟重新邀请。原有朝向永远留给行走。
	var d=sim.days
	if not check(d.start_photo(sim,true),"发出可撤回的邀请"):return false
	sim.cancel(false)
	if not await walk_to("圣诞树"):return false
	var at:Vector2=sim.actor().p
	var original:float=sim.actor().face
	check(d.portrait.is_empty() and _face().dot(Vector2(sin(original),cos(original)))>.999,"同名同地也不替代撤回的邀请")
	if not check(d.start_photo(sim,true) and sim.queue(0,sim.actor().zone,at,"接下来的事"),"后面还有待办"):return false
	if not await walk_to("圣诞树",false):return false
	check(d.portrait.is_empty(),"路过不截断后续行程")
	if not await _album() or not await _press(locate("去拍这张"),"重新邀请"):return false
	ui.motion_off=false
	if not await walk_to("圣诞树",false):return false
	var facing:=_face()
	check(not d.portrait.is_empty() and facing.dot(_eye())>.99,"开启动作后转向镜头",d.portrait)
	await _rotate()
	check(facing.dot(_face())>.999 and facing.dot(_eye())<.95 and sim.actor().face==original,"转镜保留侧面和原有行走朝向",[_eye(),facing])
	if not await _album() or not await _press(locate("收起提示"),"结束邀请"):return false
	if not await _press(locate("收起"),"退回探索"):return false
	await stage_view()
	check(not d.tracking and d.portrait.is_empty() and sim.actor().face==original,"收起提示恢复探索")
	ui.motion_off=true
	if not check(d.start_photo(sim,true),"再次邀请"):return false
	if not await walk_to("圣诞树",false):return false
	game.set_hero(1)
	game.set_hero(0)
	await stage_view()
	return check(d.portrait.is_empty() and d.tracking and sim.actor().p==at,"换人不保留旧摆姿，不撤销手帐主题")

func _trail()->bool:
	for i in 40:
		# 无头没有 PNG，逐项设置本次邀请号，不经 add_print 补造任何历史。
		if not rendered:sim.days.stamps=i
		var title:String=sim.days.postcard(sim)
		var place:String=sim.days.TRAIL[i%8]
		if not await _album():return false
		if not await _press(locate("去拍这张"),"去拍这张"):return false
		if not check(ui.page=="" and sim.selected==i%5 and sim.days.tracking and not sim.actor().tasks.is_empty(),"发出留影邀请 "+title,[sim.selected,ui.page,sim.message]):return false
		if not await walk_to(place,false):return false
		walks+=1
		if not check(sim.days.in_frame(sim),"抵达实际地点 "+title):return false
		check(not sim.days.portrait.is_empty() and _face().dot(_eye())>.98,"到达后看向当前镜头 "+title,[_face(),_eye(),sim.days.portrait])
		var old:float=sim.actor().face
		var mask:int=game.photo_subjects()
		for turn in 6:
			if (mask&(1<<sim.selected))!=0:break
			if place=="静雪花园":break
			await _rotate()
			mask=game.photo_subjects()
		var tag:="star-%02d"%(i+1)
		if place=="静雪花园":
			if not await _station(place,tag,true):return false
		else:
			if not check(Album.photo_hit(sim,mask),"触屏可对准 "+title,[game.yaw,mask,game.camera.position]):return false
			if not await _ordinary(tag,true):return false
		if rendered and not check(not sim.days.tracking and sim.days.stamps==i+1,"星标只推进一格 "+title):return false
		check(not rendered or sim.days.portrait.is_empty(),"完成留影不残留摆姿 "+title)
		check(sim.actor().face==old,"保留实际行走朝向 "+title)
		check(not pairs.has(title),"不重复地点与角色组合 "+title)
		pairs[title]=true
		print("TARGET ",i+1," ",title," yaw=",game.yaw," mask=",mask)
	if not rendered:sim.days.stamps=40
	return check(pairs.size()==40,"八个地点各五位")

func _preview()->bool:
	if not await _album():return false
	var thumb:=ui.content.find_child("PhotoThumbButton",true,false) as Button
	if not await tap(thumb,"相册原图"):return false
	if not check(ui.album_view_open() and ui.album_viewer.current_index()==0 and ui.album_viewer.picture.texture!=null,"大图首张有原片"):return false
	await shot("album-full")
	if not await _press(ui.album_viewer.next_btn,"下一张"):return false
	check(ui.album_viewer.current_index()==1 and ui.photo_ix==1 and ui.album_viewer.picture.texture!=null,"第二张大图同步")
	if not await _press(ui.album_viewer.back_btn,"返回手帐"):return false
	check(not ui.album_view_open() and ui.photo_ix==1,"返回保持选图")
	await shot("album-list")
	return true

func _verify()->bool:
	if not await start_home():return false
	if not check(sim.days.photos.is_empty() and sim.days.stamps==0,"全新隔离相册"):return false
	if not await _full_queue():return false
	if not await _directions():return false
	if not await _trail():return false
	if not await _ordinary("retake",false):return false
	for route in [["观景窗","window"],["合影亭","booth"],["街角歇脚处","street"]]:
		if not await walk_to(route[0]):return false
		if not await _station(route[0],route[1],false):return false
	if rendered:
		var photos:Array=sim.days.photos.duplicate(true)
		var pages:Dictionary=sim.days.diary.save()
		if not check(sim.save_at(SLOT) and sim.read_at(SLOT),"真实相册整档重读"):return false
		game.resume_loaded()
		await stage_view()
		check(sim.days.photos==photos and sim.days.diary.save()==pages and sim.days.stamps==40,"重读次序、人物、奖章")
		for id:String in archive:
			check(FileAccess.get_sha256(game.photo_path(id))==archive[id],"重读原片 "+id)
		if not await _preview():return false
	return true

func run()->void:
	check(await _verify(),"完整走完主题留影与机台")
	await end_home()
	check(attempts==44 and walks==40 and shots==(44 if rendered else 0),"完整次数",[walks,attempts,shots])
	check(witnesses==(40 if rendered else 0),"每一张主题原片都有角色像素",witnesses)
	check(window_desc_checked>0,"观景窗文案逐次核对",window_desc_checked)
	print("PHOTO_TRAIL ",checks," checks, ",failed," failures, ",walks," walks, ",attempts," shutters, ",shots," PNG, ",taps," taps")
	quit(int(failed>0))
