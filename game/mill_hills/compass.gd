extends Control
var town
const PAPER := Color("fff3ce")
const STOPS := {"05":"家","03":"公会","01":"磨坊","02":"钟楼","L02":"玩具","L01":"甜品","04":"失物","C01":"学校","C04":"图书馆","06":"驿站","17":"冰市","L08":"牧场","C02":"浴场","L09":"花房","L05":"剧场"}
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
	draw_rect(Rect2(Vector2.ZERO,size),Color("244d45f2"))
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
		for k in STOPS:
			var p:Vector2=to_screen(town.sites[k].stop,offset,turn,ratio)
			var w:float=STOPS[k].length()*16.+9.
			if k=="L02" or k=="03":p.y+=23.
			if k=="17":p=to_screen(Vector2(224.5,120.),offset,turn,ratio)
			var bg:Color=Color("95502b") if k==next else Color("163537")
			if town.visited.has(k) and k!=next:bg=Color("367965")
			draw_rect(Rect2(p-Vector2(w*.5,15),Vector2(w,21)),bg)
			draw_string(ThemeDB.fallback_font,p-Vector2(w*.5,0),STOPS[k],HORIZONTAL_ALIGNMENT_CENTER,w,14,PAPER)
		var berth:=to_screen(dock.get_center(),offset,turn,ratio)
		draw_rect(Rect2(berth+Vector2(17,-11),Vector2(40,22)),Color("163537"))
		draw_string(ThemeDB.fallback_font,berth+Vector2(17,5),"码头",HORIZONTAL_ALIGNMENT_CENTER,40,14,PAPER)
		var face:Vector2=Vector2.UP.rotated(-yaw)
		var o:Vector2=face.orthogonal()*5.
		draw_colored_polygon(PackedVector2Array([pin+face*16.,pin+face*4.+o,pin+face*4.-o]),Color("973931"))
		draw_string(ThemeDB.fallback_font,Vector2(size.x-27,22),"北",HORIZONTAL_ALIGNMENT_LEFT,-1,15,PAPER)
	else:
		var side:Vector2=north.orthogonal()*3.
		draw_circle(rose,25.,Color("143d36de"))
		draw_arc(rose,11.,0.,TAU,24,PAPER,1.,true)
		draw_colored_polygon(PackedVector2Array([rose+north*8.,rose+side,rose-side]),Color("ffcf60"))
		draw_colored_polygon(PackedVector2Array([rose-north*6.,rose+side,rose-side]),Color(PAPER,0.4))
		draw_string(ThemeDB.fallback_font,rose+north*18.+Vector2(-14.,5.),"北",HORIZONTAL_ALIGNMENT_CENTER,28.,13,PAPER)
		draw_colored_polygon(PackedVector2Array([pin+Vector2(0,-14),pin+Vector2(4.5,-4),pin+Vector2(-4.5,-4)]),Color("973931"))
	draw_circle(pin,7.,Color("973931"))
	draw_circle(pin,4.4,PAPER)
	draw_rect(Rect2(Vector2.ONE,size-Vector2.ONE*2.),PAPER,false,2.)
