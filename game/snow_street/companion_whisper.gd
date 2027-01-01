extends Control
## 一次只显示一句。坐标来自角色的实际头顶，比较左、右、上方候选避开头脸和常驻提示，尾巴指向说话者，所有输入穿透。
const INK:=Color("49312b")
const CREAM:=Color("fffbec")
const EDGE:=Color("b56d4b")
const COLORS:=["e36673","408bb2","df903e","9565b4","70a149"]
const HELLO:=[
	["哎呀，戳到我啦！","有好吃的才回头哦。","再点我可要跑啦！"],
	["在呢。","我听着呢。","要不要牵着走？"],
	["怎么啦？","我猜你还会点一下。","果然。"],
	["咔嚓！","这回换你摆个姿势！","别笑……我先笑了！"],
	["到！","包包我看着呢。","我在这里！再低一点！"]
]
const PET:={
	"ear":["耳朵也想暖一暖。","嗯……这边也好。","轻点，会垂下来的。","嘿！耳朵比我先动了。","叶子歪啦？"],
	"belly":["哈哈，等等！","别闹……噗。","笑出声就算我输。","抓不到我……哎呀！","萝卜也怕痒！"],
	"face":["脸都要让你揉扁啦。","手好暖，再靠一下。","唔，耳朵别蹭歪了。","胡子也跟着动了！","圆乎乎的，对吧？"],
	"paw":["拉钩！","手给你。","轻轻碰一下。","击掌！","我来带路！"],
	"leaves":["","","","","三片都要照顾到！"]
}
var _subtitle:=preload("res://snow_street/subtitle_flow.gd").new()
var _words:Label
var _elapsed:=0.
var line:=""
var tint:=Color.WHITE
var tip:=0.
var font:Font
var font_size:=21
var panel:=StyleBoxFlat.new()
var speaker:=-1
var star:=0.
var tail_to:=Vector2.INF
var _picked_target:=Vector2.INF

func setup(game)->void:
	game.ui.add_child(self)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	font=game.ui.regular
	_words=Label.new()
	add_child(_words)
	_words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_words.add_theme_font_override("font",font)
	_words.add_theme_color_override("font_color",INK)
	_words.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_words.position=Vector2(30,0)
	panel.bg_color=CREAM
	panel.border_color=Color("78492eca")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(20)
	panel.shadow_size=5
	panel.shadow_offset=Vector2(0,3)
	panel.shadow_color=Color("36243735")
	hide()

func _draw()->void:
	draw_style_box(panel,Rect2(Vector2.ZERO,size))
	var target:=tail_to if tail_to!=Vector2.INF else Vector2(tip,size.y+30.)
	var sh:=_tail_shape(size,target)
	var dir:Vector2=sh[0]
	var edge:Vector2=sh[1]
	var reach:float=sh[2]
	var perp:=Vector2(-dir.y,dir.x).normalized()
	var base:=edge-dir*2.
	draw_colored_polygon(PackedVector2Array([base-perp*9.2,base+perp*9.2,edge+dir*reach]),panel.border_color)
	draw_colored_polygon(PackedVector2Array([base-perp*6.8+dir*1.2,base+perp*6.8+dir*1.2,edge+dir*maxf(2.,reach-3.2)]),CREAM)
	var c:=Vector2(18,size.y*.5)
	draw_circle(c+Vector2(-2.9,-4.1),2.3,tint,true,-1.,true)
	draw_circle(c+Vector2(3.1,-4.4),2.3,tint,true,-1.,true)
	draw_circle(c+Vector2(.1,2.3),4.1,tint,true,-1.,true)
	if star>.02:
		var p:=Vector2(size.x-6,4)
		for a in [Vector2.DOWN,Vector2.RIGHT]:
			draw_line(p-6.*a*star,p+6.*a*star,Color("e3a037"),2.4,true)

func _reset_subtitle()->void:
	_subtitle.finish()
	_elapsed=INF

