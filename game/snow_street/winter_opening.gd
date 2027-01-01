extends RefCounted
## 只在正式入口借一次客厅。封面和登记页依次出现，不同时接收同一次按键。
const Cover=preload("res://snow_street/winter_title.gd")
const Photo=preload("res://snow_street/eve_picture.gd")
const Shot=preload("res://snow_street/eve_camera.gd")
const Dressing=preload("res://snow_street/eve_dressing.gd")
const Cast=preload("res://nobi_study/friend_models.gd")
const CENTER:Vector3=Shot.CENTERS.photo
var game
var panel:Cover
var portrait:Photo
var tree:Dressing
var clock:=0.
var finger:=-1
var pressed:Button
var confirming_restart:=false
var story_path:=""
var daily_path:=""
var daily:=false
var active:bool:
	get:return is_instance_valid(panel)

func open(g)->void:
	game=g
	# 只改窗口标题。工程名与 user:// 目录相连，仍沿用圣诞篇的名字。
	if game is Node and game.is_inside_tree() and ProjectSettings.get_setting("application/config/version", "") in ["0.6.0","0.6.1","0.6.2"]:
		game.get_window().title=Cover.GAME_TITLE
	game.eve.borrow_room(true)
	tree=Dressing.new()
	game.eve.add_child(tree)
	tree.setup("photo",CENTER)
	portrait=Photo.new()
	game.eve.add_child(portrait)
	for i in 5:
		game.art.wear(i,11)
		game.art.shadows[i].hide()
	panel=Cover.new()
	game.add_child(panel)
	story_path=game.user_save
	daily_path=story_path.get_basename()+".daily.cfg"
	var latest:int=0 if game.recovery_errors.has(daily_path) else game.autosave.last_activity(daily_path,true)
	_choose(game.recovery_errors.has(story_path) or (latest>0 and latest>game.autosave.last_activity(story_path,false)))
	panel.story_tab.pressed.connect(_choose.bind(false))
	panel.daily_tab.pressed.connect(_choose.bind(true))
	panel.start.pressed.connect(_enter.bind(false))
	panel.resume.pressed.connect(_enter.bind(true))
	panel.manual.pressed.connect(_enter.bind(true,true))
	panel.quit_button.pressed.connect(game.request_quit)
	Shot.light(game,null,-1.)
	frame(0.)

func _choose(to_daily:bool)->void:
	if not active:return
	cancel_touch()
	confirming_restart=false
	daily=to_daily
	var path:=daily_path if daily else story_path
	game.user_save=path
	if game.recovery_errors.has(path):
		panel.present(game,false,false,daily)
		panel.start.text="检查恢复记录"
		panel.start.disabled=false
		panel.alert(game.recovery_errors[path])
		panel.start.grab_focus()
		return
	panel.start.disabled=false
	if game.autosave.slot!=path:
		game.autosave.bind(path,daily)
	var has_save:bool=game.autosave.available(path)
	panel.present(game,has_save,game.autosave.has_auto() and FileAccess.file_exists(path),daily)
	if game.autosave.has_held_auto():
		panel.alert("有自动档在游玩时被替换，已保留并跳过。")
	var first:=panel.resume if has_save else panel.start
	first.grab_focus()

func frame(dt:float)->void:
	game.music.mix(game,dt,true)
	if not game.ui.motion_off:clock+=minf(.1,dt)
	portrait.paint(game.art.models,CENTER,"cover",1.,clock)
	tree.paint(clock,-1.,game.ui.motion_off)
	var camera:Camera3D=game.camera
	var aspect:=maxf(.45,camera.get_viewport().get_visible_rect().size.aspect())
	var aim:=CENTER+Vector3(0,.91,.04)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=maxf(2.42,5.54/aspect)
	camera.h_offset=-camera.size*aspect*.186
	camera.v_offset=0.
	camera.position=aim+Vector3(0.,.72,2.9).normalized()*1.91
	camera.look_at(aim)
	for i in 5:
		var p:Vector3=game.art.models[i].global_position
		game.contact_points[i]=Vector4(p.x,CENTER.y+.016,p.z,Cast.RATIO[i])
	game.interior.set_shader_parameter("contact_points",game.contact_points)

func cancel_touch()->void:
	finger=-1
	pressed=null

func _under(at:Vector2)->Button:
	for b:Button in [panel.story_tab,panel.daily_tab,panel.start,panel.resume,panel.manual,panel.quit_button]:
		if b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(at):
			return b
	return null

