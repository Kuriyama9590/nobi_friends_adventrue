extends Control

## 取景框与实际快门共用这一层。只在拍照时出现，独立于操作按钮。
const STYLES = ["原片","雪夜","糖果","金色邮票","星河"]
var kind := 0
var pages := []
var index := 0
var viewed: ImageTexture
var path: String

func _ready() -> void:
	size = Vector2(1280,800)
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()

func choose(id: int) -> void:
	kind = id
	queue_redraw()

func _draw() -> void:
	var shade := Color(0.02,0.08,0.11,0.68)
	for band in [Rect2(-4096,-4096,4096,9000),Rect2(1280,-4096,4096,9000),Rect2(0,-4096,1280,4096),Rect2(0,800,1280,4096)]:
		draw_rect(band,shade)
	if not kind: return
	var ivory := Color("fff4d4")
	var ruby := Color("b53749")
	var green := Color("25565b")
	var gold := Color("f6c365")
	var paper: Color = [ivory,Color("c7e7ec"),ivory,Color("ffe0a3"),Color("302e61")][kind]
	var accent: Color = [ivory,Color("417396"),ruby,green,Color("525795")][kind]
	draw_rect(Rect2(0,0,1280,800),paper,false,48.)
	draw_rect(Rect2(28,28,1224,744),accent,false,9.)
	draw_rect(Rect2(38,38,1204,724),ivory,false,3.)
	for x in range(46,1240,24):
		for y in [15,785]:
			if kind==2: draw_line(Vector2(x,y-11),Vector2(x-10,y+11),accent,9.,true)
			else: draw_circle(Vector2(x,y),5 if kind==3 else 2,accent,true,-1,true)
	for y in range(46,760,24):
		for x in [15,1265]:
			if kind==2: draw_line(Vector2(x-11,y),Vector2(x+11,y-10),accent,9.,true)
			else: draw_circle(Vector2(x,y),5 if kind==3 else 2,accent,true,-1,true)
	for sx in [-1,1]:
		for sy in [-1,1]:
			var corner := Vector2(640+sx*577,400+sy*337)
			draw_circle(corner,31,ivory,true,-1,true)
			draw_circle(corner,27,accent,true,-1,true)
			if kind==4:
				draw_circle(corner,20,gold,true,-1,true)
				draw_circle(corner+Vector2(7,-6),17,accent,true,-1,true)
				_star(corner+Vector2(11,-11),7,ivory)
			elif kind==1:
				for j in 6:
					var ray := Vector2.RIGHT.rotated(PI*j/3.)
					draw_line(corner,corner+ray*20,ivory,3.,true)
					for s in [-1,1]:
						draw_line(corner+ray*11,corner+ray*15+s*ray.orthogonal()*5,ivory,2.,true)
			elif kind==2:
				for s in [-1,1]:
					draw_line(corner,corner+Vector2(s*13,-9),green,11.,true)
					draw_circle(corner+Vector2(s*7,3),6,ivory,true,-1,true)
				draw_circle(corner+Vector2(0,12),5,gold)
			else: _star(corner,20,gold)
	for i in 18:
		var x: float = 118+i*61.4
		var y := 62+absf(sin(i*PI/5.67))*27
		draw_line(Vector2(x,38),Vector2(x,y),gold,1.65,true)
		if i%2: draw_circle(Vector2(x,y),7,ivory,true,-1,true)
		else: _star(Vector2(x,y),14,gold)
	if kind==4:
		for side in [-1,1]:
			var last := Vector2(640+side*514,87)
			for i in 11:
				var next := Vector2(640+side*(535+sin(2.36*i)*42),132+54*i)
				draw_line(last,next,Color("fff0bf"),2.,true)
				draw_circle(next,13,accent,true,-1,true)
				_star(next,11,gold if i%2 else ivory)
				last = next
	var ribbon := StyleBoxFlat.new()
	ribbon.bg_color = accent
	ribbon.set_corner_radius_all(24)
	ribbon.border_color = ivory
	ribbon.set_border_width_all(3)
	draw_style_box(ribbon,Rect2(462,707,356,59))
	draw_string(ThemeDB.fallback_font,Vector2(467,746),"今晚，挤一挤",HORIZONTAL_ALIGNMENT_CENTER,346,26,ivory)
	for x in [502,778]: _star(Vector2(x,736),13,gold)

func _star(pos: Vector2, radius: float, color: Color) -> void:
	_star_on(self,pos,radius,color)

func _star_on(layer: CanvasItem, pos: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(pos+Vector2.UP.rotated(PI*i/5.)*radius*(.47 if i%2 else 1.))
	layer.draw_colored_polygon(pts,color)

func read_photo(file: String) -> ImageTexture:
	if not FileAccess.file_exists(file): return null
	var image := Image.new()
	var bytes := FileAccess.get_file_as_bytes(file)
	if bytes.is_empty() or image.load_png_from_buffer(bytes)!=OK: return null
	return ImageTexture.create_from_image(image)

func uri(i: int) -> String:
	return path if i==0 else path.get_basename()+"-"+str(i)+".png"

func save_image(img: Image) -> bool:
	# 新图先写临时文件，上一张仍是冰箱上的正片。保留最近六张。
	var temp := path+".tmp"
	if img.save_png(temp)!=OK: return false
	var old := FileAccess.file_exists(path)
	if old and DirAccess.copy_absolute(path,path+".previous")!=OK:
		DirAccess.remove_absolute(temp)
		return false
	if DirAccess.rename_absolute(temp,path)!=OK: return false
	if old:
		for i in range(4,0,-1):
			if FileAccess.file_exists(uri(i)): DirAccess.rename_absolute(uri(i),uri(i+1))
		DirAccess.rename_absolute(path+".previous",uri(1))
	return true

func browse(texture: ImageTexture) -> void:
	pages = [0]
	for i in range(1,6):
		if FileAccess.file_exists(uri(i)): pages.append(i)
	index = 0
	viewed = texture

func flip(step: int) -> bool:
	var next := posmod(index+step,pages.size())
	var img := read_photo(uri(pages[next]))
	if not img: return false
	index = next
	viewed = img
	return true
