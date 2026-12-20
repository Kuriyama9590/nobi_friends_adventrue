extends SceneTree

## game/nobi_study/ink.gd 五种新增手绘表情无头自测。不渲染图形、不开窗口、不读写存档。
## 覆盖：五只×五表情墨迹非空、角色与物件完整、坐标落在 768 画布/着色器 192 采样范围内，
## 单只表情互异、同一表情跨角色可区分，以及五个立体模型切换十种表情时正常刷新。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/friends_ink.gd

const Ink=preload("res://nobi_study/ink.gd")
const Rabbit=preload("res://nobi_study/nobi.gd")
const Carrot=preload("res://nobi_study/yesbi.gd")
const HEROES:=["Nobi","Bobo","Bibi","Banban","Yesbi"]
const OLD:=["smile","beam","wow","laugh","sleep","blink","joy"]
const NEW:=["wink","shy","pout","tear","love"]
const REQUIRED:={
	"wink":["eye_closed","mouth"],
	"shy":["eye_shy","brow_soft","blush","mouth"],
	"pout":["eye_squint","brow_angry","cheek","vein","mouth"],
	"tear":["eye_tear","brow_worry","tear","mouth"],
	"love":["eye_heart","heart_small","mouth","tongue"],
}
# ink 节点在 768×768 画布中居中、放大 4 倍，可见范围为 ±96；着色器按 /192+0.5 采样同一范围。
const SHADER_LIMIT:=96.0
# 五官必须落在脸内：普通角色 x±88、y -52..46；Nobi/Bobo 另含额顶竖耳缝到 y=-60；
# Yesbi 小脸 x±68、y -42..42。
const ENVELOPE:={
	"Nobi":Rect2(-88,-64,176,110),
	"Bobo":Rect2(-88,-64,176,110),
	"Bibi":Rect2(-88,-52,176,98),
	"Banban":Rect2(-88,-52,176,98),
	"Yesbi":Rect2(-68,-42,136,84),
}
var checks:=0
var failed:=0

func _initialize() -> void: run.call_deferred()

func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		push_error(message)

func finite_vec2(p:Vector2) -> bool:
	return is_finite(p.x) and is_finite(p.y)

func roles_of(marks:Array, kind:Variant=null) -> Dictionary:
	var out:Dictionary={}
	for m in marks:
		if kind!=null and m.kind!=kind: continue
		out[m.role]=int(out.get(m.role,0))+1
	return out

func count_role(marks:Array, role:String, kind:Variant=null) -> int:
	var n:=0
	for m in marks:
		if m.role==role and (kind==null or m.kind==kind): n+=1
	return n

func extents(m:Dictionary) -> Array:
	var lo:=Vector2(INF,INF)
	var hi:=Vector2(-INF,-INF)
	match m.kind:
		"circle":
			var c:Vector2=m.center
			var r:float=m.radius
			lo=c-Vector2(r,r)
			hi=c+Vector2(r,r)
		"stroke":
			var pad:float=m.width*0.5
			for p in m.points:
				lo=Vector2(minf(lo.x,p.x-pad),minf(lo.y,p.y-pad))
				hi=Vector2(maxf(hi.x,p.x+pad),maxf(hi.y,p.y+pad))
		"fill":
			var pad:float=m.outline*0.5
			for p in m.points:
				lo=Vector2(minf(lo.x,p.x-pad),minf(lo.y,p.y-pad))
				hi=Vector2(maxf(hi.x,p.x+pad),maxf(hi.y,p.y+pad))
	return [lo,hi]

func point_in_polygon(p:Vector2, poly:PackedVector2Array) -> bool:
	var inside:=false
	var j:=poly.size()-1
	for i in poly.size():
		var a:=poly[i]
		var b:=poly[j]
		if (a.y>p.y)!=(b.y>p.y) and p.x<(b.x-a.x)*(p.y-a.y)/(b.y-a.y)+a.x:
			inside=not inside
		j=i
	return inside