func touch(event:InputEvent)->void:
	if event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION:
		game.get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		game.get_viewport().set_input_as_handled()
		if finger==event.index and pressed!=_under(event.position):pressed=null
	elif event is InputEventScreenTouch:
		game.get_viewport().set_input_as_handled()
		if event.pressed:
			if finger!=-1:
				cancel_touch()
				return
			finger=event.index
			pressed=_under(event.position)
			if pressed:pressed.grab_focus()
		elif event.index==finger:
			var button:=pressed
			cancel_touch()
			if button and not event.canceled and button==_under(event.position):
				button.pressed.emit()

func _enter(resume:bool,manual_only:=false)->void:
	if not active or game.managing_saves():return
	if game.recovery_errors.has(game.user_save):
		if not resume:
			cancel_touch()
			game.open_save_desk()
		return
	if not resume and not game.autosave.ready_for_start(game,daily):
		panel.alert(game.autosave.error if game.autosave.error!="" else "存档暂时无法核对，请稍后重试。")
		panel.start.grab_focus()
		return
	if not resume and not confirming_restart and game.autosave.has_auto():
		confirming_restart=true
		panel.start.text="确定重新开始"
		if game.autosave._both_damaged():
			panel.alert("两份自动档都需保留。重开后请用菜单里的「保存」手动存档。")
		else:
			panel.alert(("新日常" if daily else "新故事")+"会更新这边的自动档，手动档会保留。")
		panel.resume.grab_focus()
		return
	if resume and not game.autosave.read(game,manual_only):
		panel.alert(game.autosave.error if game.autosave.error!="" else "这份存档暂时打不开，原文件还留着。")
		panel.start.grab_focus()
		return
	cancel_touch()
	panel.hide()
	panel.queue_free()
	panel=null
	portrait.release(game.art.models)
	for item in [portrait,tree]:
		item.hide()
		item.queue_free()
	portrait=null
	tree=null
	game.eve.return_room()
	if resume:
		game.resume_loaded()
	else:
		if daily:game.tale.begin_daily()
		else:game.tale.begin()
		game.autosave.begin(game,true)
		game._update_view()
		game.ui.render()
	game.welcome.setup(game,true)