func update_bubble(game,cue:Array,t:float)->void:
	var previous:=speaker
	hide()
	speaker=-1
	if cue.is_empty() or not game.ui.visible or game.ui.page!="" or game.snapping:
		_reset_subtitle()
		return
	var who:int=cue[0]
	if who<0 or t<cue[1] or t>=cue[2] or cue[3]=="":
		_reset_subtitle()
		return
	var m:Node3D=game.art.models[who]
	var world:Vector3=m.global_position+Vector3.UP*(1.17 if who<4 else 1.1)*game.art.RATIO[who]
	var camera:Camera3D=game.camera
	if not m.is_visible_in_tree() or camera.is_position_behind(world):
		_reset_subtitle()
		return
	var point:=camera.unproject_position(world)
	var view:=get_viewport_rect().size
	if not Rect2(Vector2.ZERO,view).has_point(point):
		_reset_subtitle()
		return
	speaker=who
	line=cue[3]
	font_size=25 if game.ui.phone else 20
	tint=Color(COLORS[who])
	size=Vector2(ceilf(font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)+49.,font_size+23.)
	var light:=smoothstep(0.,.17,t-cue[1])*(1.-smoothstep(cue[2]-.19,cue[2],t))
	if game.ui.motion_off:light=1.
	if point.y<=52. or point.y>=view.y-62.:
		_reset_subtitle()
		return
	var canvas_xf:=get_global_transform_with_canvas()
	var to_parent:Transform2D=(canvas_xf*Transform2D(0,-position)).affine_inverse()
	var head_basis:Transform3D=m.parts.head.global_transform if who<4 else m.root_joint.global_transform
	var targets_vp:Array=[]
	for o:Vector3 in [Vector3(-36.,16.,0.),Vector3(0.,22.,0.),Vector3(36.,16.,0.)]:
		var tw:Vector3=head_basis*o
		if not camera.is_position_behind(tw):targets_vp.append(camera.unproject_position(tw))
	if targets_vp.is_empty():targets_vp.append(point)
	var chosen:=_pick_position(game,point+Vector2(0,6.*(1.-light)),size,who,targets_vp)
	if chosen==Vector2.INF:
		_reset_subtitle()
		return
	position=(to_parent*chosen).round()
	var chosen_target:Vector2=_picked_target if _picked_target!=Vector2.INF else targets_vp[0]
	var local_tail:Vector2=(to_parent*chosen_target)-position
	tip=clampf(local_tail.x,24.,size.x-24.)
	tail_to=local_tail
	modulate.a=light
	var age:float=t-cue[1]
	if previous!=who or _words.text!=line or age<_elapsed:
		_subtitle.finish()
		_elapsed=0.
		_subtitle=preload("res://snow_street/subtitle_flow.gd").new()
	if _words.text!=line:_words.text=line
	if _words.get_theme_font_size("font_size")!=font_size:_words.add_theme_font_size_override("font_size",font_size)
	_words.size=Vector2(size.x-37.,size.y)
	_subtitle.show_line(_words,line,str(who),game.ui.motion_off,(cue[2]-cue[1])*.6)
	_subtitle.tick(maxf(0.,age-_elapsed))
	_elapsed=age
	star=0. if game.ui.motion_off else sin(PI*clampf((t-cue[1])/.6,0.,1.))
	queue_redraw()
	show()

static func _project_box(camera:Camera3D,xf:Transform3D,box:AABB)->Rect2:
	var lo:=Vector2.INF
	var hi:=-Vector2.INF
	for cx in [box.position.x,box.end.x]:
		for cy in [box.position.y,box.end.y]:
			for cz in [box.position.z,box.end.z]:
				var wp:Vector3=xf*Vector3(cx,cy,cz)
				if camera.is_position_behind(wp):return Rect2()
				var sp:Vector2=camera.unproject_position(wp)
				lo=lo.min(sp)
				hi=hi.max(sp)
	return Rect2(lo,hi-lo)

static func _overlap_area(a:Rect2,b:Rect2)->float:
	if a.size.x<=0. or a.size.y<=0. or b.size.x<=0. or b.size.y<=0.:return 0.
	var r:=a.intersection(b)
	return 0. if r.size.x<=0. or r.size.y<=0. else r.size.x*r.size.y

