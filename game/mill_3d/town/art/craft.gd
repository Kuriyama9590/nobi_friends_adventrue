extends RefCounted

## 图集保留构件之间的透明留白。每个构件独立取样，铰链、轮轴和灯芯的落点由使用处决定。
const OAK := "res://mill_3d/town/art/oakwork.png"
const SHOP := "res://mill_3d/town/art/trades.png"
const GUILD := "res://mill_3d/town/art/guild.png"
const HEARTH := "res://mill_3d/town/art/hearth.png"
const SURFACES := "res://mill_3d/town/art/surfaces.png"
enum { DOOR, WINDOW, LAMP, IVY, BREAD, COMPASS, WHEEL, BELL, GRAIN, BAKERY, POT, AWNING,
	COTTAGE, STAR_DOOR, DORMER, CHIMNEY, NOTICE, BANNER, OVEN, LOAF, HERBS, STAIRS, RUG, STAR_AWNING }
const SHEETS := [OAK, SHOP, GUILD, HEARTH]
const PARTS := [
	Rect2(85,13,342,484), Rect2(525,73,484,406), Rect2(1129,8,244,489),
	Rect2(10,529,462,474), Rect2(487,574,535,395), Rect2(1022,521,492,445),
	Rect2(26,15,476,478), Rect2(565,7,406,493), Rect2(1048,14,462,480),
	Rect2(4,576,517,370), Rect2(531,525,448,473), Rect2(1024,671,512,214),
	Rect2(101,19,295,470), Rect2(601,18,283,471), Rect2(985,62,543,370),
	Rect2(97,530,283,471), Rect2(466,580,539,344), Rect2(1111,529,304,471),
	Rect2(9,173,506,263), Rect2(575,132,390,288), Rect2(1080,12,382,490),
	Rect2(40,536,447,452), Rect2(528,629,479,268), Rect2(1026,663,504,205)
]
const CLAY := Rect2(8,8,609,610)
const SLATE := Rect2(635,8,609,610)
const LIME := Rect2(8,636,610,610)
const OAK_BOARDS := Rect2(636,636,610,610)
static var _textures: Dictionary[String, Texture2D] = {}


static func sheet(path: String) -> Texture2D:
	if not _textures.has(path):
		# 双击试玩脚本时可能未导入工程。导出包则由 Godot 加载已带 mipmap 的贴图。
		if FileAccess.file_exists(path):
			var img := Image.new()
			var bytes := FileAccess.get_file_as_bytes(path)
			var error := img.load_jpg_from_buffer(bytes) if path.ends_with(".jpg") else img.load_png_from_buffer(bytes)
			if error != OK:
				push_error("无法读取磨坊镇图集 "+path)
				return null
			img.generate_mipmaps()
			_textures[path] = ImageTexture.create_from_image(img)
		else:
			_textures[path] = load(path)
	return _textures[path]


static func part(p: CanvasItem,id: int,to: Rect2,tint := Color.WHITE,mirror := false) -> void:
	# 挂件的偏移影与梁木一致，阴影只沿素材轮廓落下。轮缘、地毯和落地道具另画接触影。
	var tex := sheet(SHEETS[floori(id/6.0)])
	var offset := Vector2(2.4,4.1)*clampf(to.size.y/90.,.34,1.5)
	if mirror: to.size.x *= -1
	if id in [DOOR,WINDOW,LAMP,IVY,COMPASS,BAKERY,AWNING,STAR_AWNING,STAR_DOOR,COTTAGE,DORMER,CHIMNEY,NOTICE,BANNER,HERBS]:
		p.draw_texture_rect_region(tex,Rect2(to.position+offset,to.size),PARTS[id],Color("160d1a69"))
	p.draw_texture_rect_region(tex,to,PARTS[id],tint*Color("f4f0e9"))


## 四个顶点从左上顺时针。让屋瓦沿屋面收坡，梁木纹理沿梁走向铺贴。
static func surface(p: CanvasItem,points: PackedVector2Array,src: Rect2,colors: PackedColorArray,flip := false) -> void:
	var tex := sheet(SURFACES)
	var a := src.position/tex.get_size()
	var b := src.end/tex.get_size()
	if flip:
		var left := a.x
		a.x = b.x
		b.x = left
	p.draw_polygon(points,colors,[a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)],tex)


static func beam(p: CanvasItem,a: Vector2,b: Vector2,w: float,tint := Color.WHITE) -> void:
	var n := (b-a).normalized().orthogonal()
	if n.dot(Vector2(-0.7,-1))<0: n = -n
	var v := n*w*0.5
	var index := posmod(roundi(a.x*0.7+a.y),7)
	var light := tint.lightened(0.13)
	var dark := tint.darkened(0.31)
	var offset := Vector2(1.3,2.6)
	p.draw_line(a+offset,b+offset,Color("2d1827a4"),w+2,true)
	surface(p,[a+v,b+v,b-v,a-v],Rect2(639,636+77*index,600,60),[light,tint,dark,tint.darkened(.16)])
	p.draw_line(a+v,b+v,Color("ffe0a176"),clampf(w*.09,.7,1.7),true)
	p.draw_line(a-v,b-v,Color("2c1726b0"),clampf(w*.13,.7,2.3),true)
