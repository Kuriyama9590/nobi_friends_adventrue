extends SceneTree

## 只导出预览，不写入工程导入目录或用户存档。无窗口数据检查见 old_boat.gd。
const Stage = preload("res://old_boat/stage.gd")
const Album = preload("res://old_boat/album.gd")
const Sounds = preload("res://old_boat/sounds.gd")
const UI = preload("res://lab/ui.gd")
const OUT := "res://builds/旧船的灯-全流程/"
const ITEMS := ["cake","tray","token","book","note","letter","bag","cord","jar","handled","lit"]
const LABELS := ["春饼","四张春饼","木片","账本","收条","回信","小布包","提手","空蜜饯罐","装好提手","魔法灯"]
var view := SubViewport.new()
var errors := 0


func _initialize() -> void:
	_export.call_deferred()


func _reset(dimensions := Vector2i(1280,800)) -> void:
	for node in view.get_children():
		node.free()
	view.size = dimensions


func _put(node: Node2D,at: Vector2,factor := 1.0) -> void:
	node.position = at
	node.scale = Vector2.ONE*factor
	view.add_child(node)


func _save(file: String, cutout := false) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var result := view.get_texture().get_image()
	var rect := result.get_used_rect()
	if rect.size == Vector2i.ZERO or (cutout and not Rect2i(Vector2i.ONE,view.size-Vector2i(2,2)).encloses(rect)):
		push_error("素材为空或超出边界 " + file)
		errors += 1
	if result.save_png(OUT+file+".png") != OK:
		push_error("无法导出 " + file)
		errors += 1
	return result


func _background() -> void:
	var bg := ColorRect.new()
	bg.size = view.size
	bg.color = Color("f7f4e9")
	view.add_child(bg)


func _label(title: String,x: int,y: int,pixels := 24) -> void:
	var label := Label.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 700
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",pixels)
	label.add_theme_color_override("font_color",UI.TEAL)
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(x-260,y)
	label.size = Vector2(520,46)
	view.add_child(label)


func _item(key: String) -> Node2D:
	var prop := Stage.Props.new("jar" if key in ["handled","lit"] else key)
	prop.handled = key in ["handled","lit"]
	prop.lit = key == "lit"
	return prop


func _export() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT+"parts"))
	view.transparent_bg = true
	view.msaa_2d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	_reset()
	var stage := Stage.new()
	view.add_child(stage)
	var photo: Texture2D
	var prints := {}
	for i in Stage.TITLES.size():
		stage.arrange(i)
		var frame := await _save("%02d-" % (i+1) + Stage.TITLES[i])
		prints[i] = ImageTexture.create_from_image(frame)
		if i == Stage.PHOTO:
			photo = prints[i]
	_reset(Vector2i(1608,1008))
	_background()
	var spots := [Stage.SHORE,Stage.STALL,Stage.BENCH,Stage.LIGHT]
	for i in 4:
		var panel := Sprite2D.new()
		panel.centered = false
		panel.texture = prints[spots[i]]
		_put(panel,Vector2(i%2*808,floori(i/2.0)*508),0.625)
	await _save("四处地图")
	for is_card in [false,true]:
		_reset(Vector2i(1160,920))
		_put(Album.new(photo,is_card),Vector2(580,460),1.36 if is_card else 2.0)
		await _save("羁绊卡" if is_card else "相册照片",true)
	_reset(Vector2i(1440,520))
	_background()
	for i in Stage.Child.POSES.size():
		var kid := Stage.Child.new()
		_put(kid,Vector2(177+360*i,356),1.12)
		kid.sample(Stage.Child.POSES[i],0.94 if i != 1 else 0.48)
		_label(["合影站姿","趴桌写字","接木片","举收条"][i],177+360*i,426)
	await _save("孩子动作")
	_reset(Vector2i(1280,482))
	_background()
	for i in 3:
		var bibi := Stage.Lamp.new()
		_put(bibi,Vector2(225+415*i,347),1.33)
		bibi.sample([0.0,0.52,1.0][i])
		_label(["双爪捧罐","聚光点灯","放稳松手"][i],225+415*i,393)
	await _save("点灯动作")
	_reset(Vector2i(1280,810))
	_background()
	for i in ITEMS.size():
		var row := floori(i/4.0)
		var x := 160 + (i%4)*320 + (160 if row==2 else 0)
		var y := 114 + row*264
		var item := _item(ITEMS[i])
		_put(item,Vector2(x,y+int(i>=9)*34),[2.1,1.22,3.0,1.22,1.7,1.65,1.55,1.6,1.47,1.36,1.36][i])
		_label(LABELS[i],x,y+82,21)
	await _save("道具")
	for key in ITEMS:
		_reset(Vector2i(512,512))
		var item := _item(key)
		_put(item,Vector2(256,329 if item.handled else 256),2.12 if key in ["tray","book"] else 3.2)
		await _save("parts/"+key,true)
	for pose in Stage.Child.POSES:
		_reset(Vector2i(768,768))
		var kid := Stage.Child.new()
		_put(kid,Vector2(384,625),2.1)
		kid.sample(pose,0.94 if pose != "write" else 0.48)
		await _save("parts/child_"+pose,true)
	for i in 3:
		_reset(Vector2i(560,640))
		var bibi := Stage.Lamp.new()
		_put(bibi,Vector2(280,548),2.25)
		bibi.sample([0.0,0.52,1.0][i])
		await _save("parts/bibi_"+str(i+1),true)
	for key in ["deck","rail","stall","bow","gap"]:
		_reset()
		_put(Stage.Boat.new(key),Vector2.ZERO)
		await _save("parts/"+key)
	for key in ["room","workshop","front"]:
		_reset()
		_put(Stage.Cabin.new(key),Vector2.ZERO)
		await _save("parts/"+key)
	_reset()
	view.add_child(preload("res://old_boat/preview.tscn").instantiate())
	await _save("素材预览")
	for key in Sounds.KEYS:
		if Sounds.make(key).save_to_wav(OUT+key+".wav") != OK:
			errors += 1
	print("Old boat export: ",errors," failed")
	quit(1 if errors else 0)
