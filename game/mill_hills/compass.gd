extends Control
var town
const PAPER := Color("fff3ce")
const STOPS := {"05":"家","03":"公会","01":"磨坊","02":"钟楼","L02":"玩具","L01":"甜品","04":"失物","C01":"学校","C04":"图书馆","06":"驿站","17":"冰市","L08":"牧场","C02":"浴场","L09":"花房","L05":"剧场"}

func _draw() -> void:
	if town==null:return
	var full: bool=town.map_open
	var ratio:=minf((size.x-16.)/town.width,(size.y-16.)/town.depth)
	var center:Vector2=town.pos
	var offset:Vector2=size*.5-Vector2(town.width,town.depth)*ratio*.5
	if not full:
		ratio=2.35
		offset=size*.5-center*ratio
	clip_contents=true
	draw_rect(Rect2(Vector2.ZERO,size),Color("254e40ee"))
	draw_set_transform(offset,0,Vector2.ONE*ratio)
	for ring in town.layout.water:
		draw_colored_polygon(town.polygon(ring),Color("479eae"))
	for r in town.layout.roads:
		draw_polyline(town.polygon(r.xy),Color("bcaa79"),r.width)
	for h in town.houses:
		draw_colored_polygon(h.outline,Color("e79057") if h.kind=="入" else Color("838763"))
	var at:Vector2=town.pos
	draw_set_transform(Vector2.ZERO)
	if full:
		for k in STOPS:
			var p:Vector2=town.sites[k].stop*ratio+offset
			var w:float=STOPS[k].length()*15.+6.
			if k=="L02" or k=="03":p.y+=23.
			draw_rect(Rect2(p-Vector2(w*.5,15),Vector2(w,21)),Color("163537"))
			draw_string(ThemeDB.fallback_font,p-Vector2(w*.5,0),STOPS[k],HORIZONTAL_ALIGNMENT_CENTER,w,14,PAPER)
	var pin:=offset+at*ratio
	draw_circle(pin,7.,Color("973931"))
	draw_circle(pin,4.4,PAPER)
	draw_rect(Rect2(Vector2.ZERO,size),PAPER,false,2.)
	draw_string(ThemeDB.fallback_font,Vector2(size.x-27,22),"北",HORIZONTAL_ALIGNMENT_LEFT,-1,15,PAPER)
