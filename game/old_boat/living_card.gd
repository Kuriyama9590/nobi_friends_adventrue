extends "res://old_boat/ink.gd"

## 《旧船的灯》动态羁绊卡。底画无人物。把船、近舷和夜空分别绘制，
## 六人直接采样游戏骨架，水面、流星与光点使用各自的运动轨迹。
const Actor = preload("res://actor/actor.gd")
const Friend = preload("res://actor/actor.tscn")
const Child = preload("res://old_boat/child.gd")
const Props = preload("res://old_boat/props.gd")
const PLATE := "res://old_boat/star_river.png"
const SIZE := Vector2(888,1776)
const PIVOT := Vector2(444,1172)
const ACTOR_ORIGIN := Vector2(0,360)
const HULL := [20,925,49,902,123,883,229,862,382,843,541,832,661,834,752,843,785,859,
	824,859,853,873,871,900,876,935,849,959,829,969,771,983,740,1118,684,1197,
	632,1248,545,1263,365,1257,161,1224,105,1167,54,1118,17,1046,41,973]
const RAIL := [29,975,62,978,103,992,178,1022,257,1036,343,1033,529,1010,672,987,
	704,970,744,903,786,859,824,859,853,873,871,900,876,935,849,959,829,969,771,983,
	740,1118,684,1197,632,1248,545,1263,365,1257,161,1224,105,1167,54,1118,17,1046,41,993]
const STARS := [Vector2(107,100),Vector2(279,150),Vector2(450,293),Vector2(619,159),
	Vector2(190,268),Vector2(206,427),Vector2(675,428),Vector2(797,273),Vector2(155,755),
	Vector2(710,736),Vector2(104,631),Vector2(698,586),Vector2(310,367),Vector2(592,366),
	Vector2(445,47),Vector2(841,617),Vector2(82,804),Vector2(390,181),Vector2(148,1277),
	Vector2(277,1333),Vector2(407,1495),Vector2(680,1443),Vector2(448,1671)]
const GOLD := Color("ffda72")
const WHITE := Color("ffffdf")
const TEAL := Color("64f9ff")
static var _plate: Texture2D
var elapsed := 0.0
var _boat := Node2D.new()
var _water := Node2D.new()
var _sky := Node2D.new()
var _cast := Node2D.new()
var _friends: Array[Actor] = []
var _child := Child.new()
var _jar := Props.new("jar")
var _light := ShaderMaterial.new()
var _font := SystemFont.new()
var _current := Art._curve([64,1209,80,1284,439,1228,454,1284,
	461,1323,124,1310,118,1410,113,1525,528,1472,565,1579])
var _eddy := Art._curve([678,1155,776,1131,886,1230,682,1290,
	594,1316,438,1293,392,1338,355,1387,533,1353,556,1390])


func _ready() -> void:
	if not _plate:
		if FileAccess.file_exists(PLATE):
			# 源码试玩包可在首次导入前启动，导出的游戏则走 Godot 资源管线。
			var image := Image.new()
			if image.load_png_from_buffer(FileAccess.get_file_as_bytes(PLATE)) != OK:
				push_error("星河底画读取失败")
				return
			image.generate_mipmaps()
			_plate = ImageTexture.create_from_image(image)
		else:
			_plate = load(PLATE)
	_font.font_names = PackedStringArray(["STKaiti","KaiTi","Kaiti SC","Microsoft YaHei","Noto Sans CJK SC"])
	_font.font_weight = 700
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	scale = Vector2(298,628)/SIZE
	position = Vector2(-149,-314)
	_sky.draw.connect(_draw_sky)
	add_child(_sky)
	_boat.draw.connect(_cut.bind(_boat,HULL))
	add_child(_boat)
	_build_cast()
	var front := Node2D.new()
	front.draw.connect(_cut.bind(front,RAIL))
	_boat.add_child(front)
	_water.draw.connect(_draw_water)
	add_child(_water)
	var title := Node2D.new()
	title.draw.connect(_draw_title.bind(title))
	add_child(title)
	sample(0.0)


func _draw() -> void:
	if _plate: draw_texture_rect(_plate,Rect2(Vector2.ZERO,SIZE),false)


func _cut(layer: Node2D,outline: Array) -> void:
	var path := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in range(0,outline.size(),2):
		var p := Vector2(outline[i],outline[i+1])
		path.append(p-PIVOT)
		uv.append(p/SIZE)
	layer.draw_colored_polygon(path,Color.WHITE,uv,_plate)