static func _tail_shape(size:Vector2,target:Vector2)->Array:
	var center:=size*.5
	var vec:=target-center
	var dir:=vec.normalized() if vec.length()>.01 else Vector2.DOWN
	var half:=size*.5
	var edge:=center+dir*minf(half.x/maxf(absf(dir.x),.001),half.y/maxf(absf(dir.y),.001))
	var reach:=minf(19.,maxf(8.,(target-edge).dot(dir)*.6))
	return [dir,edge,reach]

static func _segment_rect_entry(a:Vector2,b:Vector2,r:Rect2)->float:
	if r.size.x<=0. or r.size.y<=0.:return INF
	var d:=b-a
	var t0:=0.
	var t1:=1.
	for axis in 2:
		var o:float=a[axis]
		var dv:float=d[axis]
		var mn:float=r.position[axis]
		var mx:float=r.end[axis]
		if absf(dv)<.000001:
			if o<mn or o>mx:return INF
		else:
			var ta:float=(mn-o)/dv
			var tb:float=(mx-o)/dv
			if ta>tb:
				var tmp:=ta
				ta=tb
				tb=tmp
			t0=maxf(t0,ta)
			t1=minf(t1,tb)
			if t0>t1:return INF
	return t0

func _pick_position(game,point:Vector2,size:Vector2,who:int,targets_vp:Array)->Vector2:
	var view:Rect2=get_viewport().get_visible_rect()
	var safe:=view.grow_individual(-16.,-16.,-16.,-24.)
	if safe.size.x<size.x or safe.size.y<size.y:safe=view.grow_individual(-6.,-6.,-6.,-10.)
	if safe.size.x<size.x or safe.size.y<size.y:return Vector2.INF
	var camera:Camera3D=game.camera
	var faces:Array=[]
	var heads:Array=[]
	var icons:Array=[]
	for i in 5:
		var model:Node3D=game.art.models[i]
		if not model.is_visible_in_tree() or game.sim.people[i].zone!=game.sim.actor().zone:
			faces.append(Rect2())
			heads.append(Rect2())
			continue
		if i==4:
			faces.append(_project_box(camera,model.root_joint.global_transform,AABB(Vector3(-64,-39,-56),Vector3(128,98,112))).grow(3.))
			heads.append(_project_box(camera,model.root_joint.global_transform,AABB(Vector3(-66,-40,-50),Vector3(132,148,100))))
		else:
			faces.append(_project_box(camera,model.parts.head.global_transform,AABB(Vector3(-94,-59,-74),Vector3(188,106,148))).grow(3.))
			heads.append(_project_box(camera,model.parts.head.global_transform,AABB(Vector3(-96,-62,-60),Vector3(192,164,120))))
	for icon in game.art.icons:
		if icon is Label3D and icon.is_visible_in_tree() and icon.text!="" and not camera.is_position_behind(icon.global_position):
			icons.append(_project_box(camera,icon.global_transform,icon.get_aabb()))
	var hud:Array=[]
	var ui=game.ui
	for n in ["compact","invite_button","fold_goal","notice_label","prompt"]:
		var c:Control=ui.get(n) as Control
		if is_instance_valid(c) and c.is_visible_in_tree():
			var r:Rect2=c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)
			if r.size.x>1. and r.size.y>1.:hud.append(r)
	if ui.bottom.visible and is_instance_valid(ui.current) and ui.current.is_visible_in_tree():
		hud.append(ui.current.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,ui.current.size))
	if ui.phone:
		for n in ["actions","drawer","hours_label"]:
			var c:Control=ui.touch.get(n) as Control
			if is_instance_valid(c) and c.is_visible_in_tree():
				var r:Rect2=c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)
				if r.size.x>1. and r.size.y>1.:hud.append(r)
	var speaker_head:Rect2=heads[who] if who>=0 and who<heads.size() and heads[who].size.x>0. else Rect2(point-Vector2(50,20),Vector2(100,60))
	var top_y:=minf(point.y,speaker_head.position.y)
	var group_top:=INF
	var group_left:=INF
	var group_right:=-INF
	for i in heads.size():
		var hr:Rect2=heads[i]
		if hr.size.x<=0.:continue
		group_top=minf(group_top,hr.position.y)
		group_left=minf(group_left,hr.position.x)
		group_right=maxf(group_right,hr.end.x)
	if group_top==INF:
		group_top=top_y
		group_left=speaker_head.position.x
		group_right=speaker_head.end.x
	var group_box:=Rect2(Vector2(group_left,group_top),Vector2(maxf(40.,group_right-group_left),maxf(40.,point.y-group_top)))
	var raw:Array=[]
	for base_top in [top_y,group_top]:
		for gap in [10.,20.,34.,52.,74.,100.,130.,162.]:
			for dx in [0.,-.2,.2,-.4,.4,-.62,.62,-.88,.88]:
				raw.append(Vector2(point.x-size.x*.5+dx*size.x,minf(top_y,base_top)-size.y-gap))
	for gap in [12.,28.,48.,70.]:
		for dx in [0.,-.25,.25,-.5,.5]:
			raw.append(Vector2(group_box.get_center().x-size.x*.5+dx*size.x,group_top-size.y-gap))
	for ab:Rect2 in [speaker_head,group_box]:
		var ys:=[ab.position.y-size.y-10.,ab.position.y-size.y*.35,ab.get_center().y-size.y*.5,ab.end.y-size.y*.65,ab.end.y-size.y*.2]
		for vy in ys:
			for gap in [10.,24.,42.,66.]:
				raw.append(Vector2(ab.position.x-size.x-gap,vy))
				raw.append(Vector2(ab.end.x+gap,vy))
	var in_band:Array=[]
	var overflow:Array=[]
	var seen:={}
	var max_bottom:=speaker_head.position.y+speaker_head.size.y*.72
	for idx in raw.size():
		var p:Vector2=raw[idx]
		p.x=clampf(p.x,safe.position.x,safe.end.x-size.x)
		p.y=clampf(p.y,safe.position.y,safe.end.y-size.y)
		var key:=Vector2i(p)
		if seen.has(key):continue
		seen[key]=true
		var r:=Rect2(p,size)
		var face_hits:=0
		var face_area:=0.
		var head_area:=0.
		for fr:Rect2 in faces:
			if not r.intersects(fr):continue
			var fa:=_overlap_area(r,fr)
			if fa>.5:
				face_hits+=1
				face_area+=fa
		for hr:Rect2 in heads:
			if not r.intersects(hr):continue
			head_area+=_overlap_area(r,hr)
		var hud_hits:=0
		var hud_area:=0.
		for hr:Rect2 in hud:
			if not r.intersects(hr):continue
			var ha:=_overlap_area(r,hr)
			if ha>.5:
				hud_hits+=1
				hud_area+=ha
		var icon_area:=0.
		for ir:Rect2 in icons:
			if r.intersects(ir):icon_area+=_overlap_area(r,ir)
		var nearest:=Vector2(clampf(point.x,p.x,p.x+size.x),clampf(point.y,p.y,p.y+size.y))
		var edge_dist:=point.distance_to(nearest)
		var cheap:=float(face_hits)*1000000.+face_area*300.+float(hud_hits)*800000.+hud_area*150.+head_area*.7+icon_area*2.+edge_dist*2.+float(idx)*.05
		if p.y+size.y>max_bottom+.5:
			overflow.append([p,cheap])
		else:
			in_band.append([p,cheap])
	var pool:Array=in_band if not in_band.is_empty() else overflow
	pool.sort_custom(func(a:Array,b:Array)->bool:return float(a[1])<float(b[1]))
	var best:=Vector2.INF
	var best_target:=Vector2.INF
	var best_score:=INF
	var top_n:=mini(pool.size(),48)
	for i in top_n:
		var p:Vector2=pool[i][0]
		for tg:Vector2 in targets_vp:
			var sh:=_tail_shape(size,tg-p)
			var tdir:Vector2=sh[0]
			var tip_vp:Vector2=p+(sh[1] as Vector2)+tdir*float(sh[2])
			var ray_end:=tip_vp+tdir*1400.
			var self_t:=_segment_rect_entry(tip_vp,ray_end,faces[who] if who>=0 and who<faces.size() else Rect2())
			var blocked:=2 if self_t==INF else 0
			for j in faces.size():
				if j==who:continue
				var t_other:=_segment_rect_entry(tip_vp,ray_end,faces[j])
				if t_other<self_t-.001:blocked+=1
			var final_score:float=float(pool[i][1])+float(blocked)*450000.+tip_vp.distance_to(tg)*2.5
			if final_score<best_score:
				best_score=final_score
				best=p
				best_target=tg
	_picked_target=best_target
	return best

