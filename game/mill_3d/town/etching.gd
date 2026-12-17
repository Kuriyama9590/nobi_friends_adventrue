extends RefCounted

## 磨坊镇的器物压边。所有构件在控件自身坐标中绘制，不引入输入层。
## 细纹只生成一次。地图使用世界坐标采样，这样小地图滚动时纸纹随街道移动。
const DEEP := Color("102937")
const IVORY := Color("fff3d7")
const BRASS := Color("d6ab69")
const GLEAM := Color("ffdfa2")
const WARM := Color("765339")
const ENAMEL := [Color("24505a"),Color("133543"),Color("0d2635")]
const VELLUM := [Color("fff8d8"),Color("f9e7bd"),Color("e3c694")]
const AMBER := [Color("fff1bd"),Color("f4d28a"),Color("d79951")]
const METAL := [Color("ffebae"),Color("bd874b"),Color("edc47c")]
static var _grain: Texture2D


static func _fibres() -> Texture2D:
	if _grain: return _grain
	var img := Image.create(128,128,false,Image.FORMAT_L8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4730
	for y in 128:
		var fibre := rng.randf()
		for x in 128:
			fibre = fibre*.8 + rng.randf()*.2
			var c := .83 + .075*rng.randf() + .05*fibre
			img.set_pixel(x,y,Color(c,c,c))
	_grain = ImageTexture.create_from_image(img)
	return _grain


static func _edge(r: Rect2,cut: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	var x := minf(cut,r.size.x*.45)
	var y := minf(cut,r.size.y*.45)
	return PackedVector2Array([
		a+Vector2(x,0),Vector2(b.x-x,a.y),Vector2(b.x,a.y+y),b-Vector2(0,y),
		b-Vector2(x,0),Vector2(a.x+x,b.y),Vector2(a.x,b.y-y),a+Vector2(0,y)
	])


static func _finish(c: CanvasItem,r: Rect2,cut: float,dye: Array,textured := false) -> void:
	var edge := _edge(r,cut)
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	# 高光在上沿，暗部留在下半截，压边在边角处接光。
	edge.insert(3,Vector2(r.end.x,r.get_center().y))
	edge.insert(8,Vector2(r.position.x,r.get_center().y))
	for p in edge:
		var t := (p.y-r.position.y)/r.size.y*2.
		var i := 0 if t < 1 else 1
		var tone: Color = dye[i].lerp(dye[i+1],t-i)
		if textured:
			uv.append(p/128.)
			tone *= Color(1.12,1.12,1.12)
		colors.append(tone)
	c.draw_polygon(edge,colors,uv,_fibres() if textured else null)


static func outline(c: CanvasItem,r: Rect2,cut: float,col: Color,width := 1.) -> void:
	var pts := _edge(r,cut)
	pts.append(pts[0])
	c.draw_polyline(pts,col,width,true)


static func plate(c: CanvasItem,r: Rect2,dye := ENAMEL,cut := 9.,hot := false) -> void:
	for i in range(3,0,-1):
		c.draw_colored_polygon(_edge(Rect2(r.position+Vector2(0,i),r.size).grow(i),cut+i),Color("130f1a27"))
	_finish(c,r,cut,METAL)
	outline(c,r,cut,Color("513b29"),1.4)
	_finish(c,r.grow(-2),cut-1,dye,true)
	outline(c,r.grow(-2),cut-1,Color("492e26bc"))
	outline(c,r.grow(-5),maxf(1.,cut-3),GLEAM if hot else Color("b8925f87"))
	var a := r.position+Vector2(cut,1)
	c.draw_line(a,Vector2(r.end.x-cut,a.y),Color("fff1bfc0"),1.,true)
	if hot: outline(c,r.grow(-1),cut,GLEAM,1.5)


static func grain(c: CanvasItem,r: Rect2,offset := Vector2.ZERO) -> void:
	c.draw_texture_rect_region(_fibres(),r,Rect2(offset,r.size),Color(1.08,1.,.88,.16),false,false)


static func glint(c: CanvasItem,at: Vector2,r: float,tone := GLEAM) -> void:
	for i in 4:
		var axis := Vector2.from_angle(i*PI/2.)
		var wing := axis.orthogonal()
		c.draw_polygon([at+axis*r,at+wing*r*.27,at-wing*r*.27],[tone,tone.darkened(.29),tone.lightened(.38)])


static func compass(c: CanvasItem,at: Vector2,r: float) -> void:
	c.draw_circle(at,r+1,DEEP,true,-1,true)
	c.draw_arc(at,r-1,0,TAU,64,BRASS,1,true)
	c.draw_arc(at,r*.57,0,TAU,56,Color("ba9359aa"),1,true)
	for i in 8:
		var d := Vector2.from_angle(i*PI/4-PI/2)
		var tip := at+d*r*(.86 if i%2==0 else .53)
		var n := d.orthogonal()*r*(.19 if i%2==0 else .11)
		var col := Color("ff9160") if i==0 else IVORY if i%2==0 else BRASS
		c.draw_colored_polygon([at,at+n,tip],col)
		c.draw_colored_polygon([at,at-n,tip],col.darkened(.38))
	c.draw_circle(at,r*.12,WARM,true,-1,true)
	c.draw_circle(at,r*.075,GLEAM,true,-1,true)
