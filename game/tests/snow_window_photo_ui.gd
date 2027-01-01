extends "res://tests/family_touch_driver.gd"
## 观景窗与机台拍照 UI 的无头独立回归。纯动作断言，不写角色对白。
const Album=preload("res://snow_street/album_view.gd")
const SLOT:="user://window-photo-ui-proof.cfg"
const MIN_TOUCH:=42.
const MAX_OCCUPY:=.08
var shots:=0
var attempts:=0
var photo_calls:=0
var space_calls:=0
var escape_calls:=0
var window_desc_runs:=0
var window_desc_hits:=0
var window_desc_samples:Array=[]
var scenic_receipt_seen:=0
var scenic_hud_pressed:=0
var scenic_press_started:=0
var scenic_shutter_flash_seen:=0
var scenic_leave_rect:Rect2
var leave_pressed_seen:=0
var leave_released_seen:=0

func _safe_rect()->Rect2:
	return Rect2(Vector2(28.,14.),root.get_visible_rect().size-Vector2(56.,28.))

func _safe_ratio(rects:Array,area:Rect2)->float:
	var cells:=160
	var occupied:=0
	for gy in cells:
		for gx in cells:
			var center:Vector2=area.position+Vector2((gx+.5)*area.size.x/cells,(gy+.5)*area.size.y/cells)
			for rect in rects:
				if rect.has_point(center):
					occupied+=1
					break
	return float(occupied)/(cells*cells)

func _scenic_ui_rects(m:Control,include_tag:=true)->Array:
	var scale:=root.get_final_transform().get_scale()*m.get_global_transform_with_canvas().get_scale()
	var result:Array=[]
	for rect:Rect2 in m.buttons:
		var p:Vector2=root.get_final_transform()*(m.get_global_transform_with_canvas()*rect.position)
		var s:Vector2=rect.size*scale
		result.append(Rect2(p,s).abs())
	var tag_rect:=Rect2(0.,0.,0.,0.)
	if include_tag and rendered:
		var phone:bool=ui.phone
		var vs:Vector2=root.get_visible_rect().size
		var narrow:bool=vs.x/maxf(1.,vs.y)<1.72
		var leave_w:float=(164. if phone else 178.) if narrow else (176. if phone else 194.)
		var side:float=maxf(18.,float(ui.touch.pad)) if phone else 20.
		var top:float=maxf(12.,float(ui.touch.safe_top)) if phone else 18.
		var tag_w:=minf(296.,maxf(250.,vs.x-leave_w-76.)) if narrow else minf(368.,maxf(270.,vs.x-leave_w-76.))
		tag_rect=Rect2(Vector2(side+12.,top+12.),Vector2(tag_w,80.))
	if tag_rect.size.x>0. and tag_rect.size.y>0.:result.append(tag_rect)
	return result