func _build_cast() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(888,760)
	view.transparent_bg = true
	view.msaa_2d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	_cast.position = -ACTOR_ORIGIN
	view.add_child(_cast)
	_cast.add_child(_child)
	_child.position = Vector2(416,881)
	_child.scale = Vector2.ONE*1.51
	_child.sample("show",1)
	var ledger := Props.new("book")
	ledger.position = Vector2(428,824)
	ledger.scale = Vector2.ONE*1.14
	ledger.rotation = 0.05
	ledger.z_index = 18
	_cast.add_child(ledger)
	for i in 5:
		var actor: Actor = Friend.instantiate()
		actor.set_hero(Actor.HEROES[i])
		_friends.append(actor)
		_cast.add_child(actor)
		actor.position = [Vector2(321,1016),Vector2(690,892),Vector2(146,908),Vector2(636,1036),Vector2(494,1036)][i]
		actor.scale = Vector2.ONE*[1.29,1.21,1.20,1.06,0.74][i]
		actor.z_index = [36,12,12,36,60][i]
	_jar.handled = true
	_jar.lit = true
	_jar.scale = Vector2.ONE*0.62
	_jar.z_index = _friends[0].z_index+6
	_cast.add_child(_jar)
	var sprites := Sprite2D.new()
	sprites.centered = false
	sprites.texture = view.get_texture()
	sprites.position = ACTOR_ORIGIN-PIVOT
	sprites.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_light.shader = preload("res://old_boat/card_light.gdshader")
	sprites.material = _light
	_boat.add_child(sprites)


func _process(delta: float) -> void:
	sample(elapsed+delta)


func sample(t: float) -> void:
	elapsed = t
	# 船和近舷绕相同的吃水点轻摇。人物各自呼吸、歪头和眨眼。
	_boat.position = PIVOT+Vector2(1.4*sin(1.57*t),4.6*sin(2.15*t)+1.6*sin(3.7*t))
	_boat.rotation = 0.009*sin(t*1.62)
	_child.position.y = 881+2.7*sin(t*2.4)
	_child.rotation = -0.044+0.018*sin(t*1.84)
	_child.note.rotation = 0.16+0.068*sin(t*2.5)
	for i in 5:
		var hero := _friends[i]
		var pulse := t*(1.83+0.1*i)+2*i
		hero.sample("idle",fposmod(pulse/TAU,1),false,false,false)
		hero.head.rotation += [-0.075,0.13,-0.11,0.12,0.10][i]
		if fposmod(t+0.83*i,4.38)>0.14:
			hero.head.get_node("Face").set_cel(["smile","beam","joy","laugh","laugh"][i])
		else:
			hero.head.get_node("Face").set_cel("blink")
		if i == 4: hero.position.y = 1036-16*pow(maxf(0,sin(pulse)),4)
		if i == 1 or i == 2 or i == 3:
			var hand: Bone2D = hero.body.get_node("RightHand" if i==2 else "LeftHand")
			hand.rotation_degrees = (30+6*sin(pulse))*(-1 if i==2 else 1)
			hand.position.y -= 13+4*sin(pulse)
			hand.get_node("Paw").set_layer(7)
	var nobi := _friends[0]
	var paw: Bone2D = nobi.body.get_node("RightHand")
	paw.rotation_degrees = -14
	paw.position = Vector2(60,-19+2*sin(t*2.55))
	paw.get_node("Paw").set_layer(7)
	var grip := _cast.to_local(paw.to_global(Vector2(7,1)))
	_jar.rotation = sin(t*2.2+0.6)*0.13
	_jar.position = grip-_jar.transform.basis_xform(Props.GRIP)
	_light.set_shader_parameter("flame",_jar.position-ACTOR_ORIGIN)
	_light.set_shader_parameter("glow",1.0+0.13*sin(t*3.4))
	_sky.queue_redraw()
	_water.queue_redraw()


func _flare(layer: Node2D,p: Vector2,r: float,alpha: float) -> void:
	for i in 9:
		layer.draw_circle(p,r*(1.42-i*0.143),Color(1,0.65,0.19,alpha*0.055),true,-1,true)
	layer.draw_colored_polygon(Art.star(p,r,4,0.21),Color(1,0.93,0.57,alpha))
	layer.draw_colored_polygon(Art.star(p,r*0.67,4,0.26),Color(WHITE,alpha))


func _draw_sky() -> void:
	for i in STARS.size():
		var pulse := pow(0.5+0.5*cos(i*5.27+elapsed*(2.5+fmod(i*0.83,1.65))),3)
		_flare(_sky,STARS[i],(12+16*pulse)*(1.45 if i==2 else 1.0),pulse)
	for i in 45:
		var p := Vector2(68+fmod(431.73*i,745),86+fposmod(190.12*i,779))
		var k := pow(maxf(0,sin(elapsed*2.63+i*4.23)),4)
		if k>0.05: _flare(_sky,p,7+5*k,k)
	_meteor(Vector2(777,78),Vector2(232,332),5.6,0.18)
	_meteor(Vector2(653,110),Vector2(92,560),7.4,3.93)