func same_points(a:PackedVector2Array, b:PackedVector2Array) -> bool:
	if a.size()!=b.size(): return false
	for i in a.size():
		if a[i].distance_to(b[i])>0.02: return false
	return true

# 父类 _heart(Vector2(35,0)) 的原始采样点，用来核对 Banban 右眼眼罩没有随表情移位变形。
func banban_eye_patch(ink:Object) -> PackedVector2Array:
	var pts:PackedVector2Array=ink._curve(Ink.HEART_COORDS, Vector2(35,0))
	if pts.size()>1 and pts[0].is_equal_approx(pts[-1]): pts.remove_at(pts.size()-1)
	return pts

func eye_anchors(hero:String) -> Array:
	match hero:
		"Bibi": return [Vector2(-41,7),Vector2(41,7)]
		"Banban": return [Vector2(-35,6),Vector2(35,3.5)]
		"Yesbi": return [Vector2(-26,1),Vector2(26,1)]
	return [Vector2(-39,5),Vector2(39,5)]

func points_signature(pts:PackedVector2Array) -> String:
	var s:=""
	for p in pts:
		s+="%.1f,%.1f;"%[p.x,p.y]
	return s

func signature(marks:Array) -> String:
	var s:=""
	for m in marks:
		s+="%s/%s:"%[m.kind,m.role]
		match m.kind:
			"stroke": s+="%.1f:"%m.width+points_signature(m.points)
			"fill": s+="%.1f:"%m.outline+points_signature(m.points)+":"+m.color.to_html()
			"circle": s+="%.1f,%.1f,%.1f:%s"%[m.center.x,m.center.y,m.radius,m.color.to_html()]
		s+="|"
	return s

func check_mark(where:String, m:Dictionary, box:Rect2) -> void:
	check(m.has("kind") and m.kind in ["stroke","fill","circle"],"%s 未知墨迹类型 %s"%[where,str(m.get("kind"))])
	check(m.has("role") and m.role is String and m.role!="","%s 缺少 role"%where)
	if not (m.has("kind") and m.kind in ["stroke","fill","circle"]): return
	match m.kind:
		"stroke":
			var pts:PackedVector2Array=m.points
			check(pts.size()>=2,"%s 线条点数不足"%where)
			check(is_finite(m.width) and m.width>0.0,"%s 线宽非法"%where)
			for p in pts:
				check(finite_vec2(p),"%s 线条坐标非有限 %s"%[where,str(p)])
		"fill":
			var pts:PackedVector2Array=m.points
			check(pts.size()>=3,"%s 填充点数不足"%where)
			check(is_finite(m.outline) and m.outline>=0.0,"%s 描边宽度非法"%where)
			var c:Color=m.color
			check(is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a) and c.a>0.0,"%s 填色非法"%where)
			for p in pts:
				check(finite_vec2(p),"%s 填充坐标非有限 %s"%[where,str(p)])
		"circle":
			check(finite_vec2(m.center)," %s 圆心非有限"%where)
			check(is_finite(m.radius) and m.radius>0.0,"%s 圆半径非法"%where)
	var e:=extents(m)
	var lo:Vector2=e[0]
	var hi:Vector2=e[1]
	check(lo.x>=-SHADER_LIMIT and hi.x<=SHADER_LIMIT and lo.y>=-SHADER_LIMIT and hi.y<=SHADER_LIMIT,
		"%s 超出着色器显示范围 ±%.0f：[%.1f, %.1f]×[%.1f, %.1f]"%[where,SHADER_LIMIT,lo.x,hi.x,lo.y,hi.y])
	check(lo.x>=box.position.x and hi.x<=box.end.x and lo.y>=box.position.y and hi.y<=box.end.y,
		"%s 超出手绘脸部包络：实际 [%.1f, %.1f]×[%.1f, %.1f]，允许 [%.1f, %.1f]×[%.1f, %.1f]"%[
			where,lo.x,hi.x,lo.y,hi.y,box.position.x,box.end.x,box.position.y,box.end.y])