func _button_taps(keys:Array)->bool:
	var m=game.arcade
	var hit:=false
	var had_receipt:=false
	var viewport_size:=root.get_visible_rect().size
	var window_size:=Vector2(DisplayServer.window_get_size())
	var content_scale:=window_size/viewport_size
	var probe_reported:=false
	for rect:Rect2 in m.buttons:
		if int(m.buttons[rect]) not in keys:continue
		hit=true
		if m._is_scenic():
			for i in 12:
				if int(m.get("scenic_press_key"))==0:break
				await settle(1)
		var key:int=int(m.buttons[rect])
		var canvas_center:Vector2=m.get_global_transform_with_canvas()*rect.get_center()
		var center:Vector2=canvas_center
		var physical:Vector2=canvas_center*content_scale
		check(root.get_visible_rect().has_point(canvas_center),"机台触点在屏内",[keys,canvas_center])
		check(Rect2(Vector2.ZERO,Vector2(DisplayServer.window_get_size())).has_point(physical),"机台触点落在物理视口",[keys,physical])
		check(rect.size.x>=MIN_TOUCH and rect.size.y>=MIN_TOUCH,"机台触点不小于旧热区",[keys,rect.size])
		if m._is_scenic():
			var hit_local:Vector2=m.get_global_transform_with_canvas().affine_inverse()*center
			if not check(m._scenic_button_rect(key).has_point(hit_local),"触点命中真实机台热区",[key,hit_local,center,m._scenic_button_rect(key)]):return false
		var headless_receipt:String=""
		var before_flash_count:=scenic_shutter_flash_seen
		var before_flash:=float(m.get("shutter_flash"))
		had_receipt=String(m.get("scenic_receipt"))!=""
		send_pointer(center,true,3)
		await settle(2)
		if m._is_scenic() and rendered and not probe_reported:
			probe_reported=true
			print("POINTER_PROBE ",key," canvas=",canvas_center," viewport=",center," physical=",physical,
				" window=",window_size," root=",viewport_size," arcade_local=",m.get_global_transform_with_canvas().affine_inverse()*center,
				" press_key=",m.get("scenic_press_key")," touch_id=",m.get("scenic_touch_id"),
				" local_mouse=",m.get_local_mouse_position())
		var pressed_ok:=int(m.get("scenic_press_key"))==key and int(m.get("scenic_touch_id"))==3
		if m._is_scenic():
			if key==KEY_SPACE:
				if not had_receipt:scenic_press_started+=int(pressed_ok)
				if not rendered and float(m.get("shutter_flash"))>before_flash:
					scenic_shutter_flash_seen+=1
			elif key==KEY_ESCAPE:
				leave_pressed_seen+=int(pressed_ok)
				if rendered:scenic_leave_rect=m._scenic_button_rect(KEY_ESCAPE)
			if not check(pressed_ok,"真实触点按下进入生产预览 "+str(key),[m.get("scenic_press_key"),m.get("scenic_touch_id"),physical,m.station]):return false
		send_pointer(center,false,3)
		if m._is_scenic():
			for i in 20:
				if int(m.get("scenic_press_key"))==0:break
				await settle(1)
			if key==KEY_ESCAPE:
				leave_released_seen+=int(int(m.get("scenic_touch_id"))==-2)
			if key==KEY_SPACE:
				if not had_receipt:scenic_hud_pressed+=1
				if not rendered and not had_receipt and m.station=="观景窗":
					for i in 12:
						if String(m.get("scenic_receipt"))!="":break
						await settle(1)
					headless_receipt=String(m.get("scenic_receipt"))
					if not check(scenic_shutter_flash_seen==before_flash_count+1,"观景窗真实按压触发生产快门反馈",[scenic_shutter_flash_seen,before_flash_count,m.station]):return false
		taps+=1
		await settle(4)
		if m._is_scenic() and key==KEY_ESCAPE:
			if not check(not m.active,"离开键通过按住预览退出",[m.active,m.station,leave_pressed_seen,leave_released_seen,scenic_leave_rect]):return false
		elif m._is_scenic():
			if not check(int(m.get("scenic_press_key"))==0 and int(m.get("scenic_touch_id"))==-2,"拍照键按住预览后正常复位",[m.get("scenic_press_key"),m.get("scenic_touch_id")]):return false
	return check(hit,"机台按钮命中 "+str(keys),[m.station,m.buttons.size()])

func _enter(place:String)->bool:
	if not check(game.near_name==place,"抵达机台 "+place,game.near_name):return false
	var p:Vector2=point_of(ui.touch.first)
	send_pointer(p,true)
	await settle(1)
	send_pointer(p,false)
	await settle(3)
	taps+=1
	var m=game.arcade
	return check(m.active and m.station==place,"进入 "+place,[m.active,m.station,ui.page])