func _meteor(from: Vector2,to: Vector2,period: float,offset: float) -> void:
	var phase := fposmod(elapsed+offset,period)
	if phase>1.26: return
	var v := from.lerp(to,phase*0.79)
	var dir := v.direction_to(from)
	var a := smoothstep(0,0.15,phase)*(1.0-smoothstep(0.85,1.26,phase))
	for j in 25:
		var f := 1.0-j/25.0
		var p := v+dir*(j*6.8)
		if p.x>805 or p.y<66: break
		_sky.draw_line(p,p+dir*7.5,Color(1,0.74,0.39,a*f*0.24),13*f,true)
		_sky.draw_line(p,p+dir*7.5,Color(WHITE,a*f),4.8*f,true)
		if j%4==0: _sky.draw_circle(p+Vector2(0,5*sin(j*2.4)),3,Color(GOLD,a*f),true,-1,true)
	_flare(_sky,v,22,a)


func _draw_water() -> void:
	# 在画好的水色上顺着船尾、回旋水道和灯影铺三道独立流动的波纹。
	_flow(_current,TEAL,0.154)
	_flow(_eddy,GOLD,0.192)
	for i in 49:
		var progress := fposmod(elapsed*(0.087+0.007*(i%7))+i*0.3123,1.0)
		var amplitude := 16.0+9*sin(i*6.72)
		var wave := PackedVector2Array()
		var reach := 0.005+0.028*(i%6)/5.0
		for k in 9:
			var u := progress+k*reach/8.0
			var x := 442+286*sin(u*TAU+0.65)
			var y := 1268+u*264+amplitude*sin(6.7*i+u*7)
			wave.append(Vector2(x,y))
		var a := sin(PI*progress)*(0.31+0.25*sin(elapsed*3+i))
		var mid := wave[4]
		if mid.distance_to(Vector2(277,1436))<98 or mid.distance_to(Vector2(660,1332))<126:
			continue
		_water.draw_polyline(wave,Color(TEAL if i%3==0 else WHITE,a),1.6+1.4*(i%3),true)
	for i in 32:
		var phase := fposmod(i*0.327+elapsed*0.57,1.0)
		var p := Vector2(555-104*phase+sin(i*9.21+elapsed*2.3)*58,1258+phase*151)
		if p.x>557 and p.y>1291: continue
		var w := Vector2(7+20*phase,0.8)
		_water.draw_line(p-w,p+w,Color(GOLD,0.61*sin(phase*PI)),3,true)
	for p in [Vector2(281,1454),Vector2(666,1379),Vector2(520,1254)]:
		for k in 2:
			var f := fposmod(elapsed*0.47+k*0.5,1)
			var r := 58+65*f
			var wave := PackedVector2Array()
			for j in 26:
				var v := Vector2.from_angle(0.12+2.9*j/25)
				wave.append(p+v*Vector2(r,r*0.19))
			_water.draw_polyline(wave,Color(WHITE,0.71*sin(f*PI)),2.5,true)
	_flare(_water,_boat.transform*(Vector2(815,1050)-PIVOT),36+13*sin(elapsed*2.45),0.77)


func _flow(points: PackedVector2Array,tint: Color,speed: float) -> void:
	for i in 17:
		var t := fposmod(elapsed*speed+i*0.177,1.0)
		var path := PackedVector2Array()
		var width := PackedColorArray()
		for j in 16:
			var u := (t+j*0.004)*(points.size()-1)
			if u >= points.size()-1: break
			var p := points[int(u)].lerp(points[int(u)+1],fposmod(u,1))
			p.y += 7.5*sin(i*2.19+u*0.5)
			path.append(p)
			width.append(Color(tint,0.82*sin(j*PI/15.0)*sin(PI*t)))
		if path.size() < 2: continue
		_water.draw_polyline_colors(path,width,3.8,true)
		if i%3 == 0 and path.size()>=9: _flare(_water,path[8],10,sin(t*PI))


func _draw_title(layer: Node2D) -> void:
	layer.draw_set_transform(Vector2(442,1540))
	var plaque := Art._curve([-204,0,-153,-60,-97,-31,0,-58,97,-31,153,-60,204,0,
		153,60,97,31,0,58,-97,31,-153,60,-204,0])
	layer.draw_colored_polygon(plaque,Color("142846ed"))
	layer.draw_polyline(plaque,Color("9d5926"),12,true)
	layer.draw_polyline(plaque,GOLD,6,true)
	layer.draw_polyline(plaque,WHITE,1.8,true)
	for side in [-1,1]:
		layer.draw_colored_polygon(Art.star(Vector2(152*side,0),18,4,0.38),GOLD)
	layer.draw_string(_font,Vector2(-180,20),"旧船的灯",HORIZONTAL_ALIGNMENT_CENTER,360,62,Color("fff3bb"))
