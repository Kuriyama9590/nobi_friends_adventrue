extends Control
var town
const PAPER := Color("fff3ce")
const STOPS := {"05":"面包房","03":"公会","01":"磨坊","02":"钟楼","L02":"玩具","L01":"甜品","04":"失物","C01":"学校","C04":"图书馆","06":"驿站","17":"冰市","L08":"牧场","C02":"浴场","L09":"花房","L05":"剧场"}
const Warm=preload("res://snow_street/ui/warm_ui.gd")
const CAPTION_PX:=21
# 对角分流密集的两组地名。偏移仅用于字签，锚点、金环、脚下坐标都用原投影。
const LABEL_SHIFT:={"03":Vector2(-28,40),"04":Vector2(24,-37),
	"L02":Vector2(-27,40),"L01":Vector2(26,-37),"17":Vector2(49,-29),
	"05":Vector2(82,0),"dock":Vector2(52,16)}
const ROSE := 28.0
const KEEP := 46.0

static func view_yaw(view:Node3D, fallback:float) -> float:
	if view==null:return fallback
	var flat:Vector2=Vector2(view.global_basis.z.x,view.global_basis.z.z)
	return atan2(flat.x,flat.y) if flat.length()>0.001 else fallback

static func to_screen(p:Vector2, offset:Vector2, turn:float, ratio:float) -> Vector2:
	return offset+p.rotated(turn)*ratio

static func to_map(q:Vector2, offset:Vector2, turn:float, ratio:float) -> Vector2:
	return (q-offset).rotated(-turn)/ratio

## 目标和北针相交时，把金环沿原方向收至罗盘外缘。
static func stop_mark(pin:Vector2, delta:Vector2, bound:Vector2, rose:Vector2, keep:float) -> Vector2:
	var d:Vector2=delta/maxf(1.,maxf(absf(delta.x)/bound.x,absf(delta.y)/bound.y))
	var q:Vector2=pin-rose
	var a:float=d.length_squared()
	var b:float=2.*q.dot(d)
	var c:float=q.length_squared()-keep*keep
	if c>0. and a>0. and c+b+a<0.:d*=(-b-sqrt(maxf(0.,b*b-4.*a*c)))/(2.*a)
	return pin+d

func captions(offset:Vector2,ratio:float,pin:Vector2,next:String)->Dictionary:
	var items:={}
	var reserved:Array[Rect2]=[Rect2(pin-Vector2(17,17),Vector2(34,34))]
	var keys:=STOPS.keys()
	keys.append("dock")
	if not next.is_empty():
		var goal:=to_screen(town.sites[next].stop,offset,0.,ratio)
		reserved.append(Rect2(goal-Vector2(22,22),Vector2(44,44)))
	for k in keys:
		var label:String=town.stop_name(k) if k in town.STAMPS else STOPS.get(k,"码头")
		var anchor:=to_screen(town.Quay.DECK.get_center() if k=="dock" else town.sites[k].stop,offset,0.,ratio)
		var dims:=Vector2(ceilf(Warm.ROUND.get_string_size(label,0,-1,CAPTION_PX).x)+24.,34.)
		var area:=Rect2(Vector2.ZERO,dims)
		var preferred:Vector2=LABEL_SHIFT.get(k,Vector2.ZERO)
		var best:=INF
		for delta:Vector2 in [preferred,Vector2(0,44),Vector2(0,-44),Vector2(68,0),Vector2(-68,0),Vector2(-48,48),Vector2(48,48),Vector2(48,-48),Vector2(-48,-48),Vector2(0,82),Vector2(0,-82),Vector2(86,48),Vector2(-86,48),Vector2(86,-48),Vector2(-86,-48),Vector2(92,0),Vector2(-92,0)]:
			var pos:Vector2=(anchor+delta-dims*.5).round().clamp(Vector2(18,18),size-dims-Vector2(18,116))
			var trial:=Rect2(pos,dims)
			var cost:=delta.distance_to(preferred)
			for rect in reserved:
				if trial.grow(9.).intersects(rect):cost+=1000.+trial.grow(9.).intersection(rect).get_area()
			if cost<best:
				area=trial
				best=cost
			if cost==0.:break
		# 领队与下一站同时贴近密集街区时，沿已有标签四边寻找最近空位。
		if best>=1000.:
			for wall in reserved:
				var start:Vector2=anchor+preferred-dims*.5
				for pos:Vector2 in [Vector2(wall.position.x-10.-dims.x,start.y),Vector2(wall.end.x+10.,start.y),Vector2(start.x,wall.position.y-10.-dims.y),Vector2(start.x,wall.end.y+10.)]:
					var trial:=Rect2(pos.round().clamp(Vector2(18,18),size-dims-Vector2(18,116)),dims)
					var cost:=trial.position.distance_to(start)
					if cost>=best:continue
					if reserved.any(func(r:Rect2)->bool:return trial.grow(9.).intersects(r)):continue
					area=trial
					best=cost
		reserved.append(area)
		items[k]=[label,anchor,area]
	return items