func _shutter(name:String,before:int,mask:int,star:bool)->bool:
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
	if not check(FileAccess.file_exists(path),"独立原片 "+name,id):return false
	var img:=Image.load_from_file(path)
	if not check(img!=null and not img.is_empty() and img.get_size()==DisplayServer.window_get_size(),"完整解码 "+name,[img.get_size() if img!=null else Vector2i.ZERO,DisplayServer.window_get_size()]):return false
	var copy:=output.path_join(name+".png")
	check(DirAccess.copy_absolute(ProjectSettings.globalize_path(path),copy)==OK and FileAccess.get_sha256(path)==FileAccess.get_sha256(copy),"归档原片未转码 "+name)
	var page:Dictionary=album.diary.pages[Diary.day(sim)]
	check(page.photos.count(id)==1 and page.framed.get(id,-1)==mask,"日记记录快门时入镜者 "+name,[mask,page.framed.get(id,-1)])
	check(pic.label.begins_with("★")==star and album.stamps==before+int(star),"只在实际命中时集星 "+name,pic.label)
	shots+=1
	print("PRINT ",name," id=",id," mask=",mask," label=",pic.label)
	return true

func _capture(place:String,key:int,mask:int,star:bool,tag:String)->bool:
	var n:int=sim.days.stamps
	var m=game.arcade
	var expected:int=game.photo_subjects()
	if m._is_scenic():
		photo_calls+=1
		if place=="观景窗":
			check(expected==0 and mask==0,"观景窗纯风景没有人入镜",[expected,mask])
			scenic_receipt_seen+=1
			if not rendered:
				check(String(m.get("scenic_receipt"))=="" and ui.notice_text=="","进入机台时回执为空",[m.get("scenic_receipt"),ui.notice_text])
		else:
			check((mask&(1<<sim.selected))!=0,"合影亭入镜掩码含当前演员",[mask,sim.selected])
			check(expected==mask,"合影亭入镜掩码与生产一致",[expected,mask])
	else:
		check(expected==mask and (mask&(1<<sim.selected))!=0,"非观景机台入镜掩码含当前演员",[expected,mask,sim.selected])
	if key==KEY_SPACE:space_calls+=1
	if not await _button_taps([key]):return false
	var receipt:String=String(m.get("scenic_receipt"))
	if place=="观景窗":
		if rendered:
			check(receipt!="请在图形试玩中拍照","图形快门不报无头拒拍",[receipt,m.get("photo_pending")])
		else:
			check(receipt=="请在图形试玩中拍照" and not bool(m.get("photo_pending")),"无头环境按设计拒绝写照片",[m.get("photo_pending"),receipt])
		if not rendered:
			m.set("scenic_receipt","")
			m.set("scenic_receipt_time",0.)
			m.set("photo_pending",false)
	if place!="观景窗":
		check((game.photo_subjects()&(1<<sim.selected))!=0,"合影亭有指定演员",game.photo_subjects())
	return await _shutter(tag,n,mask,star)

func _leave(place:String)->bool:
	escape_calls+=1
	if not await _button_taps([KEY_ESCAPE]):return false
	var m=game.arcade
	await stage_view()
	return check(not m.active and ui.visible,"退出 "+place)