func check_expression(ink:Object, hero:String, cel:String, marks:Array, box:Rect2) -> void:
	var where:="%s/%s"%[hero,cel]
	check(not marks.is_empty(),"%s 没有任何墨迹"%where)
	check(marks.size()<=80,"%s 墨迹数量异常 %d"%[where,marks.size()])
	var roles:=roles_of(marks)
	for req in REQUIRED[cel]:
		check(roles.has(req),"%s 缺少 %s"%[where,req])
	for i in marks.size():
		check_mark("%s#%d"%[where,i],marks[i],box)
	# 眼、嘴必须成套，且保留各角色造型。
	check(count_role(marks,"mouth","stroke")+count_role(marks,"mouth","fill")==1,"%s 应有一张嘴，实际 %d"%[where,count_role(marks,"mouth")])
	var mouth_marks:Array=[]
	for m in marks:
		if m.role=="mouth": mouth_marks.append(m)
	# 位置断言：眼在各自眼位附近，嘴在脸下部口部而非鼻梁。
	var anchors:=eye_anchors(hero)
	for m in marks:
		if not str(m.role).begins_with("eye_"): continue
		var e:=extents(m)
		var c:Vector2=(e[0]+e[1])*0.5
		var near:=INF
		for a in anchors: near=minf(near,c.distance_to(a))
		check(near<=36.0,"%s 眼部墨迹 %s 偏离眼位 %.1f"%[where,m.role,near])
	if mouth_marks.size()==1:
		var me:=extents(mouth_marks[0])
		var mc:Vector2=(me[0]+me[1])*0.5
		var mouth_y:=20.0 if hero=="Yesbi" else 24.0
		check(absf(mc.x)<=2.0,"%s 嘴应居中，实际中心 x=%.1f"%[where,mc.x])
		check(me[0].y>=mouth_y-6.0 and me[0].y<=mouth_y+1.5 and me[1].y>=mouth_y+1.0 and me[1].y<=mouth_y+15.0,
			"%s 嘴应在口部 y≈%.0f 附近，实际 [%.1f, %.1f]"%[where,mouth_y,me[0].y,me[1].y])
	# 兔头竖耳缝：Nobi/Bobo 新表情沿用旧绘法的同一竖笔，其余角色不新增。
	if hero in ["Nobi","Bobo"]:
		var seams:Array=[]
		for m in marks:
			if m.role=="ear_seam": seams.append(m)
		check(seams.size()==1,"%s 应保留一条额顶竖耳缝"%where)
		if seams.size()==1:
			var sm:Dictionary=seams[0]
			check(sm.kind=="stroke" and sm.color==Ink.INK and absf(sm.width-4.1)<0.01,"%s 竖耳缝笔触应与原表情一致"%where)
			var lo_y:=INF
			var hi_y:=-INF
			var max_x:=0.0
			for p in sm.points:
				lo_y=minf(lo_y,p.y)
				hi_y=maxf(hi_y,p.y)
				max_x=maxf(max_x,absf(p.x))
			check(max_x<=0.01 and lo_y<=-59.99 and hi_y>=-36.01,"%s 竖耳缝应从 (0,-60) 竖直到 (0,-36)，实际 x≤%.2f y[%.1f, %.1f]"%[where,max_x,lo_y,hi_y])
	else:
		check(count_role(marks,"ear_seam")==0,"%s 不应额外添加竖耳缝"%where)
	# Banban 右眼眼罩在所有新表情中都固定为原位原形的墨色心眼。
	if hero=="Banban":
		var patch:=banban_eye_patch(ink)
		var right_patch:=false
		for m in marks:
			if m.role=="eye_heart" and m.kind=="fill" and m.color==Ink.INK:
				var pe:=extents(m)
				var pc:Vector2=(pe[0]+pe[1])*0.5
				if pc.x>0.0:
					right_patch=true
					check(same_points(m.points,patch),"%s 右眼眼罩应与原画心眼同位同形，不可随表情移位变形"%where)
		check(right_patch,"%s 应保留 Banban 右眼墨色心眼"%where)
	if cel=="wink":
		check(count_role(marks,"mouth","stroke")==1 and count_role(marks,"tongue")==0,"%s 眨眼应保留闭口弯嘴，不能出现舌头或内圈"%where)
		if mouth_marks.size()==1:
			var lips:PackedVector2Array=mouth_marks[0].points
			check(lips.size()==25 and lips[0].x< -7. and lips[-1].x>7. and lips[6].y>lips[12].y and lips[18].y>lips[12].y,"%s 微笑应有两段上扬的嘴角"%where)
		check(count_role(marks,"eye_closed")>=2,"%s 眨单眼应画出闭眼弧与睫毛"%where)
		if hero=="Banban":
			check(count_role(marks,"eye_heart","fill")>=1,"%s 应保留 Banban 右眼心眼"%where)
		else:
			check(count_role(marks,"eye_open")>=2,"%s 应保留一只睁眼"%where)
	if cel=="shy":
		check(count_role(marks,"blush","fill")==2,"%s 应有两侧腮红底"%where)
		check(count_role(marks,"blush","stroke")==6,"%s 应有六道腮红斜线，实际 %d"%[where,count_role(marks,"blush","stroke")])
		for m in marks:
			if m.role=="blush" and m.kind=="fill":
				var c:Color=m.color
				check(c.a<0.7 and c.r>c.g and c.r>c.b,"%s 腮红应为半透明暖粉色"%where)
				var be:=extents(m)
				var bc:Vector2=(be[0]+be[1])*0.5
				check(absf(bc.x)>=(48.0 if hero=="Yesbi" else 60.0) and bc.y>=(8.0 if hero=="Yesbi" else 18.0),"%s 腮红应贴在脸颊两侧，实际中心 (%.1f, %.1f)"%[where,bc.x,bc.y])
		if hero=="Banban":
			check(count_role(marks,"eye_heart","fill")>=1,"%s 应保留 Banban 右眼心眼"%where)
		else:
			check(count_role(marks,"eye_shy")>=6,"%s 两只害羞眼都应带睫毛"%where)
	if cel=="pout":
		check(count_role(marks,"brow_angry","stroke")==2,"%s 应有两条怒眉"%where)
		check(count_role(marks,"cheek","stroke")==2,"%s 应有两道鼓腮弧"%where)
		check(count_role(marks,"vein","stroke")==4,"%s 青筋应由四段组成，实际 %d"%[where,count_role(marks,"vein","stroke")])
		if hero=="Banban":
			check(count_role(marks,"eye_squint")>=2 and count_role(marks,"eye_heart","fill")>=1,"%s 应眯左眼并保留心眼"%where)
		else:
			check(count_role(marks,"eye_squint")>=2,"%s 应眯起两眼"%where)
	if cel=="tear":
		check(count_role(marks,"brow_worry","stroke")==2,"%s 应有两条委屈眉"%where)
		# Banban 右眼是心眼，只有左眼含泪：泪池 + 掉落泪滴 + 泪滴高光 = 3 笔。
		var need_tear:=3 if hero=="Banban" else 4
		check(count_role(marks,"tear")>=need_tear,"%s 应含泪池/泪珠与掉落泪滴，实际 %d"%[where,count_role(marks,"tear")])
		var blue:=0
		var drop:Dictionary={}
		var drop_e:Array=[]
		var tallest:=-1.0
		for m in marks:
			if m.role=="tear" and m.kind=="fill":
				var c:Color=m.color
				if c.b>c.r and c.b>0.75: blue+=1
				var te:=extents(m)
				var th:float=te[1].y-te[0].y
				if th>tallest: tallest=th; drop=m; drop_e=te
		check(blue>=2 if hero=="Banban" else blue>=3,"%s 泪池和泪滴应为浅蓝色，实际 %d"%[where,blue])
		# 掉落泪滴是泪系填充中最高的一笔，必须贴在脸侧而不是脸中间。
		check(not drop.is_empty(),"%s 缺少掉落泪滴"%where)
		if not drop.is_empty():
			var dc:Vector2=(drop_e[0]+drop_e[1])*0.5
			var side_x:=36.0 if hero=="Yesbi" else 48.0
			var side_y:=22.0 if hero=="Yesbi" else 30.0
			var edge_min:=30.0 if hero=="Yesbi" else 44.0
			check(absf(dc.x)>=side_x,"%s 掉落泪滴应在脸侧，实际中心 x=%.1f 过近中线"%[where,dc.x])
			check(dc.y>=side_y,"%s 掉落泪滴应在眼下脸颊，实际中心 y=%.1f"%[where,dc.y])
			check((drop_e[0].x>0.0 or drop_e[1].x<0.0) and minf(absf(drop_e[0].x),absf(drop_e[1].x))>=edge_min,
				"%s 泪滴不应跨过脸中线，实际 x[%.1f, %.1f]"%[where,drop_e[0].x,drop_e[1].x])
		if hero=="Banban":
			check(count_role(marks,"eye_tear")>=4 and count_role(marks,"eye_heart","fill")>=1,"%s 应含泪左眼并保留心眼"%where)
		else:
			check(count_role(marks,"eye_tear")>=4,"%s 两只眼都应有含泪高光"%where)
	if cel=="love":
		# 舌头必须贴在嘴内，轮廓和描边都不探出嘴外。
		var tongues:Array=[]
		for m in marks:
			if m.role=="tongue": tongues.append(m)
		check(tongues.size()==1,"%s 应有一条舌头，实际 %d"%[where,tongues.size()])
		if tongues.size()==1 and mouth_marks.size()==1 and mouth_marks[0].kind=="fill":
			var tm:Dictionary=tongues[0]
			var mp:PackedVector2Array=mouth_marks[0].points
			var tlo:=Vector2(INF,INF)
			var thi:=Vector2(-INF,-INF)
			for p in tm.points:
				tlo=Vector2(minf(tlo.x,p.x),minf(tlo.y,p.y))
				thi=Vector2(maxf(thi.x,p.x),maxf(thi.y,p.y))
			var tc:Vector2=(tlo+thi)*0.5
			var rx:float=(thi.x-tlo.x)*0.5+tm.outline*0.5
			var ry:float=(thi.y-tlo.y)*0.5+tm.outline*0.5
			check(point_in_polygon(tc,mp),"%s 舌头中心应贴在嘴内，实际 (%.1f, %.1f)"%[where,tc.x,tc.y])
			var inside:=true
			for i in 24:
				var a:=TAU*i/24.0
				var p:=tc+Vector2(cos(a)*rx,sin(a)*ry)
				if not point_in_polygon(p,mp): inside=false
			check(inside,"%s 舌头及描边不应探出嘴外"%where)
	if cel=="love":
		check(count_role(marks,"eye_heart","fill")==2,"%s 应有两只爱心眼，实际 %d"%[where,count_role(marks,"eye_heart","fill")])
		check(count_role(marks,"heart_small","fill")==2,"%s 应有两颗漂浮小爱心"%where)
		if hero=="Banban":
			# 左眼是粉色爱心，右眼固定为墨色眼罩；眼罩与头带不能因换表情消失。
			var left_pink:=0
			var right_black:=0
			for m in marks:
				if m.role=="eye_heart" and m.kind=="fill":
					var e:=extents(m)
					var c:Vector2=(e[0]+e[1])*0.5
					var col:Color=m.color
					if c.x<0.0:
						check(col.r>0.85 and col.r>col.g and col.b>col.g,"%s 左眼爱心应为粉色，不可涂成黑色眼罩"%where)
						left_pink+=1
					else:
						check(col==Ink.INK,"%s 右眼眼罩固定黑色，不随爱心眼换色"%where)
						right_black+=1
			check(left_pink==1 and right_black==1,"%s 应左粉右黑两颗爱心眼，实际 左%d 右%d"%[where,left_pink,right_black])
		else:
			var pink:=0
			for m in marks:
				if m.role=="eye_heart" and m.kind=="fill":
					var c:Color=m.color
					if c.r>0.85 and c.r>c.g and c.b>c.g: pink+=1
			check(pink==2,"%s 爱心眼应为暖粉色"%where)
	# 组合墨迹总体外接框应覆盖双眼到嘴，不能缩成一点。
	var all_lo:=Vector2(INF,INF)
	var all_hi:=Vector2(-INF,-INF)
	for m in marks:
		var e:=extents(m)
		all_lo=Vector2(minf(all_lo.x,e[0].x),minf(all_lo.y,e[0].y))
		all_hi=Vector2(maxf(all_hi.x,e[1].x),maxf(all_hi.y,e[1].y))
	check(all_hi.x-all_lo.x>=30.0 and all_hi.y-all_lo.y>=26.0,"%s 墨迹包围盒过小 %.1f×%.1f"%[where,all_hi.x-all_lo.x,all_hi.y-all_lo.y])