# 登记卡背景构图：近似原朝向，优先在原机位附近微移并适度放宽 fov（不退到家具后），
# 用闭式朝向把五只与矮桌的对心像素锚定在卡片右侧可用区中心，使人物在右半屏竖直居中、头耳不贴边。
# 主会话每次调用前已恢复 transform/fov/h_offset/v_offset，这里只写这四项。
func card_frame(g, paper_rect:Rect2)->void:
	if g==null or not ("camera" in g) or not is_instance_valid(g.camera):return
	var cam:Camera3D=g.camera
	var vs:Vector2=g.camera.get_viewport().get_visible_rect().size if g.camera.get_viewport()!=null else Vector2(1280,800)
	if not is_finite(vs.x) or not is_finite(vs.y) or vs.x<64. or vs.y<64.:vs=Vector2(1280,800)
	var orig_basis:Basis=cam.transform.basis.orthonormalized()
	if orig_basis.determinant()<.5:orig_basis=Basis()
	var ref_pos:Vector3=cam.transform.origin
	var fov0:=clampf(cam.fov,18.,72.)

	var fit:=CardFit.new()
	fit.vs=vs
	fit.keep_width=cam.keep_aspect==Camera3D.KEEP_WIDTH

	# 包围点集：五只头耳到凳腿的 3D 盒角 + 矮桌圆桌与凳子外圈凸包点。
	var table_c:=Vector3(7.72,.52,6.46)
	var pts:=PackedVector3Array()
	var models:Array=[]
	if g.get("art")!=null and g.art.get("models")!=null and g.art.models is Array:
		models=g.art.models
	var sum_p:=Vector3.ZERO
	var n_c:=0
	for i in mini(models.size(),5):
		var m=models[i]
		if not is_instance_valid(m) or not (m is Node3D):continue
		var p:Vector3=m.global_position
		var flat_d:=Vector2(p.x-table_c.x,p.z-table_c.z).length()
		if flat_d>3.2:continue
		if not m.is_visible_in_tree() and flat_d>2.4:continue
		var r:float=float(Cast.RATIO[i]) if i<Cast.RATIO.size() else 1.
		var hw:=.42*r
		var hd:=.39*r
		var y0:=p.y-.36*r
		var y1:=p.y+1.18*r
		for sx in [-1.,1.]:
			for sz in [-1.,1.]:
				pts.append(Vector3(p.x+sx*hw,y0,p.z+sz*hd))
				pts.append(Vector3(p.x+sx*hw,y1,p.z+sz*hd))
		sum_p+=p
		n_c+=1
	for k in 10:
		var a:=TAU*float(k)/10.
		var rx:=table_c.x+cos(a)*1.10
		var rz:=table_c.z+sin(a)*1.10
		pts.append(Vector3(rx,.52,rz))
		pts.append(Vector3(rx,1.01,rz))
	fit.pts=pts
	fit.anchor=(sum_p/maxf(1.,float(n_c))).lerp(table_c+Vector3(0,.64,0),.4) if n_c>0 else table_c+Vector3(0,.64,0)

	var pr:=paper_rect.abs()
	var gap_card:=clampf(vs.x*.022,14.,34.)
	var edge_pad:=clampf(vs.x*.026,14.,38.)
	var card_right:=pr.end.x+gap_card
	var bx1:=vs.x-edge_pad
	var by0:=maxf(edge_pad,vs.y*.055)
	var by1:=vs.y-maxf(edge_pad,vs.y*.06)
	var free_w:=bx1-card_right
	var roomy:=free_w>=maxf(250.,vs.x*.25) and (by1-by0)>=170.

	# 竖直目标中心略偏上一点点（约 0.48H，贴近常规横屏参考图），包围盒竖直对称包住目标中心。
	var cy_goal:=vs.y*.48
	if roomy:
		var half_h:=maxf(40.,minf(cy_goal-by0,by1-cy_goal))
		fit.box=Rect2(card_right,cy_goal-half_h,maxf(40.,free_w),half_h*2.)
		fit.fov_lo=fov0
		fit.fov_hi=minf(fov0+22.,56.)
	else:
		# 极窄竖屏右侧实在放不下五只：以登记卡为主，按全屏内框自然近景构图，绝不狂拉远或超广角。
		var hf:=half_box(by0,by1,cy_goal)
		fit.box=Rect2(edge_pad,cy_goal-hf,maxf(40.,bx1-edge_pad),hf*2.)
		fit.fov_lo=fov0
		fit.fov_hi=minf(fov0+8.,44.)

	# 安全候选机位范围：室内机位守住南墙剖视阈值 13.72 与顶板 3.87，不进家具区、不露屋外。
	var lo:=Vector3.ZERO
	var hi:=Vector3.ZERO
	if ref_pos.z>13.72:
		lo=Vector3(clampf(ref_pos.x-1.5,1.5,14.5),maxf(2.4,ref_pos.y-1.0),maxf(13.85,ref_pos.z-.8))
		hi=Vector3(clampf(ref_pos.x+1.5,1.5,14.5),ref_pos.y+.5,minf(18.5,ref_pos.z+1.0))
	else:
		lo=Vector3(3.4,minf(1.85,ref_pos.y-.5),7.4)
		hi=Vector3(11.4,maxf(3.80,ref_pos.y+.04),13.0)

	# 少量候选位置：原机位优先，辅以轻微左移/微抬，基本不后撤（pull 最大 0.4m）。
	var right_h:=orig_basis.x.normalized()
	var boom_h:=Vector3(orig_basis.z.x,0.,orig_basis.z.z)
	boom_h=boom_h.normalized() if boom_h.length_squared()>1e-4 else Vector3(0,0,1)
	var shifts:Array[Vector3]=[
		Vector3(0.,0.,0.),
		Vector3(-.45,0.,0.),
		Vector3(-.9,0.,.12),
		Vector3(-.45,.3,0.),
		Vector3(-.9,.32,.25),
		Vector3(0.,.3,0.),
		Vector3(-1.3,.42,.4),
	]

	var best_pos:=ref_pos
	var best_basis:=orig_basis
	var best_fov:=fov0
	var best_score:=INF
	for sh in shifts:
		var cand_pos:Vector3=(ref_pos+right_h*sh.x+Vector3.UP*sh.y+boom_h*sh.z).clamp(lo,hi)
		fit.pos_o=cand_pos
		var goal:Vector2=fit.box.get_center()
		var res:Array=fit.solve(goal)
		# 3 次定点修正让投影包围盒中心真正落在目标中心（消除透视不对称带来的偏移）。
		for it in 3:
			var r:Rect2=res[2]
			goal+=(fit.box.get_center()-r.get_center())*.85
			goal.x=clampf(goal.x,fit.box.get_center().x-fit.box.size.x*.15,fit.box.get_center().x+fit.box.size.x*.15)
			goal.y=clampf(goal.y,cy_goal-(by1-by0)*.15,cy_goal+(by1-by0)*.15)
			res=fit.solve(goal)
		var rr:Rect2=res[2]
		var rb:Basis=res[1]
		var f_use:float=res[0]
		var ol:=maxf(0.,fit.box.position.x-rr.position.x)
		var orr:=maxf(0.,rr.end.x-fit.box.end.x)
		var ot:=maxf(0.,fit.box.position.y-rr.position.y)
		var ob:=maxf(0.,rr.end.y-fit.box.end.y)
		var over_sq:=ol*ol+orr*orr+ot*ot+ob*ob
		var score:=over_sq*1.0e6
		score+=700.*pow(maxf(0.,f_use-fov0),2.)
		score+=6000.*cand_pos.distance_squared_to(ref_pos)
		if score<best_score:
			best_score=score
			best_pos=cand_pos
			best_basis=rb.orthonormalized()
			best_fov=f_use

	cam.transform=Transform3D(best_basis,best_pos)
	cam.fov=best_fov
	cam.h_offset=0.
	cam.v_offset=0.