func _window_hud()->bool:
	var m=game.arcade
	var screen_size:=root.get_final_transform()*Vector2(root.get_visible_rect().size)
	var safe:Rect2=Rect2(Vector2(28.,14.),screen_size-Vector2(56.,28.))
	var rects:Array=[]
	window_desc_runs+=1
	var prompt:String=m._scenic_desc()
	window_desc_samples.append(prompt)
	check(not prompt.is_empty() and not ("伙伴" in prompt or "合影" in prompt),"观景窗纯风景提示不宣称合影",prompt)
	window_desc_hits+=1
	for rect:Rect2 in m.buttons:
		if m.buttons[rect]==KEY_ESCAPE:
			check(safe.has_point(root.get_final_transform()*(m.get_global_transform_with_canvas()*rect.get_center())),"离开键在安全区")
	var shutter:Array=[]
	for rect:Rect2 in m.buttons:
		if int(m.buttons[rect])==KEY_SPACE:shutter.append(rect)
	var right:=false
	for rect:Rect2 in shutter:
		right=right or (root.get_final_transform()*(m.get_global_transform_with_canvas()*rect.get_center())).x>=screen_size.x*.5
	check(shutter.size()==1 and right,"右手快门唯一且靠右",shutter)
	var ui_rects:=_scenic_ui_rects(m)
	var occupy:=_safe_ratio(ui_rects,safe)
	var buttons_only:=_scenic_ui_rects(m,false)
	var buttons_occupy:=_safe_ratio(buttons_only,safe)
	var shutter_rects:Array=[]
	for rect:Rect2 in shutter:
		shutter_rects.append(Rect2(
			root.get_final_transform()*(m.get_global_transform_with_canvas()*rect.position),
			rect.size*root.get_final_transform().get_scale()*m.get_global_transform_with_canvas().get_scale()).abs())
	var shutter_occupy:=_safe_ratio(shutter_rects,safe)
	check(occupy<=MAX_OCCUPY+0.0001,"观景窗全 UI（含提示块与离开键）遮挡不超过 8%",[occupy,buttons_occupy,screen_size])
	print("WINDOW_HUD desc=",prompt," buttons=",m.buttons.size()," ui_rects=",ui_rects.size(),
		" occupy_all=",snappedf(occupy*100.,.01),"% buttons=",snappedf(buttons_occupy*100.,.01),
		"% shutter=",snappedf(shutter_occupy*100.,.01),"%")
	return true

func _verify()->bool:
	if not await start_home():return false
	if not check(sim.days.photos.is_empty() and sim.days.stamps==0,"全新隔离相册"):return false
	for route in [["观景窗","window"],["合影亭","booth"]]:
		if not await walk_to(route[0]):return false
		if not await _enter(route[0]):return false
		var scenic_here:bool=game.arcade._is_scenic()
		if route[0]=="观景窗":
			if not await _window_hud():return false
			if rendered:await shot("screen-window-"+route[1])
		if not await _capture(route[0],KEY_SPACE,0 if route[0]=="观景窗" else game.photo_subjects(),false,route[1]):return false
		if route[0]=="观景窗" and rendered:await shot("window-"+route[1])
		if not await _leave(route[0]):return false
	if rendered:
		var photos:Array=sim.days.photos.duplicate(true)
		var pages:Dictionary=sim.days.diary.save()
		if not check(sim.save_at(SLOT) and sim.read_at(SLOT),"真实相册整档重读"):return false
		game.resume_loaded()
		await stage_view()
		check(sim.days.photos==photos and sim.days.diary.save()==pages,"重读相册与日记")
	return true

func run()->void:
	check(await _verify(),"观景窗纯风景与合影亭分支")
	await end_home()
	check(attempts==2 and photo_calls==2 and space_calls==2 and escape_calls==2 and shots==(2 if rendered else 0),"快门与退出次数",[attempts,photo_calls,space_calls,escape_calls,shots])
	check(scenic_receipt_seen==1,"快门回执逐次核对",scenic_receipt_seen)
	check(scenic_hud_pressed==2,"观景窗真实按钮按压计数",scenic_hud_pressed)
	check(scenic_press_started==2,"真实按住状态计数",scenic_press_started)
	check(scenic_shutter_flash_seen==(0 if rendered else 2),"观景窗生产快门反馈次数",scenic_shutter_flash_seen)
	check(leave_pressed_seen==2,"真实离开键按住计数",leave_pressed_seen)
	check(leave_released_seen==2,"真实离开键松手计数",leave_released_seen)
	check(window_desc_hits==window_desc_runs,"观景窗文案逐次核对",window_desc_samples)
	print("WINDOW_PHOTO_UI ",checks," checks, ",failed," failures, ",attempts," shutters, ",shots," PNG, ",taps," taps")
	quit(int(failed>0))