static func at(s:Dictionary,t:float)->Array:
	if s.is_empty():return []
	var l:int=s.lead
	var f:int=s.friend
	var two:=f>=0
	var ids:Array=s.ids
	var cues:=[]
	match s.kind:
		"greet":cues=[[l,.16,1.83,HELLO[l][s.index]]]
		"pet":cues=[[l,.27,2.48,PET[s.part][l]]]
		"sneak":
			cues=[[0,1.05,2.67,"就一小口。"],[1,2.78,4.87,"那嘴角的奶油呢？"],[0,5.,7.24,"……这块最大的给你！" if 4 not in ids else "最大的这块给 Yesbi！"]]
		"cake","chestnut":
			cues=[[l,.65,2.64,"数数，一人一块。" if two else "先尝尝边上的奶油。" if s.kind=="cake" else "栗子藏在里面呢。"]]
			if 4 in ids and l!=4:cues.append([4,3.04,5.53,"你的那块也留好啦！"])
		"cocoa":cues=[[l,.62,2.88,"趁热喝，凉了就不甜了。"],[f,3.1,5.2,"呼……有点烫嘴！"]]
		"train":cues=[[l,.55,2.68,"下一站，谁家门口？" if two else "呜——出发！"],[f,2.91,4.9,"先绕一圈再回家！"]]
		"card":cues=[[l,.52,2.6,"这里还空着一小块呢。"],[f,2.86,5.04,"留给我画只圆滚滚的小雪人！"]]
		"portrait":cues=[[l,.36,2.15,"都别笑哦。"],[f,2.45,4.74,"先笑的那位，重拍。" if f==2 else "你也进来呀！"]]
		"carrot":cues=[[l,.7,2.69,"不许把叶子也算上！" if l==4 else "这根长得好精神。"],[f,2.85,4.72,"好，你赢了。" if l==4 else "也有小叶子。"]]
		"flowers":cues=[[l,.69,2.5,"闻闻，花瓣上还有雪水呢。"],[f,2.7,4.81,"阿……嚏！"]]
		"milk","berry":cues=[[l,.83,2.86,"最后一颗……跑去哪里了？" if s.kind=="milk" else "草莓沉到底下了。"],[f,3.07,5.12,"转一下杯子试试。"]]
		"snow":cues=[[l,.63,2.76,"别动，顶着一小堆雪呢。" if two else "落在鼻子上了！"],[f,2.9,4.89,"你也有！"]]
		"shadow":cues=[[l,.47,2.25,"不许学我。"],[f,2.44,4.68,"不许学我。"]]
		"wink":cues=[[l,.51,2.29,"谁先眨眼谁就……"],[f,2.5,4.57,"你刚刚就眨了！"]]
		"yawn":cues=[[l,.71,2.35,"我才不……困……"],[f,3.25,5.31,"别冲着我打，要传染啦。"]]
		"breath":cues=[[l,.55,2.36,"呼……刚才真快。"],[f,2.63,4.85,"再歇两口气。"]]
		"waltz":cues=[[l,.8,2.69,"哒哒，哒！"]]
		"read":cues=[[2,.66,2.84,"等一下，这页有只小猫。" if two else "原来藏在这里呀。"],[f,3.1,5.42,"尾巴从下一页露出来了！"]]
		"lean":cues=[[0,.75,2.78,"就靠一下嘛，爪子走酸了。"],[1,3.33,5.24,"嗯，靠着吧，耳朵别压弯啦。"]]
		"look":cues=[[l,.74,2.94,"听，脚步声停了。" if two else "咦？"]]
		"signal":cues=[[l,.62,2.21,"看我这边！"],[f,2.45,4.92,"听见啦，走哪边？"]]
	for cue in cues:
		if cue[0] in ids and t>=cue[1] and t<cue[2]:return cue
	return []