static func half_box(by0:float,by1:float,cy:float)->float:
	return maxf(40.,minf(cy-by0,by1-cy))


class CardFit:
	var pos_o:=Vector3.ZERO
	var vs:=Vector2(1280,800)
	var keep_width:=false
	var pts:=PackedVector3Array()
	var anchor:=Vector3.ZERO
	var box:=Rect2()
	var fov_lo:=34.
	var fov_hi:=52.

	func tangents(fov:float)->Vector2:
		var ht:=tan(deg_to_rad(fov)*.5)
		var aspect:=maxf(.05,vs.x/maxf(vs.y,1.))
		if keep_width:return Vector2(ht,ht/aspect)
		return Vector2(ht*aspect,ht)

	# 精确构造正交单位基：把 anchor 所在世界射线恰好映射到屏幕像素 goal（针孔射线与距离无关），
	# 旋转取相对望向 anchor 的最小弧旋转，地平线不滚转、朝向近似原视角。
	func basis_for(fov:float,goal:Vector2)->Basis:
		var to_a:=anchor-pos_o
		if to_a.length_squared()<.04:return Basis()
		var dir0:=to_a.normalized()
		var z_axis:=-dir0
		var x_raw:=Vector3.UP.cross(z_axis)
		if x_raw.length_squared()<1e-5:x_raw=Vector3.RIGHT
		var x_axis:=x_raw.normalized()
		var y_axis:=z_axis.cross(x_axis).normalized()
		var b_look:=Basis(x_axis,y_axis,z_axis)
		var t:=tangents(fov)
		var lx:=(goal.x-vs.x*.5)/(vs.x*.5)*t.x
		var ly:=(vs.y*.5-goal.y)/(vs.y*.5)*t.y
		var u1:=Vector3(lx,ly,-1.).normalized()
		var u2:=Vector3(0.,0.,-1.)
		var q:=Quaternion(u1,u2)
		return b_look*Basis(q)

	# 返回 [basis, min_x, min_y, max_x, max_y, min_depth]。
	func fit_at(fov:float,goal:Vector2)->Array:
		var b:=basis_for(fov,goal)
		var inv:=b.transposed()
		var t:=tangents(fov)
		var min_x:=INF
		var min_y:=INF
		var max_x:=-INF
		var max_y:=-INF
		var min_d:=INF
		for p in pts:
			var l:Vector3=inv*(p-pos_o)
			var d:float=-l.z
			min_d=minf(min_d,d)
			var ds:=maxf(d,.05)
			var sx:=(.5+.5*(l.x/ds)/t.x)*vs.x
			var sy:=(.5-.5*(l.y/ds)/t.y)*vs.y
			min_x=minf(min_x,sx)
			min_y=minf(min_y,sy)
			max_x=maxf(max_x,sx)
			max_y=maxf(max_y,sy)
		return [b,min_x,min_y,max_x,max_y,min_d]

	func fits_arr(a:Array)->bool:
		return a[5]>.8 and a[1]>=box.position.x and a[3]<=box.end.x and a[2]>=box.position.y and a[4]<=box.end.y

	static func rect_of(a:Array)->Rect2:
		return Rect2(a[1],a[2],maxf(0.,a[3]-a[1]),maxf(0.,a[4]-a[2]))

	# 二分求能装进 box 的最小 fov（透镜变化越小越接近原视角），加 0.35° 余量防临界贴边。
	func solve(goal:Vector2)->Array:
		var arr_lo:=fit_at(fov_lo,goal)
		if fits_arr(arr_lo):return [fov_lo,arr_lo[0],rect_of(arr_lo)]
		var a:=fov_lo
		var b:=fov_hi
		var best_f:=0.
		var best_arr:Array=[]
		for i in 12:
			var mid:=(a+b)*.5
			var arr_m:=fit_at(mid,goal)
			if fits_arr(arr_m):
				best_f=mid
				best_arr=arr_m
				b=mid
			else:
				a=mid
		if best_arr.is_empty():
			var arr_hi:=fit_at(fov_hi,goal)
			return [fov_hi,arr_hi[0],rect_of(arr_hi)]
		var f_pad:=minf(fov_hi,best_f+.35)
		var arr_pad:=fit_at(f_pad,goal)
		if fits_arr(arr_pad):return [f_pad,arr_pad[0],rect_of(arr_pad)]
		return [best_f,best_arr[0],rect_of(best_arr)]