func _captions(items:Dictionary,next:String)->void:
	for k in items:
		var point:Vector2=items[k][1]
		var r:Rect2=items[k][2]
		if not r.has_point(point):
			draw_line(point,r.get_center(),Warm.GOLD if k==next else Warm.PAPER,2.,true)
			draw_circle(point,3.5,Warm.GOLD if k==next else Warm.PAPER)
	for k in items:
		var r:Rect2=items[k][2]
		var visited:bool=town.visited.has(k)
		var bg:=Warm.GOLD_SOFT if k==next else Warm.MINT if visited else Warm.PAPER_SOLID
		var ink:=Warm.BERRY_DEEP if k==next else Warm.PINE_DEEP
		draw_style_box(Warm.make_box(bg,Warm.GOLD if k==next else Warm.MINT_EDGE if visited else Warm.BORDER,17,2,0,0),r)
		draw_string(Warm.ROUND,r.position+Vector2(0,24),items[k][0],HORIZONTAL_ALIGNMENT_CENTER,r.size.x,CAPTION_PX,ink)

func _draw() -> void:
	if town==null:return
	var full:bool=town.map_open
	var at:Vector2=town.pos
	var yaw:float=view_yaw(town.view,town.yaw)
	var turn:float=0. if full else yaw
	var ratio:float=2.35
	var offset:Vector2=size*.5-at.rotated(turn)*ratio
	if full:
		var canvas:Vector2=size-Vector2(0,102)
		ratio=minf((canvas.x-16.)/float(town.width),(canvas.y-16.)/float(town.depth))
		offset=canvas*.5-Vector2(float(town.width),float(town.depth))*ratio*.5
	var pin:Vector2=to_screen(at,offset,turn,ratio)
	var rose:Vector2=Vector2(size.x-ROSE,ROSE)
	var north:Vector2=Vector2.UP.rotated(yaw)
	var next:String=town.destination()
	var frame:=Rect2(Vector2.ZERO,size)
	draw_style_box(Warm.make_box(Color("244d45f7"),Warm.BORDER,30 if full else 20,0,0,0),frame)
	draw_set_transform(offset,turn,Vector2.ONE*ratio)
	for ring in town.layout.water:
		draw_colored_polygon(ring,Color("479eae"))
	for r in town.layout.roads:
		draw_polyline(r.xy,Color("bcaa79"),r.width)
	# 主河保留水面，用实物轮廓标出码头和分摊；缩放、转向与道路共用坐标。
	var dock:Rect2=town.Quay.DECK
	var deck_color:=Color("d6ac72")
	draw_rect(dock,deck_color)
	for z:float in town.Quay.ENTRIES:draw_rect(Rect2(town.Quay.RAMP_X,z,dock.position.x-town.Quay.RAMP_X,3.),deck_color)
	draw_rect(town.Quay.SHED,Color("598c73"))
	draw_rect(town.PIER,deck_color)
	for i in 2:
		var hull:=Vector2(town.Quay.BERTH_X,129.5+i*9.)
		draw_rect(Rect2(hull-Vector2(.92,2.35),Vector2(1.84,4.7)),Color("944e33") if i==0 else Color("e46248"))
	for id in town.Fair.IDS:
		for pad:Rect2 in town.Fair.pads(id,town.outlines[id]):draw_rect(pad,Color("f0bc74"))
	for h in town.houses:
		draw_colored_polygon(h.outline,Color("e79057") if h.kind=="入" else Color("838763"))
	draw_set_transform(Vector2.ZERO)
	if next!="":
		var stop:Vector2=to_screen(town.sites[next].stop,offset,turn,ratio)
		var delta:Vector2=stop-pin
		if full:
			draw_arc(stop,19.,0.,TAU,40,Color("ffcf60"),3.,true)
		else:
			var mark:Vector2=stop_mark(pin,delta,size*.5-Vector2(16,16),rose,KEEP)
			draw_circle(mark,13.,Color("553a27"))
			draw_arc(mark,10.,0.,TAU,36,Color("ffcf60"),4.,true)
			if delta.length()>16.:
				var v:Vector2=delta.normalized()
				draw_colored_polygon(PackedVector2Array([mark+v*7.,mark-v*4.+v.orthogonal()*5.,mark-v*4.-v.orthogonal()*5.]),PAPER)
	if full:
		_captions(captions(offset,ratio,pin,next),next)
		var face:Vector2=Vector2.UP.rotated(-yaw)
		var o:Vector2=face.orthogonal()*5.
		draw_colored_polygon(PackedVector2Array([pin+face*16.,pin+face*4.+o,pin+face*4.-o]),Color("973931"))
		draw_string(Warm.MARKER,Vector2(size.x-43,38),"北",HORIZONTAL_ALIGNMENT_LEFT,-1,21,Warm.PAPER)
	else:
		var side:Vector2=north.orthogonal()*3.
		draw_circle(rose,25.,Color("143d36de"))
		draw_arc(rose,11.,0.,TAU,24,PAPER,1.,true)
		draw_colored_polygon(PackedVector2Array([rose+north*8.,rose+side,rose-side]),Color("ffcf60"))
		draw_colored_polygon(PackedVector2Array([rose-north*6.,rose+side,rose-side]),Color(PAPER,0.4))
		draw_string(Warm.ROUND,rose+north*18.+Vector2(-14.,5.),"北",HORIZONTAL_ALIGNMENT_CENTER,28.,15,PAPER)
		draw_colored_polygon(PackedVector2Array([pin+Vector2(0,-14),pin+Vector2(4.5,-4),pin+Vector2(-4.5,-4)]),Color("973931"))
	draw_circle(pin,7.,Color("973931"))
	draw_circle(pin,4.4,PAPER)
	draw_style_box(Warm.make_box(Color.TRANSPARENT,Warm.PAPER,30 if full else 20,7 if full else 4,0,0),frame)