func check_models() -> void:
	for hero in HEROES:
		var model
		if hero=="Yesbi":
			model=Carrot.new()
		else:
			model=Rabbit.new()
			model.hero=hero
		root.add_child(model)
		await process_frame
		check(model.ink!=null,"%s 缺少 ink 节点"%hero)
		check(model.ink.get_script()==Ink,"%s ink 未使用 nobi_study/ink.gd"%hero)
		check(model.ink.hero==hero,"%s ink.hero 应为 %s，实际 %s"%[hero,hero,str(model.ink.hero)])
		for cel in OLD+NEW:
			model.animate({},cel,0.0,false)
			check(model.ink.cel==cel,"%s 切换 %s 失败，实际 %s"%[hero,cel,str(model.ink.cel)])
			check(model.canvas.render_target_update_mode==SubViewport.UPDATE_ONCE,"%s/%s 后表情画布未请求刷新"%[hero,cel])
		model.queue_free()
		await process_frame

func run() -> void:
	var src=load("res://nobi_study/ink.gd") as GDScript
	check(src!=null and src.can_instantiate(),"ink.gd 无法加载")
	if src==null or not src.can_instantiate():
		print("Friends ink: 模块加载失败")
		quit(1)
		return
	check(Ink.VIEW_LIMIT==SHADER_LIMIT,"VIEW_LIMIT 应为 96，对应 768 画布 ÷ 2 ÷ 4 倍缩放与 192 着色器采样范围")
	check(Ink.EXTRA_CELS==NEW,"EXTRA_CELS 应恰为 wink/shy/pout/tear/love，实际 %s"%str(Ink.EXTRA_CELS))
	var ink=Ink.new()
	var signatures_by_cel:Dictionary={}
	for cel in NEW: signatures_by_cel[cel]=[]
	for hero in HEROES:
		var seen:Dictionary={}
		for cel in NEW:
			var marks:Array=ink.expression_marks(hero,cel)
			check_expression(ink,hero,cel,marks,ENVELOPE[hero])
			var sig:=signature(marks)
			check(not seen.has(sig),"%s 的 %s 与 %s 墨迹完全相同，缺少辨识度"%[hero,cel,str(seen.get(sig,""))])
			seen[sig]=cel
			signatures_by_cel[cel].append(sig)
	# 同一表情在五个角色上应有各自的眉眼嘴比例和特征，而不是同一套图。
	for cel in NEW:
		var arr:Array=signatures_by_cel[cel]
		var uniq:Dictionary={}
		for s in arr: uniq[s]=true
		check(uniq.size()==HEROES.size(),"%s 在五个角色上应各不相同，实际仅 %d 种"%[cel,uniq.size()])
	ink.free()
	await check_models()
	print("Friends ink: %d checks，%d failed"%[checks,failed])
	quit(1 if failed else 0)
