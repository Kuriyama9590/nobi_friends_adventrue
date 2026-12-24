extends SceneTree
## 运行 godot --headless --audio-driver Dummy --path game --script ../tools/pack_bear_pages.gd。
## 预先画完并带好缩略层。游戏内按书页折线使用两张跨页的左右半幅。
const Drawing=preload("draw_bear_pages.gd")

func _initialize()->void:
	for index in 3:
		var image:Image=Drawing.spread(index)
		if not image or image.get_size()!=Vector2i(1024,640):
			push_error("绘本跨页尺寸不对")
			quit(1)
			return
		if image.generate_mipmaps()!=OK:
			quit(1)
			return
		var path:="res://snow_street/bear_spread%d.res"%index
		var texture:=ImageTexture.create_from_image(image)
		if ResourceSaver.save(texture,path,ResourceSaver.FLAG_COMPRESS)!=OK:
			push_error("不能保存 "+path)
			quit(1)
			return
		print("Saved ",path)
	quit()
